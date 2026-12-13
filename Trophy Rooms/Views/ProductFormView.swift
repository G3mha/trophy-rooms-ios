import PhotosUI
import Supabase
import SwiftUI
import UIKit

// The product form: adds a product, or edits one, with its front and back
// photos. The add-a-copy flow and the product screen both use it.

enum ProductImageSide: String, CaseIterable, Identifiable {
    case FRONT
    case BACK

    var id: String { rawValue }
    var label: String { self == .FRONT ? "Front" : "Back" }
}

/// Box photos as the product-images bucket takes them
enum ProductPhoto {
    /// The bucket's limit
    static let maxBytes = 5_242_880
    /// Phone photos shrink to this many points on the longest side, like the profile picture
    static let maxSide: CGFloat = 1600

    struct Problem: LocalizedError {
        let message: String
        var errorDescription: String? { message }

        static let unreadable = Problem(message: "Couldn’t read that image. Try another one.")
        static let tooBig = Problem(message: "That photo is still over 5 MB after shrinking it. Try a smaller one.")
    }

    /// "<productId>/front-<uuid>.jpg": setProductImage only takes a file in the product's own folder
    static func path(productId: String, side: ProductImageSide, id: UUID = UUID()) -> String {
        "\(productId)/\(side.rawValue.lowercased())-\(id.uuidString.lowercased()).jpg"
    }

    static func fits(_ byteCount: Int) -> Bool { byteCount <= maxBytes }

    /// Any image the picker hands over, as a JPEG under the limit. Every upload
    /// is a JPEG, one of the types the bucket allows.
    static func jpeg(from data: Data) throws -> Data {
        guard let image = UIImage(data: data) else { throw Problem.unreadable }
        return try jpeg(from: image)
    }

    static func jpeg(from image: UIImage) throws -> Data {
        let longest = max(image.size.width, image.size.height)
        guard longest > 0 else { throw Problem.unreadable }
        let scale = min(1, maxSide / longest)
        let size = CGSize(width: (image.size.width * scale).rounded(), height: (image.size.height * scale).rounded())
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let jpeg = UIGraphicsImageRenderer(size: size, format: format).jpegData(withCompressionQuality: 0.85) { _ in
            image.draw(in: CGRect(origin: .zero, size: size))
        }
        guard fits(jpeg.count) else { throw Problem.tooBig }
        return jpeg
    }
}

/// What the product form holds
struct ProductDraft {
    var name = ""
    var platformId: String?
    var format: ProductFormat?
    var region: Region?
    var variant = ""
    var serial = ""
    var barcode = ""
    var releases: [Release] = []
    var dlcIds: Set<String> = []

    /// A new product, holding the release it's added from
    init(release: Release?, barcode: String?) {
        name = release?.edition?.game?.title ?? ""
        platformId = release?.platform?.id
        releases = release.map { [$0] } ?? []
        self.barcode = barcode ?? ""
    }

    init(product: Product) {
        name = product.name ?? ""
        platformId = product.platform?.id
        format = product.format
        region = product.region
        variant = product.variant ?? ""
        serial = product.serial ?? ""
        barcode = product.barcode ?? ""
        releases = product.releases ?? []
        dlcIds = Set((product.includedDlcs ?? []).map(\.id))
    }

    /// Only DLC of the chosen releases' games can be included
    var dlcOptions: [CatalogDLC] {
        var seen = Set<String>()
        return releases.flatMap { $0.edition?.game?.dlcs ?? [] }.filter { seen.insert($0.id).inserted }
    }

    var isComplete: Bool {
        !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && platformId != nil && format != nil && region != nil && !releases.isEmpty
    }

    /// createProduct's and updateProduct's input. An empty text field is sent as null, which clears it.
    var input: [String: Any] {
        func text(_ value: String) -> String? {
            let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? nil : trimmed
        }
        let fields: [String: Any?] = [
            "name": text(name),
            "platformId": platformId,
            "format": format?.rawValue,
            "region": region?.rawValue,
            "variant": text(variant),
            "serial": text(serial),
            "barcode": text(barcode),
            "releaseIds": releases.map(\.id),
            "includedDlcIds": dlcOptions.map(\.id).filter(dlcIds.contains),
        ]
        return fields.mapValues { $0 ?? NSNull() }
    }
}

/// Saves the product form. The first save creates the product and every later
/// one updates it, so a double tap or going back after adding it can't add a
/// second. A photo that doesn't upload never stops the product from saving.
@Observable
final class ProductFormModel {
    typealias Send = (String, [String: Any]) async throws -> CollectionWrites
    typealias Upload = (_ path: String, _ jpeg: Data) async throws -> Void

    /// A platform the form offers; ones with no releases of their own, like the Steam Deck, sell no products
    struct FormPlatform: Decodable, Identifiable {
        let id: String
        let name: String
        let slug: String?
        let hasReleases: Bool?
    }

    var draft: ProductDraft
    /// Nil until the product is saved
    private(set) var productId: String?
    /// Picked photos, as JPEGs, waiting for the save
    var photos: [ProductImageSide: Data] = [:]
    var photoErrors: [ProductImageSide: String] = [:]
    /// Photos being read; the save waits for them
    private(set) var reading = 0
    /// The saved photos' URLs, less any removed here
    private(set) var savedPhotos: [ProductImageSide: String]
    /// Photos this form uploaded, shown as saved: their URLs only come with a reload
    private(set) var uploadedPhotos: [ProductImageSide: Data] = [:]
    private(set) var platforms: [FormPlatform]?
    private(set) var platformsFailed = false
    private(set) var isSaving = false
    /// The last save stored the product but not all its photos
    private(set) var photosFailed = false
    var error: String?

    private let send: Send
    private let upload: Upload

    init(
        draft: ProductDraft,
        productId: String? = nil,
        savedPhotos: [ProductImageSide: String] = [:],
        send: @escaping Send = { try await NetworkService.shared.fetch(query: $0, variables: $1) },
        upload: @escaping Upload = { path, jpeg in
            _ = try await AuthManager.shared.client.storage
                .from("product-images")
                .upload(path, data: jpeg, options: FileOptions(contentType: "image/jpeg"))
        }
    ) {
        self.draft = draft
        self.productId = productId
        self.savedPhotos = savedPhotos
        self.send = send
        self.upload = upload
    }

    var isNew: Bool { productId == nil }
    var canSave: Bool { draft.isComplete && reading == 0 && !isSaving }

    /// The platforms to pick from, and the one picked even if it has no releases
    var platformOptions: [FormPlatform] {
        (platforms ?? []).filter { $0.hasReleases != false || $0.id == draft.platformId }
    }

    /// The product as this form saved it, for the copy step to show before anything reads it back
    var savedProduct: Product? {
        guard let productId else { return nil }
        let platform = platforms?.first { $0.id == draft.platformId }.map { Platform(id: $0.id, name: $0.name, slug: $0.slug) }
            ?? draft.releases.first { $0.platform?.id == draft.platformId }?.platform
        let input = draft.input
        return Product(
            id: productId,
            name: input["name"] as? String,
            format: draft.format,
            region: draft.region,
            variant: input["variant"] as? String,
            barcode: input["barcode"] as? String,
            serial: input["serial"] as? String,
            storefront: nil,
            contents: nil,
            mediaCount: nil,
            releaseDate: nil,
            frontImageUrl: nil,
            backImageUrl: nil,
            platform: platform,
            releases: draft.releases,
            includedDlcs: draft.dlcOptions.filter { draft.dlcIds.contains($0.id) },
            createdBy: nil
        )
    }

    func loadPlatforms() async {
        platformsFailed = false
        do {
            let response: PlatformsResponse = try await NetworkService.shared.fetch(query: Self.platformsQuery)
            platforms = (response.platforms ?? []).sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        } catch {
            if !isCancellation(error) { platformsFailed = true }
        }
    }

    /// Shrinks and checks a picked photo now, so a bad one shows before anything saves
    func pick(_ load: () async throws -> Data?, for side: ProductImageSide) async {
        reading += 1
        defer { reading -= 1 }
        do {
            guard let data = try await load() else { throw ProductPhoto.Problem.unreadable }
            photos[side] = try ProductPhoto.jpeg(from: data)
            photoErrors[side] = nil
        } catch {
            photos[side] = nil
            photoErrors[side] = (error as? ProductPhoto.Problem)?.message ?? ProductPhoto.Problem.unreadable.message
        }
    }

    func take(_ image: UIImage, for side: ProductImageSide) {
        do {
            photos[side] = try ProductPhoto.jpeg(from: image)
            photoErrors[side] = nil
        } catch {
            photoErrors[side] = (error as? ProductPhoto.Problem)?.message
        }
    }

    /// Saves the product, then its photos. True once the product is saved, even
    /// when a photo didn't upload: then `photosFailed` says so.
    func save() async -> Bool {
        guard canSave else { return false }
        isSaving = true
        defer { isSaving = false }
        error = nil
        photosFailed = false
        do {
            if let productId {
                let response = try await send(CollectionMutations.updateProduct, ["id": productId, "input": draft.input])
                _ = try checked(response.updateProduct, or: "Couldn’t save the product.")
            } else {
                let response = try await send(CollectionMutations.createProduct, ["input": draft.input])
                guard let id = try checked(response.createProduct, or: "Couldn’t add the product.").id else {
                    throw WriteFailure(message: "Couldn’t add the product.")
                }
                productId = id
            }
        } catch {
            if !isCancellation(error) { self.error = error.localizedDescription }
            return false
        }
        photosFailed = !(await savePhotos())
        return true
    }

    /// One side at a time: setProductImage deletes every file in the product's
    /// folder it isn't keeping, so a second upload saved first would be gone
    private func savePhotos() async -> Bool {
        guard let productId else { return false }
        var saved = true
        for side in ProductImageSide.allCases {
            guard let jpeg = photos[side] else { continue }
            do {
                let path = ProductPhoto.path(productId: productId, side: side)
                try await upload(path, jpeg)
                let response = try await send(
                    CollectionMutations.setProductImage,
                    ["productId": productId, "side": side.rawValue, "path": path]
                )
                _ = try checked(response.setProductImage, or: "Couldn’t save the photo.")
                uploadedPhotos[side] = jpeg
                photos[side] = nil
            } catch {
                saved = false
            }
        }
        return saved
    }

    /// Deletes a saved photo's file now, not on save
    func removePhoto(_ side: ProductImageSide) async {
        guard let productId, !isSaving else { return }
        isSaving = true
        defer { isSaving = false }
        do {
            let response = try await send(
                CollectionMutations.setProductImage,
                ["productId": productId, "side": side.rawValue, "path": NSNull()]
            )
            _ = try checked(response.setProductImage, or: "Couldn’t remove the photo.")
            savedPhotos[side] = nil
            uploadedPhotos[side] = nil
        } catch {
            if !isCancellation(error) { self.error = error.localizedDescription }
        }
    }

    private static let platformsQuery = """
    query ProductPlatforms {
        platforms { id name slug hasReleases }
    }
    """

    private struct PlatformsResponse: Decodable { let platforms: [FormPlatform]? }
}

// MARK: - The form

/// The product's fields, the releases it holds, its DLC and its photos. The
/// screen around it gives the title; the toolbar's cancel says `cancelTitle`.
struct ProductFormView: View {
    @Bindable var model: ProductFormModel
    let cancelTitle: String
    let onCancel: () -> Void
    /// The product saved; `model.photosFailed` says whether its photos did
    let onSaved: () -> Void

    @State private var frontItem: PhotosPickerItem?
    @State private var backItem: PhotosPickerItem?
    @State private var camera: ProductImageSide?
    @State private var confirmsRemoval: ProductImageSide?

    var body: some View {
        Form {
            Group {
                productSection
                releasesSection
                if !model.draft.dlcOptions.isEmpty {
                    dlcSection
                }
                photoSection(.FRONT, item: $frontItem)
                photoSection(.BACK, item: $backItem)
            }
            .themedGroupedRows()
        }
        .themedGroupedList()
        .disabled(model.isSaving)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button(cancelTitle, action: onCancel)
                    .disabled(model.isSaving)
            }
            ToolbarItem(placement: .confirmationAction) {
                if model.isSaving {
                    ProgressView()
                } else {
                    Button(model.isNew ? "Add product" : "Save") {
                        Task {
                            if await model.save() { onSaved() }
                        }
                    }
                    .disabled(!model.canSave)
                }
            }
        }
        .task {
            if model.platforms == nil { await model.loadPlatforms() }
        }
        .onChange(of: frontItem) { pick(frontItem, for: .FRONT) }
        .onChange(of: backItem) { pick(backItem, for: .BACK) }
        .fullScreenCover(item: $camera) { side in
            CameraPicker { image in
                if let image { model.take(image, for: side) }
                camera = nil
            }
            .ignoresSafeArea()
        }
        .confirmationDialog(
            "Remove the \(confirmsRemoval?.label.lowercased() ?? "") photo?",
            isPresented: Binding(get: { confirmsRemoval != nil }, set: { if !$0 { confirmsRemoval = nil } }),
            titleVisibility: .visible,
            presenting: confirmsRemoval
        ) { side in
            Button("Remove photo", role: .destructive) { Task { await model.removePhoto(side) } }
        } message: { _ in
            Text("This deletes the file, and it can’t be undone.")
        }
        .alert("Something went wrong", isPresented: Binding(get: { model.error != nil }, set: { if !$0 { model.error = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(model.error ?? "")
        }
    }

    private func pick(_ item: PhotosPickerItem?, for side: ProductImageSide) {
        guard let item else { return }
        Task {
            await model.pick({ try await item.loadTransferable(type: Data.self) }, for: side)
            if side == .FRONT { frontItem = nil } else { backItem = nil }
        }
    }

    // MARK: Sections

    private var productSection: some View {
        Section {
            TextField("Name", text: $model.draft.name)

            if let platforms = model.platforms {
                Picker("Platform", selection: $model.draft.platformId) {
                    Text("Pick one").tag(String?.none)
                    ForEach(model.platformOptions) { Text($0.name).tag(Optional($0.id)) }
                }
                .pickerStyle(.navigationLink)
                .disabled(platforms.isEmpty)
            } else if model.platformsFailed {
                HStack {
                    Text("Couldn’t load the platforms.")
                        .foregroundStyle(Theme.text2)
                    Spacer(minLength: 8)
                    Button("Try again") { Task { await model.loadPlatforms() } }
                        .buttonStyle(.ghost)
                }
            } else {
                HStack {
                    Text("Platform")
                    Spacer()
                    ProgressView()
                }
            }

            Picker("Format", selection: $model.draft.format) {
                Text("Pick one").tag(ProductFormat?.none)
                ForEach([ProductFormat.CARTRIDGE, .CARD, .DISC, .DOWNLOAD_CODE, .DIGITAL], id: \.self) {
                    Text($0.label).tag(Optional($0))
                }
            }

            Picker("Region", selection: $model.draft.region) {
                Text("Pick one").tag(Region?.none)
                ForEach(Region.allCases, id: \.self) { Text($0.label).tag(Optional($0)) }
            }

            TextField("Variant, such as Nintendo Selects", text: $model.draft.variant)
            TextField("Serial", text: $model.draft.serial)
                .textInputAutocapitalization(.characters)
                .autocorrectionDisabled()
            TextField("Barcode", text: $model.draft.barcode)
                .keyboardType(.numberPad)
        } header: {
            SectionLabel("Product")
        }
    }

    private var releasesSection: some View {
        Section {
            ForEach(model.draft.releases) { release in
                Text(Self.releaseLabel(release))
                    .foregroundStyle(Theme.text)
            }
            .onDelete { model.draft.releases.remove(atOffsets: $0) }

            NavigationLink {
                ReleaseSearch(chosen: Set(model.draft.releases.map(\.id))) { model.draft.releases.append($0) }
            } label: {
                Label("Add a release", systemImage: "plus")
            }
        } header: {
            SectionLabel("Releases it holds")
        } footer: {
            Text(model.draft.releases.isEmpty ? "Add at least one release." : "Swipe a release to take it out.")
        }
    }

    private var dlcSection: some View {
        Section {
            ForEach(model.draft.dlcOptions) { dlc in
                Toggle(dlc.name ?? "DLC", isOn: Binding(
                    get: { model.draft.dlcIds.contains(dlc.id) },
                    set: { on in
                        if on { model.draft.dlcIds.insert(dlc.id) } else { model.draft.dlcIds.remove(dlc.id) }
                    }
                ))
            }
        } header: {
            SectionLabel("Included DLC")
        }
    }

    private func photoSection(_ side: ProductImageSide, item: Binding<PhotosPickerItem?>) -> some View {
        let picked = model.photos[side].flatMap(UIImage.init(data:))
        let uploaded = model.uploadedPhotos[side].flatMap(UIImage.init(data:))
        let saved = model.savedPhotos[side]
        let isSaved = saved != nil || uploaded != nil
        return Section {
            if picked != nil || isSaved {
                HStack(spacing: 12) {
                    Group {
                        if let image = picked ?? uploaded {
                            Color.clear
                                .aspectRatio(3 / 4, contentMode: .fit)
                                .overlay { Image(uiImage: image).resizable().scaledToFill() }
                                .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                        } else {
                            GameCoverCell(coverUrl: saved, title: side.label)
                        }
                    }
                    .frame(width: 48)
                    .accessibilityHidden(true)
                    Text(picked != nil ? (model.isNew ? "Uploads when you add the product" : "Uploads when you save") : "Saved")
                        .font(.subheadline)
                        .foregroundStyle(Theme.text2)
                }
            }

            PhotosPicker(selection: item, matching: .images) {
                Label(picked != nil || isSaved ? "Choose another photo" : "Choose a photo", systemImage: "photo.on.rectangle")
            }

            if UIImagePickerController.isSourceTypeAvailable(.camera) {
                Button {
                    camera = side
                } label: {
                    Label("Take a photo", systemImage: "camera")
                }
            }

            if isSaved, picked == nil {
                Button("Remove photo", role: .destructive) { confirmsRemoval = side }
                    .foregroundStyle(Theme.destructive)
            }
        } header: {
            SectionLabel("\(side.label) photo")
        } footer: {
            if let error = model.photoErrors[side] {
                Text(error)
            }
        }
    }

    /// "Super Mario Odyssey · Nintendo Switch · Standard"
    static func releaseLabel(_ release: Release) -> String {
        [release.edition?.game?.title, release.platform?.name, release.edition?.name].compactMap { $0 }.joined(separator: " · ")
    }
}

// MARK: - Adding a release

/// Finds a game by title and adds one of its releases to the product
private struct ReleaseSearch: View {
    struct FoundGame: Decodable, Identifiable {
        let id: String
        let title: String?
        let releases: [Release]?
    }

    @Environment(\.dismiss) private var dismiss
    let chosen: Set<String>
    let onPick: (Release) -> Void

    @State private var search = ""
    @State private var found: [FoundGame] = []
    @State private var searchedTerm = ""
    @State private var failed = false

    private var term: String { search.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        List {
            Group {
                Section {
                    TextField("Search for a game", text: $search)
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)
                    if !term.isEmpty, term != searchedTerm {
                        ProgressView()
                            .frame(maxWidth: .infinity)
                    } else if failed {
                        Text("Couldn’t search. Try again in a moment.")
                            .foregroundStyle(Theme.text3)
                    } else if !term.isEmpty, found.isEmpty {
                        Text("No games found.")
                            .foregroundStyle(Theme.text3)
                    }
                }

                ForEach(found) { game in
                    let addable = (game.releases ?? []).filter { !chosen.contains($0.id) }
                    Section {
                        if addable.isEmpty {
                            Text(game.releases?.isEmpty ?? true ? "No releases yet." : "Every release is already here.")
                                .foregroundStyle(Theme.text3)
                        }
                        ForEach(addable) { release in
                            Button {
                                onPick(release)
                                dismiss()
                            } label: {
                                Text([release.platform?.name, release.edition?.name].compactMap { $0 }.joined(separator: " · "))
                                    .foregroundStyle(Theme.text)
                            }
                        }
                    } header: {
                        SectionLabel(game.title ?? "Game")
                    }
                }
            }
            .themedGroupedRows()
        }
        .themedGroupedList()
        .navigationTitle("Add a release")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: search) { await find() }
    }

    private func find() async {
        let term = self.term
        guard !term.isEmpty else {
            found = []
            searchedTerm = ""
            failed = false
            return
        }
        // Waits for a pause in typing; a new keystroke cancels this one
        try? await Task.sleep(for: .milliseconds(250))
        guard !Task.isCancelled else { return }
        do {
            let response: GamesResponse = try await NetworkService.shared.fetch(query: Self.gamesQuery, variables: ["search": term])
            found = response.games?.edges?.compactMap { $0?.node } ?? []
            failed = false
        } catch {
            guard !isCancellation(error) else { return }
            found = []
            failed = true
        }
        searchedTerm = term
    }

    private static let gamesQuery = """
    query ProductGames($search: String!) {
        games(search: $search, first: 8) {
            edges {
                node {
                    id
                    title
                    releases {
                        id
                        coverUrl
                        platform { id name slug }
                        edition { id name game { id slug title coverUrl dlcs { id name } } }
                    }
                }
            }
        }
    }
    """

    private struct GamesResponse: Decodable {
        struct Edge: Decodable { let node: FoundGame? }
        struct Connection: Decodable { let edges: [Edge?]? }
        let games: Connection?
    }
}

// MARK: - Camera

/// The system camera, for a box photo. onDone gets nil when the photo was cancelled.
private struct CameraPicker: UIViewControllerRepresentable {
    let onDone: (UIImage?) -> Void

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ picker: UIImagePickerController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(onDone: onDone) }

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        private let onDone: (UIImage?) -> Void

        init(onDone: @escaping (UIImage?) -> Void) {
            self.onDone = onDone
        }

        func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            onDone(info[.originalImage] as? UIImage)
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            onDone(nil)
        }
    }
}

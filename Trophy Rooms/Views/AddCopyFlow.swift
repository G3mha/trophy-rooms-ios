import AVFoundation
import SwiftUI
import UIKit

// Adding a copy to the collection: find the product by scanning, typing a
// barcode or searching (a release's own products first), add the product
// when it's missing, then fill in the copy. Started on a product it goes
// straight to the copy; started on a copy it edits or removes it.

/// The flow's steps, apart from the screens
struct AddCopySteps {
    enum Step: Equatable {
        case find, create, details
    }

    private(set) var step: Step
    private(set) var product: Product?
    /// The product this flow added. Going back from its copy returns to its
    /// form, which then edits it rather than adding a second one.
    private(set) var addedProductId: String?
    /// Started on a product or a copy: there's no search to go back to
    let fixedProduct: Bool

    init(product: Product?) {
        self.product = product
        fixedProduct = product != nil
        step = product == nil ? .find : .details
    }

    var canGoBack: Bool { !fixedProduct && step != .find }

    mutating func pick(_ product: Product) {
        guard step == .find else { return }
        self.product = product
        step = .details
    }

    mutating func createProduct() {
        guard step == .find else { return }
        step = .create
    }

    mutating func added(_ product: Product) {
        guard step == .create else { return }
        self.product = product
        addedProductId = product.id
        step = .details
    }

    mutating func back() {
        guard canGoBack else { return }
        switch step {
        case .details:
            step = product?.id != nil && product?.id == addedProductId ? .create : .find
        case .create, .find:
            step = .find
        }
    }
}

/// The copy's own details
struct CopyDraft {
    var condition: ItemCondition?
    var hasDisc = true
    var hasBox = false
    var hasManual = false
    var hasExtras = false
    var isSealed = false
    var price = ""
    var purchasedOn: Date?
    var notes = ""

    init() {}

    init(copy: Copy) {
        condition = copy.condition
        hasDisc = copy.hasDisc ?? false
        hasBox = copy.hasBox ?? false
        hasManual = copy.hasManual ?? false
        hasExtras = copy.hasExtras ?? false
        isSealed = copy.isSealed ?? false
        price = TypedPrice.text(copy.purchasePrice)
        purchasedOn = copy.purchasedAt.flatMap { DateFormatting.releaseDay($0) }
        notes = copy.notes ?? ""
    }

    /// addCopy's and updateCopy's input. A digital product has nothing to hold,
    /// so its copy has no parts; an empty field is sent as null, which clears it.
    func input(physical: Bool) -> [String: Any] {
        let trimmed = notes.trimmingCharacters(in: .whitespacesAndNewlines)
        let fields: [String: Any?] = [
            "condition": condition?.rawValue,
            "hasDisc": physical && hasDisc,
            "hasBox": physical && hasBox,
            "hasManual": physical && hasManual,
            "hasExtras": physical && hasExtras,
            "isSealed": physical && isSealed,
            "purchasePrice": TypedPrice(price).value,
            "purchasedAt": purchasedOn.map { DateFormatting.releaseDateString($0) },
            "notes": trimmed.isEmpty ? nil : trimmed,
        ]
        return fields.mapValues { $0 ?? NSNull() }
    }
}

// MARK: - Loading and saving

@Observable
final class AddCopyModel {
    /// A release with every product that holds it
    struct CopyRelease: Decodable {
        let release: Release
        let products: [Product]

        private enum Keys: String, CodingKey { case products }

        init(from decoder: Decoder) throws {
            release = try Release(from: decoder)
            products = try decoder.container(keyedBy: Keys.self).decodeIfPresent([Product].self, forKey: .products) ?? []
        }
    }

    var steps: AddCopySteps
    /// The copy being edited; nil when adding one
    let copy: Copy?
    let releaseId: String?
    var draft: CopyDraft

    /// Nil while loading, or when it failed
    private(set) var release: CopyRelease?
    private(set) var releaseFailed = false

    private(set) var scanAccess = BarcodeScanAccess.current
    var barcode = ""
    private(set) var lookingUp = false
    /// The barcode no product has yet, to start a new product with
    private(set) var unknownBarcode: String?
    private(set) var lookupFailed = false

    var search = ""
    private(set) var found: [Product] = []
    /// The term `found` answers, so a term still being typed isn't "No products"
    private(set) var searchedTerm = ""
    private(set) var searchFailed = false

    /// Made on the first visit to the create step, and kept, so a product it
    /// added is edited rather than added again
    private(set) var form: ProductFormModel?
    private(set) var busy = false
    var error: String?

    init(releaseId: String?, product: Product?, copy: Copy?) {
        self.releaseId = releaseId
        self.copy = copy
        steps = AddCopySteps(product: copy?.product ?? product)
        draft = copy.map { CopyDraft(copy: $0) } ?? CopyDraft()
    }

    var term: String { search.trimmingCharacters(in: .whitespacesAndNewlines) }
    var isSearching: Bool { !term.isEmpty && term != searchedTerm }
    var physical: Bool { steps.product?.format != .DIGITAL }
    /// A release's details start a new product, so wait for them
    var canCreate: Bool { releaseId == nil || release != nil || releaseFailed }

    func loadRelease() async {
        guard let releaseId, release == nil else { return }
        releaseFailed = false
        do {
            let response: ReleaseResponse = try await NetworkService.shared.fetch(query: Self.releaseQuery, variables: ["id": releaseId])
            release = response.release
            releaseFailed = response.release == nil
        } catch {
            if !isCancellation(error) { releaseFailed = true }
        }
    }

    func refreshScanAccess() {
        scanAccess = .current
    }

    /// Asks for the camera the first time. True when the scanner can open.
    func prepareScanner() async -> Bool {
        if scanAccess == .askFirst {
            _ = await AVCaptureDevice.requestAccess(for: .video)
            scanAccess = .current
        }
        return scanAccess == .ready
    }

    /// Finds the product with a scanned or typed barcode, trying each form it may be saved in
    func lookUp(_ raw: String) async {
        let candidates = Barcode.candidates(raw)
        guard let code = candidates.first, !lookingUp else { return }
        barcode = code
        lookingUp = true
        lookupFailed = false
        unknownBarcode = nil
        defer { lookingUp = false }
        do {
            for candidate in candidates {
                let response: BarcodeResponse = try await NetworkService.shared.fetch(
                    query: Self.barcodeQuery, variables: ["barcode": candidate]
                )
                if let product = response.productByBarcode {
                    steps.pick(product)
                    return
                }
            }
            unknownBarcode = code
        } catch {
            if !isCancellation(error) { lookupFailed = true }
        }
    }

    func find() async {
        let term = self.term
        guard !term.isEmpty else {
            found = []
            searchedTerm = ""
            searchFailed = false
            return
        }
        // Waits for a pause in typing; a new keystroke cancels this one
        try? await Task.sleep(for: .milliseconds(250))
        guard !Task.isCancelled else { return }
        do {
            let response: ProductsResponse = try await NetworkService.shared.fetch(query: Self.productsQuery, variables: ["search": term])
            found = response.products
            searchFailed = false
        } catch {
            guard !isCancellation(error) else { return }
            found = []
            searchFailed = true
        }
        searchedTerm = term
    }

    /// To the product form, holding the release and a barcode nobody has yet
    func createProduct(barcode: String?) {
        // A product this flow already added is reopened, not added again, unless
        // the barcode is another box's: then it's a new product, not an edit of that one
        if let form, form.isNew || barcode == nil || barcode == form.draft.barcode {
            if form.isNew, let barcode { form.draft.barcode = barcode }
        } else {
            form = ProductFormModel(draft: ProductDraft(release: release?.release, barcode: barcode))
        }
        steps.createProduct()
    }

    func productSaved() {
        if let product = form?.savedProduct { steps.added(product) }
    }

    /// Adds or saves the copy; nil when it was refused or failed, with `error` set
    func save() async -> AddCopyFlow.Outcome? {
        guard let product = steps.product, !busy, TypedPrice(draft.price).isValid else { return nil }
        busy = true
        defer { busy = false }
        let input = draft.input(physical: physical)
        do {
            if let copy {
                let result = try await sendWrite(CollectionMutations.updateCopy, ["id": copy.id, "input": input], \.updateCopy, or: "Couldn’t save the copy.")
                return .saved(result.copy ?? copy)
            }
            let result = try await sendWrite(
                CollectionMutations.addCopy,
                ["input": input.merging(["productId": product.id]) { $1 }],
                \.addCopy,
                or: "Couldn’t add the copy."
            )
            return result.copy.map { .added($0) } ?? .changed
        } catch {
            if !isCancellation(error) { self.error = error.localizedDescription }
            return nil
        }
    }

    func remove() async -> AddCopyFlow.Outcome? {
        guard let copy, !busy else { return nil }
        busy = true
        defer { busy = false }
        do {
            _ = try await sendWrite(CollectionMutations.removeCopy, ["id": copy.id], \.removeCopy, or: "Couldn’t remove the copy.")
            return .removed(copyId: copy.id)
        } catch {
            if !isCancellation(error) { self.error = error.localizedDescription }
            return nil
        }
    }

    // MARK: Documents

    private static let releaseQuery = """
    query CopyRelease($id: ID!) {
        release(id: $id) {
            id
            coverUrl
            platform { id name slug }
            edition { id name game { id slug title coverUrl dlcs { id name } } }
            products { \(Product.cardFields) }
        }
    }
    """

    private static let barcodeQuery = """
    query ProductByBarcode($barcode: String!) {
        productByBarcode(barcode: $barcode) { \(Product.cardFields) }
    }
    """

    private static let productsQuery = """
    query SearchProducts($search: String!) {
        products(search: $search, first: 20) { \(Product.cardFields) }
    }
    """

    private struct ReleaseResponse: Decodable { let release: CopyRelease? }
    private struct BarcodeResponse: Decodable { let productByBarcode: Product? }
    private struct ProductsResponse: Decodable { let products: [Product] }
}

// MARK: - The sheet

struct AddCopyFlow: View {
    enum Outcome {
        case added(Copy)
        case saved(Copy)
        case removed(copyId: String)
        /// The copy was added, but the answer didn't carry it: read the list again
        case changed
    }

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase
    @State private var model: AddCopyModel
    @State private var scanning = false
    @State private var confirmsRemove = false
    private let onDone: (Outcome) -> Void

    /// Adds a copy of a product found by barcode or search; a release's own products come first
    init(releaseId: String? = nil, onDone: @escaping (Outcome) -> Void) {
        _model = State(initialValue: AddCopyModel(releaseId: releaseId, product: nil, copy: nil))
        self.onDone = onDone
    }

    /// Adds a copy of this product
    init(product: Product, onDone: @escaping (Outcome) -> Void) {
        _model = State(initialValue: AddCopyModel(releaseId: nil, product: product, copy: nil))
        self.onDone = onDone
    }

    /// Edits or removes a copy
    init(copy: Copy, onDone: @escaping (Outcome) -> Void) {
        _model = State(initialValue: AddCopyModel(releaseId: nil, product: nil, copy: copy))
        self.onDone = onDone
    }

    private var saving: Bool { model.busy || model.form?.isSaving == true }

    var body: some View {
        NavigationStack {
            Group {
                switch model.steps.step {
                case .find:
                    find
                case .create:
                    if let form = model.form {
                        ProductFormView(model: form, cancelTitle: "Back", onCancel: { model.steps.back() }) {
                            model.productSaved()
                        }
                        .navigationTitle(form.isNew ? "Add a product" : "Edit product")
                    }
                case .details:
                    details
                }
            }
            .background(Theme.bg)
            .navigationBarTitleDisplayMode(.inline)
            .alert("Something went wrong", isPresented: Binding(get: { model.error != nil }, set: { if !$0 { model.error = nil } })) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(model.error ?? "")
            }
        }
        .interactiveDismissDisabled(saving)
        .fullScreenCover(isPresented: $scanning) {
            BarcodeScannerScreen { code in
                Task { await model.lookUp(code) }
            }
        }
        .task { await model.loadRelease() }
    }

    private func finish(_ outcome: Outcome?) {
        guard let outcome else { return }
        Haptics.success()
        onDone(outcome)
        dismiss()
    }

    // MARK: Find

    private var find: some View {
        List {
            Group {
                barcodeSection
                searchSection
                if model.term.isEmpty, model.releaseId != nil {
                    releaseSection
                }
                Section {
                    Button {
                        model.createProduct(barcode: nil)
                    } label: {
                        Label("Add a new product", systemImage: "plus")
                    }
                    .disabled(!model.canCreate)
                } footer: {
                    Text("Can’t find it? Add the box you have, and anyone can find it after you.")
                }
            }
            .themedGroupedRows()
        }
        .themedGroupedList()
        .navigationTitle("Add to collection")
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel") { dismiss() }
            }
        }
        .task(id: model.search) { await model.find() }
        // Settings may have changed the camera while the app was away
        .onChange(of: scenePhase) {
            if scenePhase == .active { model.refreshScanAccess() }
        }
    }

    private var barcodeSection: some View {
        Section {
            if model.scanAccess.canScan {
                Button {
                    Task { if await model.prepareScanner() { scanning = true } }
                } label: {
                    Label("Scan a barcode", systemImage: "barcode.viewfinder")
                }
            } else if let message = model.scanAccess.message {
                VStack(alignment: .leading, spacing: 6) {
                    Text(message)
                        .font(.subheadline)
                        .foregroundStyle(Theme.text2)
                    if model.scanAccess == .denied, let settings = URL(string: UIApplication.openSettingsURLString) {
                        Button("Open Settings") { openURL(settings) }
                            .buttonStyle(.ghost)
                    }
                }
            }

            HStack(spacing: 12) {
                TextField("Type a barcode", text: $model.barcode)
                    .keyboardType(.numberPad)
                    .onSubmit { Task { await model.lookUp(model.barcode) } }
                if model.lookingUp {
                    ProgressView()
                } else {
                    Button("Find") { Task { await model.lookUp(model.barcode) } }
                        .buttonStyle(.ghost)
                        .disabled(Barcode.candidates(model.barcode).isEmpty)
                }
            }

            if model.lookupFailed {
                Text("Couldn’t look up that barcode. Try again in a moment.")
                    .foregroundStyle(Theme.text2)
            } else if let unknown = model.unknownBarcode {
                VStack(alignment: .leading, spacing: 6) {
                    Text("No product has the barcode \(unknown) yet.")
                        .foregroundStyle(Theme.text2)
                    Button("Add it as a new product") { model.createProduct(barcode: unknown) }
                        .buttonStyle(.ghost)
                        .disabled(!model.canCreate)
                }
            }
        } header: {
            SectionLabel("Barcode")
        }
    }

    private var searchSection: some View {
        Section {
            TextField("Name or serial", text: $model.search)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
            if model.isSearching {
                ProgressView()
                    .frame(maxWidth: .infinity)
            } else if model.searchFailed {
                Text("Couldn’t search the products. Try again in a moment.")
                    .foregroundStyle(Theme.text2)
            } else if !model.term.isEmpty, model.found.isEmpty {
                Text("No products match \"\(model.term)\".")
                    .foregroundStyle(Theme.text2)
            }
            ForEach(model.found) { product in
                productRow(product)
            }
        } header: {
            SectionLabel("Search products")
        }
    }

    @ViewBuilder
    private var releaseSection: some View {
        Section {
            if model.releaseFailed {
                Text("Couldn’t load this release’s products. Try a search instead.")
                    .foregroundStyle(Theme.text2)
                Button("Try again") { Task { await model.loadRelease() } }
            } else if let release = model.release {
                if release.products.isEmpty {
                    Text("No products of it yet.")
                        .foregroundStyle(Theme.text2)
                }
                ForEach(release.products) { product in
                    productRow(product)
                }
            } else {
                ProgressView()
                    .frame(maxWidth: .infinity)
            }
        } header: {
            if let release = model.release?.release {
                SectionLabel([release.edition?.game?.title, release.platform?.name].compactMap { $0 }.joined(separator: " on "))
            } else {
                SectionLabel("This release")
            }
        }
    }

    private func productRow(_ product: Product) -> some View {
        Button {
            model.steps.pick(product)
        } label: {
            HStack(spacing: 12) {
                GameCoverCell(coverUrl: product.coverUrl, title: product.name ?? "")
                    .frame(width: 40)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(product.name ?? "Product")
                        .foregroundStyle(Theme.text)
                    Text(product.fullLine)
                        .font(.footnote)
                        .foregroundStyle(Theme.text2)
                }
                Spacer(minLength: 0)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: Details

    private var details: some View {
        let product = model.steps.product
        return Form {
            Group {
                Section {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(product?.name ?? "Product")
                            .font(.headline)
                            .foregroundStyle(Theme.text)
                        Text(product?.fullLine ?? "")
                            .font(.subheadline)
                            .foregroundStyle(Theme.text2)
                    }
                } footer: {
                    if model.form?.photosFailed == true, model.steps.addedProductId == product?.id {
                        Text("The product was added, but its photos didn’t upload. You can add them later from the product page.")
                    }
                }

                if model.physical {
                    Section {
                        Toggle(product?.mediumLabel ?? "Disc", isOn: $model.draft.hasDisc)
                        Toggle("Box", isOn: $model.draft.hasBox)
                        Toggle("Manual", isOn: $model.draft.hasManual)
                        Toggle("Extras", isOn: $model.draft.hasExtras)
                        Toggle("Sealed", isOn: $model.draft.isSealed)
                    } header: {
                        SectionLabel("What you have")
                    }
                }

                Section {
                    Picker("Condition", selection: $model.draft.condition) {
                        Text("Not set").tag(ItemCondition?.none)
                        ForEach(ItemCondition.allCases, id: \.self) { Text($0.label).tag(Optional($0)) }
                    }
                    TextField("Price paid", text: $model.draft.price)
                        .keyboardType(.decimalPad)
                    // Date pickers have no empty state, so a toggle says whether the day is known
                    Toggle("Bought", isOn: Binding(
                        get: { model.draft.purchasedOn != nil },
                        set: { model.draft.purchasedOn = $0 ? Calendar.current.startOfDay(for: Date()) : nil }
                    ))
                    if let day = model.draft.purchasedOn {
                        DatePicker("Bought on", selection: Binding(get: { day }, set: { model.draft.purchasedOn = $0 }), in: ...Date(), displayedComponents: .date)
                    }
                } header: {
                    SectionLabel("Your copy")
                } footer: {
                    if !TypedPrice(model.draft.price).isValid {
                        Text("Enter the price as a number, like 25.00.")
                    }
                }

                Section {
                    TextField("Notes", text: $model.draft.notes, axis: .vertical)
                        .lineLimit(3...8)
                } header: {
                    SectionLabel("Notes")
                }

                if model.copy != nil {
                    Section {
                        Button("Remove from collection", role: .destructive) { confirmsRemove = true }
                            .foregroundStyle(Theme.destructive)
                    }
                }
            }
            .themedGroupedRows()
        }
        .themedGroupedList()
        .disabled(model.busy)
        .navigationTitle(model.copy == nil ? "Add to collection" : "Edit copy")
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button(model.steps.canGoBack ? "Back" : "Cancel") {
                    if model.steps.canGoBack { model.steps.back() } else { dismiss() }
                }
                .disabled(model.busy)
            }
            ToolbarItem(placement: .confirmationAction) {
                if model.busy {
                    ProgressView()
                } else {
                    Button(model.copy == nil ? "Add" : "Save") { Task { finish(await model.save()) } }
                        .disabled(!TypedPrice(model.draft.price).isValid)
                }
            }
        }
        .confirmationDialog("Remove this copy from your collection?", isPresented: $confirmsRemove, titleVisibility: .visible) {
            Button("Remove copy", role: .destructive) { Task { finish(await model.remove()) } }
        } message: {
            Text("Runs played from it keep going without it. If it’s on your sell list, that listing goes too, sold or not.")
        }
    }
}

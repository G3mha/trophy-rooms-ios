import SwiftUI

/// A product: its box art, the releases it holds (each opening the Game
/// screen), its DLC, the viewer's copies and its details. Signed in, the
/// viewer can add a copy or buylist it; its creator and trusted users can edit it.
struct ProductView: View {
    @EnvironmentObject private var authManager: AuthManager
    @State private var model: ProductViewModel
    @State private var addingCopy = false
    @State private var editingCopy: Copy?
    @State private var editingProduct = false
    @State private var photosFailed = false
    @State private var reporting = false
    /// Saved by the editor without its photos; said once the sheet is gone
    @State private var savedWithoutPhotos = false

    init(productId: String) {
        _model = State(initialValue: ProductViewModel(productId: productId))
    }

    var body: some View {
        Group {
            switch model.phase {
            case .loading:
                CabinetLoadingView("Loading product", layout: .detail)
            case .failed(let message):
                ErrorStateView(message) { Task { await model.load(signedIn: authManager.isSignedIn) } }
            case .notFound:
                EmptyStateView(icon: .package, title: "Product not found", subtitle: "This product doesn’t exist or has been merged into another.")
            case .loaded:
                if let product = model.product {
                    page(product)
                }
            }
        }
        .background(Theme.bg)
        .screenTitle(model.product?.name ?? "")
        .toolbar {
            if model.signedIn, model.product != nil {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button("Report", systemImage: "flag") { reporting = true }
                    } label: {
                        Image(systemName: "ellipsis")
                    }
                    .accessibilityLabel("More")
                }
            }
        }
        .sheet(isPresented: $reporting) {
            ReportSheet(target: .product, targetId: model.productId)
        }
        .task {
            // Once: coming back from a pushed screen keeps what's loaded
            if case .loading = model.phase {
                await model.load(signedIn: authManager.isSignedIn)
            }
        }
        .alert("Something went wrong", isPresented: Binding(get: { model.error != nil }, set: { if !$0 { model.error = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(model.error ?? "")
        }
        .alert("Photos didn’t upload", isPresented: $photosFailed) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("The product was saved, but its photos didn’t upload. Try adding them again.")
        }
        .sheet(isPresented: $addingCopy) {
            if let product = model.product {
                AddCopyFlow(product: product) { outcome in Task { await model.apply(outcome) } }
            }
        }
        .sheet(item: $editingCopy) { copy in
            AddCopyFlow(copy: copy) { outcome in Task { await model.apply(outcome) } }
        }
        // Read the product again either way: a removed photo is gone even after Cancel
        .sheet(isPresented: $editingProduct, onDismiss: {
            photosFailed = savedWithoutPhotos
            savedWithoutPhotos = false
            Task { await model.load(signedIn: authManager.isSignedIn) }
        }) {
            if let product = model.product {
                ProductEditSheet(product: product) { savedWithoutPhotos = $0 }
            }
        }
    }

    private func page(_ product: Product) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                header(product)

                if let releases = product.releases, !releases.isEmpty {
                    Block(label: releases.count == 1 ? "Game" : "Games") {
                        ForEach(Array(releases.enumerated()), id: \.element.id) { index, release in
                            if index > 0 {
                                Hairline()
                            }
                            releaseRow(release)
                        }
                    }
                }

                if let dlcs = product.includedDlcs, !dlcs.isEmpty {
                    Block(label: "Included DLC") {
                        ForEach(Array(dlcs.enumerated()), id: \.element.id) { index, dlc in
                            if index > 0 {
                                Hairline()
                            }
                            NavigationLink(value: Route.dlc(id: dlc.id)) {
                                row(cover: dlc.coverUrl, title: dlc.name ?? "DLC", line: nil)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                if let copies = model.copies, !copies.isEmpty {
                    Block(label: "Your copies") {
                        ForEach(Array(copies.enumerated()), id: \.element.id) { index, copy in
                            if index > 0 {
                                Hairline()
                            }
                            copyRow(copy, number: index + 1)
                        }
                    }
                }

                let details = Self.details(product)
                if !details.isEmpty {
                    Block(label: "Details") {
                        ForEach(details, id: \.label) { detail in
                            HStack(alignment: .firstTextBaseline, spacing: 16) {
                                Text(detail.label)
                                    .foregroundStyle(Theme.text2)
                                Spacer(minLength: 8)
                                Text(detail.value)
                                    .foregroundStyle(Theme.text)
                                    .multilineTextAlignment(.trailing)
                                    .monospacedDigit()
                                    .textSelection(.enabled)
                            }
                            .font(.subheadline)
                            .accessibilityElement(children: .combine)
                        }
                    }
                }
            }
            .padding()
        }
        .refreshable { await model.load(signedIn: authManager.isSignedIn) }
    }

    private func header(_ product: Product) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .bottom, spacing: 16) {
                VStack(spacing: 8) {
                    GameCoverCell(coverUrl: product.coverUrl, title: product.name ?? "")
                        .frame(width: 120)
                    if let back = product.backImageUrl {
                        GameCoverCell(coverUrl: back, title: product.name ?? "")
                            .frame(width: 60)
                            .frame(maxWidth: 120, alignment: .leading)
                    }
                }
                .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 8) {
                    Text(product.name ?? "")
                        .font(Theme.display(32, relativeTo: .largeTitle))
                        .foregroundStyle(Theme.text)
                        .accessibilityAddTraits(.isHeader)
                    if !product.fullLine.isEmpty {
                        Text(product.fullLine)
                            .font(.subheadline)
                            .foregroundStyle(Theme.text2)
                    }
                }
            }

            if model.signedIn {
                FlowLayout(spacing: 10) {
                    Button {
                        addingCopy = true
                    } label: {
                        Label("Add to collection", systemImage: "plus")
                    }
                    .buttonStyle(.secondary)

                    if let isOnBuylist = model.isOnBuylist {
                        buylist(isOnBuylist)
                    }

                    if model.canEdit {
                        Button {
                            editingProduct = true
                        } label: {
                            Label("Edit product", systemImage: "pencil")
                        }
                        .buttonStyle(.secondary)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func buylist(_ isOnBuylist: Bool) -> some View {
        Group {
            if isOnBuylist {
                Menu {
                    Button("Remove from buylist", systemImage: "trash", role: .destructive) {
                        Task { await model.removeFromBuylist() }
                    }
                } label: {
                    Label("On your buylist", systemImage: "cart.fill")
                }
                .menuStyle(.button)
            } else {
                Button {
                    Task { await model.addToBuylist() }
                } label: {
                    Label("Add to buylist", systemImage: "cart")
                }
            }
        }
        .buttonStyle(.secondary)
        .disabled(model.isWriting)
    }

    @ViewBuilder
    private func releaseRow(_ release: Release) -> some View {
        let game = release.edition?.game
        let content = row(
            cover: release.coverUrl ?? game?.coverUrl,
            title: game?.title ?? "",
            platforms: [release.platform].compactMap { $0 },
            line: release.edition?.name
        )
        if let slug = game?.slug {
            NavigationLink(value: Route.game(slug: slug, releaseId: release.id)) { content }
                .buttonStyle(.plain)
        } else {
            content
        }
    }

    private func row(cover: String?, title: String, platforms: [Platform] = [], line: String?) -> some View {
        HStack(spacing: 12) {
            GameCoverCell(coverUrl: cover, title: title)
                .frame(width: 48)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.subheadline)
                    .foregroundStyle(Theme.text)
                    .multilineTextAlignment(.leading)
                    .platformIcons(platforms)
                if let line, !line.isEmpty {
                    Text(line)
                        .font(.footnote)
                        .foregroundStyle(Theme.text2)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 10)
        .contentShape(Rectangle())
    }

    private func copyRow(_ copy: Copy, number: Int) -> some View {
        let spoken = copy.spokenSummary
        let summary = spoken.isEmpty ? "Copy \(number)" : spoken
        return HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                CopyLine(copy: copy, fallback: "Copy \(number)")
                    .font(.subheadline)
                    .foregroundStyle(Theme.text)
                if let notes = copy.notes, !notes.isEmpty {
                    Text(notes)
                        .font(.footnote)
                        .foregroundStyle(Theme.text3)
                        .lineLimit(2)
                }
            }
            Spacer(minLength: 8)
            Button {
                editingCopy = copy
            } label: {
                Image(systemName: "pencil")
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .foregroundStyle(Theme.text2)
            .accessibilityLabel("Edit copy \(number), \(summary)")
        }
        .frame(minHeight: 44)
    }

    private struct Detail {
        let label: String
        let value: String
    }

    private static func details(_ product: Product) -> [Detail] {
        let rows: [(String, String?)] = [
            ("Region", product.region?.optionLabel),
            ("Serial", product.serial),
            ("Barcode", product.barcode),
            ("Released", product.releaseDate.map { DateFormatting.releaseDate($0) }),
            ("\(product.mediumLabel)s", (product.mediaCount ?? 1) > 1 ? product.mediaCount.map(String.init) : nil),
            ("Contents", product.contents?.isEmpty == false ? product.contents?.joined(separator: ", ") : nil),
        ]
        return rows.compactMap { label, value in
            guard let value, !value.isEmpty else { return nil }
            return Detail(label: label, value: value)
        }
    }
}

/// A block of the page: a hairline, its small label, then its rows
private struct Block<Content: View>: View {
    let label: String
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Hairline()
            SectionLabel(label)
                .accessibilityAddTraits(.isHeader)
            content
        }
    }
}

/// The product form in a sheet of its own, for the product screen's editor
private struct ProductEditSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var model: ProductFormModel
    let onSaved: (_ photosFailed: Bool) -> Void

    init(product: Product, onSaved: @escaping (_ photosFailed: Bool) -> Void) {
        var saved: [ProductImageSide: String] = [:]
        saved[.FRONT] = product.frontImageUrl
        saved[.BACK] = product.backImageUrl
        _model = State(initialValue: ProductFormModel(draft: ProductDraft(product: product), productId: product.id, savedPhotos: saved))
        self.onSaved = onSaved
    }

    var body: some View {
        NavigationStack {
            ProductFormView(model: model, cancelTitle: "Cancel", onCancel: { dismiss() }) {
                onSaved(model.photosFailed)
                dismiss()
            }
            .background(Theme.bg)
            .screenTitle("Edit product")
        }
        .interactiveDismissDisabled(model.isSaving)
    }
}

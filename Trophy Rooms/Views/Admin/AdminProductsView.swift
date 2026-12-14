import SwiftUI

/// Every product, a page at a time. Editing one opens its own screen; here a
/// product is deleted, or merged into the one it duplicates.
struct AdminProductsView: View {
    fileprivate nonisolated struct Answer: Decodable { let products: [AdminData.Product]? }
    fileprivate static let pageSize = 50

    @EnvironmentObject private var adminViewModel: AdminViewModel
    @State private var pager = AdminPager<AdminData.Product>()
    @State private var search = ""
    @State private var deleting: AdminData.Product?
    @State private var merging: AdminData.Product?
    @State private var error: String?

    var body: some View {
        AdminPagedList(
            pager: pager,
            emptyIcon: .package,
            emptyTitle: search.isEmpty ? "No products yet" : "No products match",
            onRetry: { Task { await load() } }
        ) { product in
            NavigationLink(value: Route.product(id: product.id)) {
                AdminProductRow(product: product)
            }
            .swipeActions {
                // ADMIN-only on the API; TRUSTED users edit a product on its own screen
                if adminViewModel.isAdmin {
                    Button("Delete", role: .destructive) { deleting = product }
                    Button("Merge") { merging = product }.tint(Theme.text3)
                }
            }
        }
        .background(Theme.bg)
        .searchable(text: $search, prompt: "Search products")
        .navigationTitle("Products")
        .refreshable { await load() }
        .task(id: search) {
            if !search.isEmpty { try? await Task.sleep(for: .milliseconds(300)) }
            guard !Task.isCancelled else { return }
            await load()
        }
        .sheet(item: $merging) { product in
            AdminMergeProductSheet(product: product) { Task { await load() } }
        }
        .confirmationDialog("Delete \(deleting?.name ?? "")?", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }), titleVisibility: .visible) {
            Button("Delete product", role: .destructive) {
                guard let product = deleting else { return }
                Task {
                    do {
                        try await AdminAPI.write(AdminAPI.deleteProduct, ["id": product.id])
                        await load()
                    } catch {
                        self.error = error.localizedDescription
                    }
                }
            }
        } message: {
            Text("Its box photos go with it. A product with copies or buylist items can’t be deleted: merge it into another product instead.")
        }
        .adminAlert($error)
    }

    private func load() async {
        let term = search.trimmingCharacters(in: .whitespaces)
        await pager.reload { after in
            var variables: [String: Any] = [:]
            if !term.isEmpty { variables["search"] = term }
            if let after { variables["after"] = after }
            let answer: Answer = try await AdminAPI.read(AdminAPI.products, variables)
            let products = answer.products ?? []
            return (products, products.count == Self.pageSize ? products.last?.id : nil)
        }
    }
}

private struct AdminProductRow: View {
    let product: AdminData.Product

    var body: some View {
        HStack(spacing: 12) {
            RemoteImage(url: product.frontImageUrl, icon: "shippingbox")
                .frame(width: 40, height: 40)
                .clipShape(RoundedRectangle(cornerRadius: 4))
            AdminRowText(
                title: product.name,
                detail: [product.platform?.name ?? "", product.variant ?? ""].filter { !$0.isEmpty }.joined(separator: " · ")
            )
        }
    }
}

/// mergeId's copies, buylist items, releases and DLC move to the kept product, then it goes
private struct AdminMergeProductSheet: View {
    let product: AdminData.Product
    let onMerged: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var run = AdminRun()
    @State private var search = ""
    @State private var results: [AdminData.Product] = []
    @State private var keep: AdminData.Product?

    var body: some View {
        NavigationStack {
            List {
                Group {
                    Section {
                        ForEach(results.filter { $0.id != product.id }) { candidate in
                            Button { keep = candidate } label: { AdminProductRow(product: candidate) }
                        }
                    } footer: {
                        Text("Pick the product to keep. \(product.name) merges into it and is deleted.")
                    }
                    if let error = run.error { Text(error).foregroundStyle(Theme.destructive) }
                }
                .themedGroupedRows()
            }
            .themedGroupedList()
            .searchable(text: $search, placement: .navigationBarDrawer(displayMode: .always), prompt: "Product to keep")
            .navigationTitle("Merge \(product.name)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            }
            .task(id: search) {
                let term = search.trimmingCharacters(in: .whitespaces)
                guard !term.isEmpty else {
                    results = []
                    return
                }
                try? await Task.sleep(for: .milliseconds(300))
                guard !Task.isCancelled else { return }
                do {
                    let answer: AdminProductsView.Answer = try await AdminAPI.read(AdminAPI.products, ["search": term])
                    results = answer.products ?? []
                } catch is CancellationError {
                } catch {
                    run.error = error.localizedDescription
                }
            }
            .confirmationDialog(
                "Merge into \(keep?.name ?? "")?",
                isPresented: Binding(get: { keep != nil }, set: { if !$0 { keep = nil } }),
                titleVisibility: .visible
            ) {
                Button("Merge", role: .destructive) {
                    guard let keep else { return }
                    Task {
                        if await run({ try await AdminAPI.write(AdminAPI.mergeProducts, ["keepId": keep.id, "mergeId": product.id]) }) {
                            onMerged()
                            dismiss()
                        }
                    }
                }
            } message: {
                Text("\(product.name) is deleted. Its copies, buylist items, releases and DLC move to \(keep?.name ?? "the kept product"). This can’t be undone.")
            }
        }
    }
}

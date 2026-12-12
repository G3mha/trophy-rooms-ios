import SwiftUI

/// Marks a listing sold, with what it went for and when. The copy stays in the
/// collection: removing it would take the sale's record with it.
struct MarkAsSoldSheet: View {
    @Environment(\.dismiss) private var dismiss
    let item: SellListItem
    let onSold: () -> Void

    @State private var price: String
    @State private var soldOn = Date()
    @State private var busy = false
    @State private var error: String?

    init(item: SellListItem, onSold: @escaping () -> Void) {
        self.item = item
        self.onSold = onSold
        _price = State(initialValue: TypedPrice.text(item.price))
    }

    private var typedPrice: TypedPrice { TypedPrice(price) }

    var body: some View {
        NavigationStack {
            Form {
                Group {
                    Section {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.copy?.product?.name ?? "Copy")
                                .font(.headline)
                                .foregroundStyle(Theme.text)
                            if let asking = item.price {
                                Text("Listed at \(dollars(asking))")
                                    .font(.subheadline)
                                    .foregroundStyle(Theme.text2)
                            }
                        }
                    }

                    Section {
                        TextField("Sale price", text: $price)
                            .keyboardType(.decimalPad)
                        DatePicker("Sold on", selection: $soldOn, in: ...Date(), displayedComponents: .date)
                    } header: {
                        SectionLabel("Sale")
                    } footer: {
                        if !typedPrice.isValid {
                            Text("Enter the price as a number, like 25.00.")
                        }
                    }
                }
                .themedGroupedRows()
            }
            .themedGroupedList()
            .disabled(busy)
            .navigationTitle("Mark as sold")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                        .disabled(busy)
                }
                ToolbarItem(placement: .confirmationAction) {
                    if busy {
                        ProgressView()
                    } else {
                        Button("Sold") { Task { await save() } }
                            .disabled(!typedPrice.isValid)
                    }
                }
            }
            .alert("Something went wrong", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(error ?? "")
            }
        }
        .interactiveDismissDisabled(busy)
    }

    private func save() async {
        guard !busy else { return }
        busy = true
        defer { busy = false }
        let input: [String: Any] = [
            "salePrice": typedPrice.value ?? NSNull(),
            "soldAt": DateFormatting.releaseDateString(soldOn),
        ]
        do {
            _ = try await sendWrite(CollectionMutations.markAsSold, ["id": item.id, "input": input], \.markAsSold, or: "Couldn’t mark it as sold.")
            Haptics.success()
            onSold()
            dismiss()
        } catch {
            if !isCancellation(error) { self.error = error.localizedDescription }
        }
    }
}

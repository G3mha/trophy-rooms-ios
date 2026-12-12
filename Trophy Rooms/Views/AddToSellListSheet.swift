import SwiftUI

/// Lists a copy for sale, or edits its listing: the asking price, a link and
/// notes. The condition is the copy's own, so a change saves on the copy too.
struct AddToSellListSheet: View {
    @Environment(\.dismiss) private var dismiss
    let copy: Copy
    /// The listing being edited; nil to list the copy
    let listing: SellListItem?
    let onSaved: () -> Void

    @State private var condition: ItemCondition?
    @State private var price: String
    @State private var link: String
    @State private var notes: String
    @State private var busy = false
    @State private var error: String?

    init(copy: Copy, listing: SellListItem? = nil, onSaved: @escaping () -> Void) {
        self.copy = copy
        self.listing = listing
        self.onSaved = onSaved
        _condition = State(initialValue: copy.condition)
        _price = State(initialValue: TypedPrice.text(listing?.price))
        _link = State(initialValue: listing?.listingUrl ?? "")
        _notes = State(initialValue: listing?.notes ?? "")
    }

    private var typedPrice: TypedPrice { TypedPrice(price) }

    var body: some View {
        NavigationStack {
            Form {
                Group {
                    Section {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(copy.product?.name ?? "Copy")
                                .font(.headline)
                                .foregroundStyle(Theme.text)
                            Text(copy.product?.fullLine ?? "")
                                .font(.subheadline)
                                .foregroundStyle(Theme.text2)
                        }
                    }

                    Section {
                        Picker("Condition", selection: $condition) {
                            Text("Not set").tag(ItemCondition?.none)
                            ForEach(ItemCondition.allCases, id: \.self) { Text($0.label).tag(Optional($0)) }
                        }
                    } header: {
                        SectionLabel("Condition")
                    } footer: {
                        Text("It’s saved on your copy, so your collection shows it too.")
                    }

                    Section {
                        TextField("Asking price", text: $price)
                            .keyboardType(.decimalPad)
                        TextField("Listing link", text: $link)
                            .keyboardType(.URL)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                        TextField("Notes", text: $notes, axis: .vertical)
                            .lineLimit(3...6)
                    } header: {
                        SectionLabel("Listing")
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
            .navigationTitle(listing == nil ? "Sell this copy" : "Edit listing")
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
                        Button(listing == nil ? "List it" : "Save") { Task { await save() } }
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
        let trimmedLink = link.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedNotes = notes.trimmingCharacters(in: .whitespacesAndNewlines)
        let fields: [String: Any?] = [
            "price": typedPrice.value,
            "listingUrl": trimmedLink.isEmpty ? nil : trimmedLink,
            "notes": trimmedNotes.isEmpty ? nil : trimmedNotes,
        ]
        let input = fields.mapValues { $0 ?? NSNull() }
        do {
            // The condition first: a retry after a failed listing finds it saved
            if condition != copy.condition {
                let update: [String: Any] = ["condition": condition?.rawValue ?? NSNull()]
                _ = try await sendWrite(CollectionMutations.updateCopy, ["id": copy.id, "input": update], \.updateCopy, or: "Couldn’t save the condition.")
            }
            if let listing {
                _ = try await sendWrite(CollectionMutations.updateSellListItem, ["id": listing.id, "input": input], \.updateSellListItem, or: "Couldn’t save the listing.")
            } else {
                let added = try await sendWrite(
                    CollectionMutations.addToSellList,
                    ["input": input.merging(["copyId": copy.id]) { $1 }],
                    \.addToSellList,
                    or: "Couldn’t add it to your sell list."
                )
                // A copy already listed answers with its listing as it was, so the
                // details go on it too (this screen's sell list may not be loaded)
                if let id = added.item?.id {
                    _ = try await sendWrite(CollectionMutations.updateSellListItem, ["id": id, "input": input], \.updateSellListItem, or: "Couldn’t save the listing.")
                }
            }
            Haptics.success()
            onSaved()
            dismiss()
        } catch {
            if !isCancellation(error) { self.error = error.localizedDescription }
        }
    }
}

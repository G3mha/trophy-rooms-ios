import SwiftUI

/// The app's single pagination control: secondary buttons for the steps and
/// a tappable page indicator that opens the jump sheet.
struct PaginationBar: View {
    let currentPage: Int
    let totalPages: Int
    let totalCount: Int?
    /// Noun for the total ("games", "bundles") - omitted when totalCount is nil
    let itemNoun: String
    let isLoading: Bool
    /// Adds first/last jumps - useful for admin data management, noise on browse
    let showsEndJumps: Bool
    let onGoToPage: (Int) -> Void

    @State private var showJumpSheet = false

    init(
        currentPage: Int,
        totalPages: Int,
        totalCount: Int? = nil,
        itemNoun: String = "items",
        isLoading: Bool = false,
        showsEndJumps: Bool = false,
        onGoToPage: @escaping (Int) -> Void
    ) {
        self.currentPage = currentPage
        self.totalPages = totalPages
        self.totalCount = totalCount
        self.itemNoun = itemNoun
        self.isLoading = isLoading
        self.showsEndJumps = showsEndJumps
        self.onGoToPage = onGoToPage
    }

    private var canGoBack: Bool { currentPage > 1 && !isLoading }
    private var canGoForward: Bool { currentPage < totalPages && !isLoading }

    var body: some View {
        VStack(spacing: 6) {
            HStack(spacing: 10) {
                if showsEndJumps {
                    stepButton("chevron.backward.2", enabled: canGoBack) { onGoToPage(1) }
                }
                stepButton("chevron.backward", enabled: canGoBack) { onGoToPage(currentPage - 1) }

                Spacer(minLength: 8)

                pageIndicator

                Spacer(minLength: 8)

                stepButton("chevron.forward", enabled: canGoForward) { onGoToPage(currentPage + 1) }
                if showsEndJumps {
                    stepButton("chevron.forward.2", enabled: canGoForward) { onGoToPage(totalPages) }
                }
            }

            if let totalCount {
                Text("\(totalCount.formatted()) \(itemNoun)")
                    .font(.caption2)
                    .foregroundStyle(Theme.text3)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(alignment: .top) {
            // A hairline instead of a material bar
            Hairline()
        }
        .sheet(isPresented: $showJumpSheet) {
            PageJumpSheet(currentPage: currentPage, totalPages: totalPages) { page in
                showJumpSheet = false
                onGoToPage(page)
            }
            .presentationDetents([.height(280)])
            .presentationDragIndicator(.visible)
        }
    }

    private func stepButton(_ symbol: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 14, weight: .semibold))
        }
        .buttonStyle(.secondary)
        .disabled(!enabled)
        .accessibilityLabel(accessibilityLabel(for: symbol))
    }

    private var pageIndicator: some View {
        Button {
            showJumpSheet = true
        } label: {
            HStack(spacing: 5) {
                if isLoading {
                    ProgressView()
                        .controlSize(.small)
                } else {
                    Text("Page")
                        .foregroundStyle(Theme.text2)
                    Text("\(currentPage)")
                        .foregroundStyle(Theme.text)
                    Text("/ \(totalPages.formatted())")
                        .foregroundStyle(Theme.text3)
                }
            }
            .monospacedDigit()
        }
        .buttonStyle(.secondary)
        .disabled(isLoading || totalPages <= 1)
        .accessibilityLabel("Page \(currentPage) of \(totalPages). Tap to jump to a page.")
    }

    private func accessibilityLabel(for symbol: String) -> String {
        switch symbol {
        case "chevron.backward.2": return "First page"
        case "chevron.backward": return "Previous page"
        case "chevron.forward": return "Next page"
        default: return "Last page"
        }
    }
}

// MARK: - Jump sheet

/// Type a destination instead of spinning a wheel - a catalog can run to
/// thousands of pages, where a wheel picker is unusable.
private struct PageJumpSheet: View {
    let currentPage: Int
    let totalPages: Int
    let onSelect: (Int) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var entry: String
    @FocusState private var fieldFocused: Bool

    init(currentPage: Int, totalPages: Int, onSelect: @escaping (Int) -> Void) {
        self.currentPage = currentPage
        self.totalPages = totalPages
        self.onSelect = onSelect
        self._entry = State(initialValue: "\(currentPage)")
    }

    private var parsedPage: Int? {
        guard let value = Int(entry), value >= 1, value <= totalPages else { return nil }
        return value
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 18) {
                TextField("", text: $entry)
                    .font(Theme.display(34, relativeTo: .largeTitle).monospacedDigit())
                    .foregroundStyle(Theme.text)
                    .multilineTextAlignment(.center)
                    .keyboardType(.numberPad)
                    .focused($fieldFocused)
                    .padding(.vertical, 12)
                    .background(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(Theme.surface)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .strokeBorder(parsedPage == nil ? Theme.text2 : Theme.lineStrong, lineWidth: 1)
                    )
                    .accessibilityLabel("Page number")

                Text("1 – \(totalPages.formatted())")
                    .font(.caption)
                    .foregroundStyle(Theme.text3)

                HStack(spacing: 10) {
                    Button("First") { onSelect(1) }
                        .buttonStyle(.secondary)
                    Button("Last") { onSelect(totalPages) }
                        .buttonStyle(.secondary)
                }

                Spacer()
            }
            .padding(20)
            .background(Theme.bg)
            .navigationTitle("Jump to page")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Go") {
                        if let page = parsedPage { onSelect(page) }
                    }
                    .fontWeight(.semibold)
                    .disabled(parsedPage == nil)
                }
            }
        }
        .onAppear { fieldFocused = true }
    }
}

#Preview {
    VStack {
        Spacer()
        PaginationBar(currentPage: 1, totalPages: 1905, totalCount: 47612, itemNoun: "games") { _ in }
        PaginationBar(currentPage: 47, totalPages: 1905, totalCount: 47612, itemNoun: "games", showsEndJumps: true) { _ in }
    }
    .background(Theme.bg)
}

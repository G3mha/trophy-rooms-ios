import SwiftUI

/// Items with open reports, newest first; admins only. Opening one shows its
/// reports and the actions for that kind of item.
struct AdminReportsView: View {
    private struct Answer: Decodable { let reportQueue: [ReportGroup] }

    @State private var groups: [ReportGroup]?
    @State private var loadError: String?

    var body: some View {
        Group {
            if let groups {
                if groups.isEmpty {
                    EmptyStateView(icon: "flag", title: "No open reports.")
                } else {
                    List {
                        Group {
                            ForEach(groups) { group in
                                NavigationLink {
                                    AdminReportDetailView(group: group) { await load(keeping: group.id) }
                                } label: {
                                    row(group)
                                }
                            }
                        }
                        .themedGroupedRows()
                    }
                    .listStyle(.insetGrouped)
                    .themedGroupedList()
                }
            } else if let loadError {
                ErrorStateView(loadError) {
                    self.loadError = nil
                    Task { await load() }
                }
            } else {
                CabinetLoadingView("Loading reports")
            }
        }
        .background(Theme.bg)
        .navigationTitle("Reports")
        .navigationBarTitleDisplayMode(.inline)
        .task { await load() }
    }

    private func row(_ group: ReportGroup) -> some View {
        HStack(spacing: 12) {
            if group.target == .user {
                ProfileAvatar(url: group.imageUrl, name: group.title, userId: group.targetId, size: 40)
            } else {
                GameCoverCell(coverUrl: group.imageUrl, title: group.title)
                    .frame(width: 40)
                    .accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(group.title)
                    .foregroundStyle(Theme.text)
                Text(detail(group))
                    .font(.footnote)
                    .foregroundStyle(Theme.text2)
            }
        }
    }

    private func detail(_ group: ReportGroup) -> String {
        let kind = switch group.target {
        case .user: "Profile"
        case .product: "Product"
        case .list: "List"
        }
        let reasons = group.reasons.map(\.label).joined(separator: ", ")
        return "\(kind) · \(group.count) \(group.count == 1 ? "report" : "reports") · \(reasons)"
    }

    /// Reloads the queue; true while `id` is still in it
    @discardableResult
    private func load(keeping id: String? = nil) async -> Bool {
        do {
            let answer: Answer = try await AdminAPI.read(AdminAPI.reportQueue)
            groups = answer.reportQueue
            return id.map { id in answer.reportQueue.contains { $0.id == id } } ?? true
        } catch {
            if groups == nil { loadError = error.localizedDescription }
            return true
        }
    }
}

/// One reported item: its reports, a link to it, and what an admin can do
struct AdminReportDetailView: View {
    let group: ReportGroup
    /// Reloads the queue behind this screen; true while this item is still in it
    let reload: () async -> Bool

    @Environment(\.dismiss) private var dismiss
    @State private var reports: [ReportEntry]?
    @State private var loadError: String?
    @State private var busy = false
    @State private var error: String?
    @State private var suspending = false
    @State private var reason = ""
    @State private var deleting = false

    private struct Answer: Decodable { let reportsFor: [ReportEntry] }

    var body: some View {
        List {
            Group {
                Section {
                    if let route {
                        NavigationLink(value: route) {
                            Label("Open \(group.title)", systemImage: "arrow.up.right.square")
                        }
                    }
                    if group.target == .product, let route {
                        // The product screen holds the editor
                        NavigationLink(value: route) {
                            Label("Edit", systemImage: "pencil")
                        }
                    }
                } header: {
                    SectionLabel(group.title)
                }

                Section {
                    if let reports {
                        ForEach(Array(reports.enumerated()), id: \.offset) { _, report in
                            VStack(alignment: .leading, spacing: 4) {
                                Text(report.reason.label)
                                    .foregroundStyle(Theme.text)
                                if let details = report.details, !details.isEmpty {
                                    Text(details)
                                        .font(.subheadline)
                                        .foregroundStyle(Theme.text2)
                                }
                                Text([report.reporter?.name ?? "Deleted account", report.createdAt?.asDate?.formatted(date: .abbreviated, time: .omitted)]
                                    .compactMap { $0 }.joined(separator: " · "))
                                    .font(.footnote)
                                    .foregroundStyle(Theme.text3)
                            }
                        }
                    } else if let loadError {
                        Text(loadError).foregroundStyle(Theme.destructive)
                    } else {
                        ProgressView()
                    }
                } header: {
                    SectionLabel("Reports")
                }

                Section {
                    ForEach(ModerationAction.allowed(for: group.target), id: \.self) { action in
                        // Suspend needs a person behind the item
                        if action != .suspendOwner || group.ownerId != nil {
                            Button(label(action), role: action == .suspendOwner ? .destructive : nil) {
                                if action == .suspendOwner { suspending = true } else { Task { await moderate(action) } }
                            }
                        }
                    }
                    if group.target != .user {
                        Button("Delete", role: .destructive) { deleting = true }
                    }
                } header: {
                    SectionLabel("Actions")
                }
                .disabled(busy)
            }
            .themedGroupedRows()
        }
        .listStyle(.insetGrouped)
        .themedGroupedList()
        .navigationTitle("Report")
        .navigationBarTitleDisplayMode(.inline)
        .adminAlert($error)
        .alert("Suspend?", isPresented: $suspending) {
            TextField("Reason (optional)", text: $reason)
            Button("Cancel", role: .cancel) { reason = "" }
            Button("Suspend", role: .destructive) { Task { await moderate(.suspendOwner, reason: reason) } }
        } message: {
            Text("They can't write anything and see a notice until you unsuspend them.")
        }
        .confirmationDialog("Delete \(group.title)?", isPresented: $deleting, titleVisibility: .visible) {
            Button("Delete", role: .destructive) { Task { await delete() } }
        } message: {
            Text(group.target == .product ? "A product with copies or buylist items can't be deleted." : "This can't be undone.")
        }
        .task { await loadReports() }
    }

    private var route: Route? {
        switch group.target {
        case .user: .user(id: group.targetId)
        case .product: .product(id: group.targetId)
        case .list: group.gameSlug.map { .game(slug: $0) }
        }
    }

    private func label(_ action: ModerationAction) -> String {
        action == .suspendOwner && group.target == .user ? "Suspend \(group.title)" : action == .suspendOwner ? "Suspend owner" : action.label
    }

    private func loadReports() async {
        do {
            let answer: Answer = try await AdminAPI.read(AdminAPI.reportsFor, ["target": group.target.rawValue, "targetId": group.targetId])
            reports = answer.reportsFor
        } catch {
            loadError = error.localizedDescription
        }
    }

    private func moderate(_ action: ModerationAction, reason: String = "") async {
        var input: [String: Any] = ["target": group.target.rawValue, "targetId": group.targetId, "action": action.rawValue]
        let trimmed = reason.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty { input["reason"] = trimmed }
        self.reason = ""
        await run { try await AdminAPI.write(AdminAPI.moderate, ["input": input]) }
    }

    private func delete() async {
        await run {
            switch group.target {
            case .product: try await AdminAPI.write(AdminAPI.deleteProduct, ["id": group.targetId])
            case .list: try await AdminAPI.write(AdminAPI.deleteAchievementSet, ["id": group.targetId])
            case .user: break
            }
        }
    }

    /// After any action, done or refused, the queue is read again: an item deleted
    /// meanwhile is gone from it, and this screen closes instead of showing it stale
    private func run(_ work: () async throws -> Void) async {
        busy = true
        defer { busy = false }
        do {
            try await work()
            _ = await reload()
            dismiss()
        } catch {
            // Gone from the queue (deleted or closed meanwhile): nothing left to act on
            if await reload() {
                self.error = error.localizedDescription
            } else {
                dismiss()
            }
        }
    }
}

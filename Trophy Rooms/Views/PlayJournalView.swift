import SwiftUI

/// The play journal: sessions logged on runs, by day, with the streak and the
/// week's and all-time totals. Sessions are logged here.
struct PlayJournalView: View {
    @EnvironmentObject private var authManager: AuthManager
    @State private var model = PlayJournalViewModel()
    @State private var showLogSheet = false
    @State private var showAuth = false
    @State private var editingSession: PlaySession?

    var body: some View {
        Group {
            if !authManager.isSignedIn {
                SignInPrompt(icon: .calendarClock, message: "Sign in to keep a play journal") { showAuth = true }
            } else if let sessions = model.sessions {
                if sessions.isEmpty {
                    EmptyStateView(
                        icon: .calendarClock,
                        title: "No play sessions yet",
                        subtitle: "Log what you played and for how long.",
                        actionTitle: "Log a session"
                    ) {
                        showLogSheet = true
                    }
                } else {
                    journalList
                }
            } else if let error = model.loadError {
                ErrorStateView(error) { Task { await model.load() } }
            } else {
                CabinetLoadingView("Loading journal")
            }
        }
        .background(Theme.bg)
        .navigationTitle("Play journal")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if authManager.isSignedIn, model.sessions?.isEmpty == false {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showLogSheet = true
                    } label: {
                        Image(systemName: "plus")
                    }
                    .accessibilityLabel("Log a session")
                }
            }
        }
        .sheet(isPresented: $showAuth) {
            AuthView()
        }
        .sheet(isPresented: $showLogSheet) {
            LogPlaySheet(model: model)
        }
        .sheet(item: $editingSession) { session in
            EditPlaySessionSheet(session: session, model: model)
        }
        .alert("Something went wrong", isPresented: showsError) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(model.error ?? "")
        }
        .task {
            if authManager.isSignedIn {
                await model.load()
            }
        }
    }

    private var showsError: Binding<Bool> {
        Binding(get: { model.error != nil }, set: { if !$0 { model.error = nil } })
    }

    private var journalList: some View {
        List {
            if let stats = model.stats {
                Section {
                    PlayStatsHeader(stats: stats)
                        .listRowBackground(Theme.bg)
                        .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 16, trailing: 16))
                        .listRowSeparator(.hidden)
                }
            }

            ForEach(model.dayGroups) { group in
                Section {
                    ForEach(group.sessions) { session in
                        PlaySessionRow(session: session)
                            .listRowBackground(Theme.bg)
                            .listRowSeparatorTint(Theme.line)
                            .contentShape(Rectangle())
                            .onTapGesture {
                                editingSession = session
                            }
                            .accessibilityAddTraits(.isButton)
                            .accessibilityHint("Edits the session")
                            .swipeActions(edge: .trailing) {
                                Button(role: .destructive) {
                                    Task { await model.delete(id: session.id) }
                                } label: {
                                    Label("Delete", systemImage: "trash")
                                }
                                .tint(Theme.destructive)
                                Button {
                                    editingSession = session
                                } label: {
                                    Label("Edit", systemImage: "pencil")
                                }
                            }
                    }
                } header: {
                    HStack {
                        SectionLabel(group.label)
                        Spacer()
                        Text(formatPlayMinutes(group.totalMinutes))
                            .font(.caption.weight(.semibold).monospacedDigit())
                            .foregroundStyle(Theme.text3)
                    }
                }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .contentMargins(.bottom, 40, for: .scrollContent)
        .refreshable {
            await model.load()
        }
    }
}

/// The streak, this week and all time, each number once
private struct PlayStatsHeader: View {
    let stats: PlayStats

    var body: some View {
        HStack(alignment: .top, spacing: 24) {
            StatCard(
                title: "Streak",
                value: stats.currentStreakDays == 1 ? "1 day" : "\(stats.currentStreakDays) days",
                icon: "flame",
                color: Theme.text2
            )
            StatCard(title: "This week", value: formatPlayMinutes(stats.thisWeekMinutes), icon: "calendar", color: Theme.text2)
            StatCard(title: "All time", value: formatPlayMinutes(stats.totalMinutes), icon: "clock", color: Theme.text2)
            Spacer(minLength: 0)
        }
    }
}

private struct PlaySessionRow: View {
    let session: PlaySession

    var body: some View {
        let release = session.run?.release
        let game = release?.edition?.game
        let detail = [release?.platform?.name, session.notes].compactMap { $0 }.filter { !$0.isEmpty }

        HStack(spacing: 12) {
            GameCoverCell(coverUrl: release?.coverUrl ?? game?.coverUrl, title: game?.title ?? "")
                .frame(width: 40)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                Text(game?.title ?? "")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.text)
                    .lineLimit(1)
                if !detail.isEmpty {
                    Text(detail.joined(separator: " · "))
                        .font(.footnote)
                        .foregroundStyle(Theme.text2)
                        .lineLimit(2)
                }
            }

            Spacer(minLength: 8)

            Text(formatPlayMinutes(session.minutes ?? 0))
                .font(.subheadline.weight(.semibold).monospacedDigit())
                .foregroundStyle(Theme.text)
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
    }
}

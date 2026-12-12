import SwiftUI

/// Everyone the viewer blocked, each with Unblock
struct BlockedPeopleView: View {
    private struct Answer: Decodable { let myBlockedUsers: [BlockedPerson] }

    @State private var people: [BlockedPerson]?
    @State private var loadError: String?
    @State private var busyId: String?
    @State private var actionError: String?

    var body: some View {
        Group {
            if let people {
                if people.isEmpty {
                    EmptyStateView(icon: "nosign", title: "You haven't blocked anyone")
                } else {
                    List {
                        Group {
                            ForEach(people) { person in
                                HStack(spacing: 12) {
                                    ProfileAvatar(url: person.avatarUrl, name: person.name, userId: person.id, size: 40)
                                    Text(playerDisplayName(person.name, id: person.id))
                                        .foregroundStyle(Theme.text)
                                    Spacer()
                                    if busyId == person.id {
                                        ProgressView()
                                    } else {
                                        Button("Unblock") { Task { await unblock(person) } }
                                            .buttonStyle(.secondary)
                                            .disabled(busyId != nil)
                                    }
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
                CabinetLoadingView("Loading blocked people")
            }
        }
        .background(Theme.bg)
        .navigationTitle("Blocked people")
        .navigationBarTitleDisplayMode(.inline)
        .adminAlert($actionError)
        .task { await load() }
    }

    private func load() async {
        do {
            let answer: Answer = try await AdminAPI.read(ModerationAPI.blockedPeople)
            people = answer.myBlockedUsers
        } catch {
            loadError = error.localizedDescription
        }
    }

    private func unblock(_ person: BlockedPerson) async {
        busyId = person.id
        do {
            try await ModerationAPI.setBlocked(false, userId: person.id)
            people?.removeAll { $0.id == person.id }
        } catch {
            actionError = error.localizedDescription
        }
        busyId = nil
    }
}

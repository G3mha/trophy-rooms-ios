import SwiftUI

struct AdminPlatformsView: View {
    private nonisolated struct Answer: Decodable { let platforms: [AdminData.Platform]? }

    @State private var pager = AdminPager<AdminData.Platform>()
    @State private var editing: Target?
    @State private var deleting: AdminData.Platform?
    @State private var error: String?

    private enum Target: Identifiable {
        case new
        case edit(String)
        var id: String {
            switch self {
            case .new: "new"
            case .edit(let id): id
            }
        }
    }

    var body: some View {
        AdminPagedList(pager: pager, emptyIcon: .gamepad, emptyTitle: "No platforms yet", onRetry: { Task { await load() } }) { platform in
            Button { editing = .edit(platform.id) } label: {
                AdminRowText(title: platform.name, detail: detail(platform))
            }
            .swipeActions {
                Button("Delete", role: .destructive) { deleting = platform }
            }
        }
        .background(Theme.bg)
        .navigationTitle("Platforms")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("Add platform", systemImage: "plus") { editing = .new }
            }
        }
        .refreshable { await load() }
        .task { await load() }
        .sheet(item: $editing) { target in
            switch target {
            case .new:
                AdminPlatformSheet(platform: nil, platforms: pager.items, onChanged: { Task { await load() } })
            case .edit(let id):
                AdminPlatformSheet(
                    platform: pager.items.first { $0.id == id },
                    platforms: pager.items,
                    onChanged: { Task { await load() } }
                )
            }
        }
        .confirmationDialog("Delete \(deleting?.name ?? "")?", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }), titleVisibility: .visible) {
            Button("Delete platform", role: .destructive) {
                guard let platform = deleting else { return }
                Task {
                    do {
                        try await AdminAPI.write(AdminAPI.deletePlatform, ["id": platform.id])
                        await load()
                    } catch {
                        self.error = error.localizedDescription
                    }
                }
            }
        } message: {
            Text("Its launch dates go with it. The API refuses while games are released for it.")
        }
        .adminAlert($error)
    }

    private func detail(_ platform: AdminData.Platform) -> String {
        [AdminLabels.label(AdminLabels.platformKinds, platform.kind), platform.slug ?? ""]
            .filter { !$0.isEmpty }.joined(separator: " · ")
    }

    private func load() async {
        await pager.reload { _ in
            let answer: Answer = try await AdminAPI.read(AdminAPI.platforms)
            return (answer.platforms ?? [], nil)
        }
    }
}

/// A platform's details, and once it exists its launch dates and what it plays
struct AdminPlatformSheet: View {
    let platform: AdminData.Platform?
    let platforms: [AdminData.Platform]
    let onChanged: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var run = AdminRun()
    @State private var name: String
    @State private var slug = ""
    @State private var kind: String
    @State private var hasReleases: Bool
    @State private var description: String
    @State private var pictureUrl: String
    @State private var launch: LaunchTarget?
    @State private var addingPlays = false

    private struct LaunchTarget: Identifiable {
        let launch: AdminData.Launch?
        var id: String { launch?.id ?? "new" }
    }

    init(platform: AdminData.Platform?, platforms: [AdminData.Platform], onChanged: @escaping () -> Void) {
        self.platform = platform
        self.platforms = platforms
        self.onChanged = onChanged
        _name = State(initialValue: platform?.name ?? "")
        _kind = State(initialValue: platform?.kind ?? "CONSOLE")
        _hasReleases = State(initialValue: platform?.hasReleases ?? true)
        _description = State(initialValue: platform?.description ?? "")
        _pictureUrl = State(initialValue: platform?.consolePictureUrl ?? "")
    }

    var body: some View {
        AdminFormSheet(
            entityName: "platform",
            isEditing: platform != nil,
            isSaving: run.busy,
            isValid: !name.trimmingCharacters(in: .whitespaces).isEmpty,
            errorMessage: run.error,
            onCancel: { dismiss() },
            onSave: { Task { await save() } }
        ) {
            Section {
                TextField("Name", text: $name)
                if platform == nil {
                    TextField("Slug (made from the name when empty)", text: $slug)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                }
                AdminPicker(title: "Kind", selection: $kind, choices: AdminLabels.platformKinds)
                Toggle("Games are released for it", isOn: $hasReleases)
            }
            Section {
                TextField("Description", text: $description, axis: .vertical)
                TextField("Picture URL", text: $pictureUrl)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .keyboardType(.URL)
            }
            if let platform {
                Section {
                    ForEach(platform.launchDates ?? []) { launch in
                        Button { self.launch = LaunchTarget(launch: launch) } label: {
                            AdminRowText(
                                title: AdminLabels.label(AdminLabels.launchRegions, launch.region),
                                detail: AdminDate.text(launch.date)
                            )
                        }
                    }
                    // One per region: with every region taken there's nothing to add
                    if (platform.launchDates ?? []).count < AdminLabels.launchRegions.count {
                        Button("Add a launch date") { launch = LaunchTarget(launch: nil) }
                    }
                } header: {
                    SectionLabel("Launch dates")
                }
                Section {
                    ForEach(platform.compatibleWith ?? []) { plays in
                        AdminRowText(
                            title: plays.platform.label,
                            detail: [AdminLabels.label(AdminLabels.playMethods, plays.method), plays.note ?? ""]
                                .filter { !$0.isEmpty }.joined(separator: " · ")
                        )
                    }
                    Button("Add what it plays") { addingPlays = true }
                } header: {
                    SectionLabel("Plays")
                }
            }
        }
        .sheet(item: $launch) { target in
            AdminLaunchDateSheet(platformId: platform?.id ?? "", launch: target.launch, taken: (platform?.launchDates ?? []).map(\.region), onChanged: onChanged)
        }
        .sheet(isPresented: $addingPlays) {
            if let platform {
                AdminPlaysSheet(device: platform, others: platforms.filter { $0.id != platform.id }, onChanged: onChanged)
            }
        }
    }

    private func save() async {
        var input: [String: Any] = [
            "name": name.trimmingCharacters(in: .whitespaces),
            "kind": kind,
            "hasReleases": hasReleases,
            "description": adminText(description),
            "consolePictureUrl": adminText(pictureUrl)
        ]
        let saved = await run {
            if let platform {
                try await AdminAPI.write(AdminAPI.updatePlatform, ["id": platform.id, "input": input])
            } else {
                let trimmed = slug.trimmingCharacters(in: .whitespaces)
                if !trimmed.isEmpty { input["slug"] = trimmed }
                try await AdminAPI.write(AdminAPI.createPlatform, ["input": input])
            }
        }
        if saved {
            onChanged()
            dismiss()
        }
    }
}

/// One launch date: the region of a new one, or a new day for an existing one
struct AdminLaunchDateSheet: View {
    let platformId: String
    let launch: AdminData.Launch?
    let taken: [String]
    let onChanged: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var run = AdminRun()
    @State private var region: String
    @State private var date: Date?
    @State private var confirmingDelete = false

    init(platformId: String, launch: AdminData.Launch?, taken: [String], onChanged: @escaping () -> Void) {
        self.platformId = platformId
        self.launch = launch
        self.taken = taken
        self.onChanged = onChanged
        _region = State(initialValue: launch?.region ?? AdminLabels.launchRegions.first { !taken.contains($0.value) }?.value ?? "OTHER")
        _date = State(initialValue: AdminDate.date(launch?.date) ?? .now)
    }

    var body: some View {
        AdminFormSheet(
            title: launch == nil ? "New launch date" : "Edit launch date",
            isEditing: launch != nil,
            isSaving: run.busy,
            isValid: date != nil,
            errorMessage: run.error,
            onCancel: { dismiss() },
            onSave: { Task { await save() } }
        ) {
            Section {
                if launch == nil {
                    Picker("Region", selection: $region) {
                        ForEach(AdminLabels.launchRegions.filter { !taken.contains($0.value) }, id: \.value) { Text($0.label).tag($0.value) }
                    }
                } else {
                    LabeledContent("Region", value: AdminLabels.label(AdminLabels.launchRegions, region))
                }
                DatePicker("Date", selection: Binding(get: { date ?? .now }, set: { date = $0 }), displayedComponents: .date)
                    .environment(\.timeZone, AdminDate.utc)
            }
            if let launch {
                Section {
                    Button("Delete launch date", role: .destructive) { confirmingDelete = true }
                }
                .confirmationDialog("Delete this launch date?", isPresented: $confirmingDelete, titleVisibility: .visible) {
                    Button("Delete", role: .destructive) {
                        Task {
                            if await run({ try await AdminAPI.write(AdminAPI.deletePlatformRelease, ["id": launch.id]) }) {
                                onChanged()
                                dismiss()
                            }
                        }
                    }
                }
            }
        }
    }

    private func save() async {
        guard let date else { return }
        let saved = await run {
            if let launch {
                try await AdminAPI.write(AdminAPI.updatePlatformRelease, ["id": launch.id, "input": ["date": AdminDate.iso(date)]])
            } else {
                try await AdminAPI.write(AdminAPI.createPlatformRelease, ["input": ["platformId": platformId, "region": region, "date": AdminDate.iso(date)]])
            }
        }
        if saved {
            onChanged()
            dismiss()
        }
    }
}

/// What a platform plays: asking again for a platform and method changes the note
struct AdminPlaysSheet: View {
    let device: AdminData.Platform
    let others: [AdminData.Platform]
    let onChanged: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var run = AdminRun()
    @State private var playsId = ""
    @State private var method = "BACKWARD_COMPATIBLE"
    @State private var note = ""

    var body: some View {
        AdminFormSheet(
            title: "\(device.name) plays",
            isEditing: true,
            isSaving: run.busy,
            isValid: !playsId.isEmpty,
            errorMessage: run.error,
            onCancel: { dismiss() },
            onSave: { Task { await save() } }
        ) {
            Section {
                Picker("Platform", selection: $playsId) {
                    Text("Pick a platform").tag("")
                    ForEach(others) { Text($0.name).tag($0.id) }
                }
                AdminPicker(title: "How", selection: $method, choices: AdminLabels.playMethods)
                TextField("Note", text: $note)
            }
        }
    }

    private func save() async {
        let saved = await run {
            try await AdminAPI.write(AdminAPI.setCompatibility, [
                "deviceId": device.id, "playsId": playsId, "method": method, "note": adminText(note)
            ])
        }
        if saved {
            onChanged()
            dismiss()
        }
    }
}

import SwiftUI

// MARK: - Log Play Sheet

/// Logs a session on a run: pick one of the viewer's runs (playing first, then
/// the ones logged lately) or start one in the run editor, tap a duration, log.
/// The day defaults to today, with "Yesterday" one tap away and a calendar
/// for any other.
struct LogPlaySheet: View {
    @Environment(\.dismiss) private var dismiss
    let model: PlayJournalViewModel

    @State private var selectedRunId: String?
    @State private var minutes = 60
    @State private var dayChoice: DayChoice = .today
    @State private var customDate = Date()
    @State private var notes = ""
    @State private var searchText = ""
    @State private var isSaving = false
    @State private var error: String?
    @State private var startsRun = false

    enum DayChoice: String, CaseIterable {
        case today = "Today"
        case yesterday = "Yesterday"
        case other = "Other"
    }

    private var playedOnDate: Date {
        switch dayChoice {
        case .today: return Date()
        case .yesterday: return Calendar.current.date(byAdding: .day, value: -1, to: Date()) ?? Date()
        case .other: return customDate
        }
    }

    /// The runs ordered by how likely they are to be logged: playing first,
    /// then the ones logged most recently, then A to Z
    private var candidates: [Run] {
        let recent = (model.sessions ?? []).prefix(30).compactMap { $0.run?.id }

        func rank(_ run: Run) -> (Int, Int) {
            if run.status == .PLAYING { return (0, 0) }
            if let index = recent.firstIndex(of: run.id) { return (1, index) }
            return (2, 0)
        }

        var runs = model.runs ?? []
        if !searchText.isEmpty {
            runs = runs.filter { title($0).localizedCaseInsensitiveContains(searchText) }
        }
        return runs.sorted { lhs, rhs in
            let (l, r) = (rank(lhs), rank(rhs))
            if l != r { return l < r }
            return title(lhs).localizedCaseInsensitiveCompare(title(rhs)) == .orderedAscending
        }
    }

    private var canSave: Bool {
        !isSaving && minutes >= 1 && model.runs?.contains { $0.id == selectedRunId } == true
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    runPicker

                    DurationPicker(minutes: $minutes)

                    VStack(alignment: .leading, spacing: 8) {
                        SectionLabel("When")

                        Picker("When", selection: $dayChoice) {
                            ForEach(DayChoice.allCases, id: \.self) { choice in
                                Text(choice.rawValue).tag(choice)
                            }
                        }
                        .pickerStyle(.segmented)

                        if dayChoice == .other {
                            DatePicker("Played on", selection: $customDate, in: ...Date(), displayedComponents: .date)
                        }
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        SectionLabel("Notes")
                        TextField("Beat the water temple (optional)", text: $notes, axis: .vertical)
                            .lineLimit(2...4)
                            .fieldBox()
                    }

                    Button {
                        save()
                    } label: {
                        Group {
                            if isSaving {
                                ProgressView()
                                    .tint(Theme.bg)
                            } else {
                                Text("Log \(formatPlayMinutes(minutes))")
                            }
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.primary)
                    .disabled(!canSave)
                }
                .padding()
            }
            .background(Theme.bg)
            .navigationTitle("Log a session")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
            .alert("Something went wrong", isPresented: showsError) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(error ?? "")
            }
            .sheet(isPresented: $startsRun) {
                RunEditorSheet(release: nil, gameTitle: nil, runTick: model.runTick) { outcome in
                    guard case .saved(let run) = outcome else { return }
                    model.started(run)
                    searchText = ""
                    selectedRunId = run.id
                }
            }
        }
        .presentationDetents([.large])
        .interactiveDismissDisabled(isSaving)
        .task {
            await model.loadRuns()
            if selectedRunId == nil {
                selectedRunId = candidates.first?.id
            }
        }
    }

    private var showsError: Binding<Bool> {
        Binding(get: { error != nil }, set: { if !$0 { error = nil } })
    }

    @ViewBuilder
    private var runPicker: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionLabel("Run")

            if let runs = model.runs {
                if !runs.isEmpty {
                    TextField("Search your runs", text: $searchText)
                        .autocorrectionDisabled()
                        .fieldBox()

                    ScrollView(.horizontal, showsIndicators: false) {
                        LazyHStack(alignment: .top, spacing: 10) {
                            ForEach(candidates) { run in
                                runCard(run, among: runs)
                            }
                        }
                        .padding(.vertical, 2)
                    }
                }

                Button {
                    startsRun = true
                } label: {
                    Label(runs.isEmpty ? "Start a run" : "Start a new run", systemImage: "plus")
                }
                .buttonStyle(.secondary)
            } else if model.runsFailed {
                // Without the runs, "Start a run" could start one that's already there
                HStack(alignment: .firstTextBaseline) {
                    Text("Couldn’t load your runs.")
                        .font(.subheadline)
                        .foregroundStyle(Theme.text3)
                    Spacer(minLength: 8)
                    Button("Try again") { Task { await model.loadRuns() } }
                        .buttonStyle(.ghost)
                        .frame(minHeight: 44)
                }
            } else {
                CabinetLoadingView("Loading your runs")
                    .frame(height: 120)
            }
        }
    }

    private func runCard(_ run: Run, among runs: [Run]) -> some View {
        let selected = selectedRunId == run.id
        let ofRelease = Runs.of(runs, releaseId: run.release?.id)
        // "Nintendo Switch · Run 2"
        let caption = [run.release?.platform?.name, ofRelease.count > 1 ? Runs.label(run, among: ofRelease) : nil]
            .compactMap { $0 }
            .joined(separator: " · ")

        return Button {
            Motion.animate(.easeInOut(duration: 0.15)) {
                selectedRunId = run.id
            }
        } label: {
            VStack(alignment: .leading, spacing: 4) {
                GameCoverCell(coverUrl: run.release?.coverUrl ?? run.release?.edition?.game?.coverUrl, title: title(run))
                    .padding(2)
                    .overlay(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .strokeBorder(selected ? Theme.text : .clear, lineWidth: 2)
                    )
                Text(title(run))
                    .font(.caption2)
                    .lineLimit(1)
                    .foregroundStyle(selected ? Theme.text : Theme.text2)
                Text(caption)
                    .font(.caption2)
                    .lineLimit(1)
                    .foregroundStyle(Theme.text3)
            }
            .frame(width: 76)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel([title(run), caption].filter { !$0.isEmpty }.joined(separator: ", "))
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
    }

    private func title(_ run: Run) -> String {
        run.release?.edition?.game?.title ?? ""
    }

    private func save() {
        guard let runId = selectedRunId else { return }
        isSaving = true
        Task {
            do {
                try await model.log(runId: runId, playedOn: playedOnDate, minutes: minutes, notes: notes)
                dismiss()
            } catch {
                if !PlayJournalViewModel.cancelled(error) { self.error = error.localizedDescription }
            }
            isSaving = false
        }
    }
}

// MARK: - Duration Picker

/// Chip-based duration input with a 15 minute stepper, so no keyboard is needed
struct DurationPicker: View {
    @Binding var minutes: Int

    private let presets = [15, 30, 45, 60, 90, 120, 180]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionLabel("How long")

            HStack {
                Button {
                    minutes = max(15, minutes - 15)
                } label: {
                    Image(systemName: "minus.circle.fill")
                        .font(.title2)
                        .foregroundStyle(Theme.text2)
                        .frame(minWidth: 44, minHeight: 44)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Decrease by 15 minutes")

                Spacer()

                Text(formatPlayMinutes(minutes))
                    .font(Theme.display(34, relativeTo: .largeTitle).monospacedDigit())
                    .foregroundStyle(Theme.text)
                    .contentTransition(.numericText())
                    .cabinetAnimation(.snappy, value: minutes)

                Spacer()

                Button {
                    minutes = min(1440, minutes + 15)
                } label: {
                    Image(systemName: "plus.circle.fill")
                        .font(.title2)
                        .foregroundStyle(Theme.text2)
                        .frame(minWidth: 44, minHeight: 44)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Increase by 15 minutes")
            }
            // Collapse the -/value/+ trio into one adjustable element so
            // VoiceOver users swipe up and down to set the duration instead of
            // hunting between two separate buttons.
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("How long")
            .accessibilityValue(formatPlayMinutes(minutes))
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment: minutes = min(1440, minutes + 15)
                case .decrement: minutes = max(15, minutes - 15)
                @unknown default: break
                }
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(presets, id: \.self) { preset in
                        Button {
                            Motion.animate(.snappy) {
                                minutes = preset
                            }
                        } label: {
                            // The primary and secondary buttons at a small size, as on the web journal
                            Text(formatPlayMinutes(preset))
                                .font(.subheadline.weight(.semibold))
                                .padding(.horizontal, 14)
                                .padding(.vertical, 7)
                                .foregroundStyle(minutes == preset ? Theme.bg : Theme.text)
                                .background(minutes == preset ? Theme.text : Color.clear, in: .rect(cornerRadius: 6))
                                .overlay {
                                    if minutes != preset {
                                        RoundedRectangle(cornerRadius: 6).strokeBorder(Theme.lineStrong, lineWidth: 1)
                                    }
                                }
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(minutes == preset ? .isSelected : [])
                    }
                }
            }
        }
    }
}

// MARK: - Edit Play Session Sheet

/// Edits a session's length, day and notes. Its run stays.
struct EditPlaySessionSheet: View {
    @Environment(\.dismiss) private var dismiss
    let session: PlaySession
    let model: PlayJournalViewModel

    @State private var minutes: Int
    @State private var date: Date
    @State private var notes: String
    @State private var isSaving = false
    @State private var error: String?

    init(session: PlaySession, model: PlayJournalViewModel) {
        self.session = session
        self.model = model
        _minutes = State(initialValue: session.minutes ?? 60)
        _notes = State(initialValue: session.notes ?? "")
        // The day was saved at 00:00 UTC, so it's read back as that same day
        _date = State(initialValue: session.playedOn.flatMap { DateFormatting.releaseDay($0) } ?? Date())
    }

    var body: some View {
        let release = session.run?.release

        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    HStack(spacing: 12) {
                        GameCoverCell(coverUrl: release?.coverUrl ?? release?.edition?.game?.coverUrl, title: release?.edition?.game?.title ?? "")
                            .frame(width: 48)
                            .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(release?.edition?.game?.title ?? "")
                                .font(.headline)
                                .foregroundStyle(Theme.text)
                            if let platform = release?.platform?.name {
                                Text(platform)
                                    .font(.subheadline)
                                    .foregroundStyle(Theme.text2)
                            }
                        }
                        Spacer(minLength: 0)
                    }

                    DurationPicker(minutes: $minutes)

                    DatePicker("Played on", selection: $date, in: ...Date(), displayedComponents: .date)

                    VStack(alignment: .leading, spacing: 8) {
                        SectionLabel("Notes")
                        TextField("Notes (optional)", text: $notes, axis: .vertical)
                            .lineLimit(2...4)
                            .fieldBox()
                    }

                    Button {
                        save()
                    } label: {
                        Group {
                            if isSaving {
                                ProgressView().tint(Theme.bg)
                            } else {
                                Text("Save")
                            }
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.primary)
                    .disabled(isSaving)
                }
                .padding()
            }
            .background(Theme.bg)
            .navigationTitle("Edit session")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
            .alert("Something went wrong", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(error ?? "")
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .interactiveDismissDisabled(isSaving)
    }

    private func save() {
        isSaving = true
        Task {
            do {
                try await model.update(id: session.id, playedOn: date, minutes: minutes, notes: notes)
                dismiss()
            } catch {
                if !PlayJournalViewModel.cancelled(error) { self.error = error.localizedDescription }
            }
            isSaving = false
        }
    }
}

private extension View {
    /// A text field's box: `surface` fill, `lineStrong` border, 6pt corners
    func fieldBox() -> some View {
        padding(10)
            .background(Theme.surface, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(Theme.lineStrong, lineWidth: 1))
    }
}

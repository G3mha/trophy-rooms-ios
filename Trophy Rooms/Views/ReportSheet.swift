import SwiftUI

/// Reports a profile, product or public list: a reason, optional details, Send
struct ReportSheet: View {
    let target: ReportTarget
    let targetId: String

    @Environment(\.dismiss) private var dismiss
    @State private var draft = ReportDraft()
    @State private var sending = false
    @State private var sent = false
    @State private var error: String?

    var body: some View {
        NavigationStack {
            Group {
                if sent {
                    EmptyStateView(icon: "checkmark.circle", title: "Thanks. We’ll take a look.", actionTitle: "Done") { dismiss() }
                } else {
                    form
                }
            }
            .background(Theme.bg)
            .navigationTitle("Report")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if !sent {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel") { dismiss() }
                            .disabled(sending)
                    }
                    // Sent from the toolbar, like every other sheet's confirm button
                    ToolbarItem(placement: .confirmationAction) {
                        if sending {
                            ProgressView()
                        } else {
                            Button("Send") { Task { await send() } }
                                .disabled(draft.isTooLong)
                        }
                    }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private var form: some View {
        List {
            Group {
                Section {
                    Picker("Reason", selection: $draft.reason) {
                        ForEach(ReportReason.allCases, id: \.self) { reason in
                            Text(reason.label).tag(reason)
                        }
                    }
                    .pickerStyle(.menu)
                } header: {
                    SectionLabel("Reason")
                }

                Section {
                    TextField("Details (optional)", text: $draft.details, axis: .vertical)
                        .lineLimit(3...8)
                } header: {
                    SectionLabel("Details")
                } footer: {
                    HStack {
                        if let error {
                            Text(error).foregroundStyle(Theme.destructive)
                        }
                        Spacer()
                        Text("\(draft.trimmedDetails?.count ?? 0)/\(ReportDraft.maxDetails)")
                            .monospacedDigit()
                            .foregroundStyle(draft.isTooLong ? Theme.destructive : Theme.text3)
                    }
                }

            }
            .themedGroupedRows()
        }
        .listStyle(.insetGrouped)
        .themedGroupedList()
    }

    private func send() async {
        sending = true
        error = nil
        do {
            try await ModerationAPI.sendReport(target: target, targetId: targetId, draft: draft)
            sent = true
            Haptics.success()
        } catch {
            self.error = error.localizedDescription
        }
        sending = false
    }
}

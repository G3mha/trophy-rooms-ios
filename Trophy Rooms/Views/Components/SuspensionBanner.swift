import SwiftUI

/// Shown above every tab while the account is suspended. The person can still delete the account.
struct SuspensionBanner: View {
    let reason: String?
    let onDelete: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Your account is suspended.")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.text)
            if let reason, !reason.isEmpty {
                Text(reason)
                    .font(.footnote)
                    .foregroundStyle(Theme.text2)
            }
            Text("Contact legal@trophyrooms.app")
                .font(.footnote)
                .foregroundStyle(Theme.text2)
            Button("Delete account", action: onDelete)
                .buttonStyle(.ghost)
                .font(.footnote.weight(.semibold))
                .padding(.top, 2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal)
        .padding(.vertical, 12)
        .background(Theme.surface)
        .overlay(alignment: .bottom) { Hairline() }
        .accessibilityElement(children: .contain)
    }
}

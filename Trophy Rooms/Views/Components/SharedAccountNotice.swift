import SwiftUI

/// Tells each person once, on each device, that their account is also their Shiny Radar account;
/// the iOS side of the web's `SharedAccountBanner`
struct SharedAccountNotice: View {
    private static let privacyURL = URL(string: "https://trophyrooms.org/privacy")!

    private let onOpenAccount: () -> Void
    @AppStorage private var seen: Bool

    init(userId: String, onOpenAccount: @escaping () -> Void) {
        self.onOpenAccount = onOpenAccount
        _seen = AppStorage(wrappedValue: false, "sharedAccountNotice_\(userId)")
    }

    var body: some View {
        if !seen {
            VStack(alignment: .leading, spacing: 4) {
                Text("Trophy Rooms and Shiny Radar share one account")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.text)
                Text("Your name, picture, bio, handles and ways to sign in are the same in both, and a change in one shows in the other. A public Shiny Radar profile shows your picture and bio, never your display name.")
                    .font(.footnote)
                    .foregroundStyle(Theme.text2)
                HStack(spacing: 20) {
                    Button("Got it") { seen = true }
                    Button("Your account", action: onOpenAccount)
                    Link("Privacy policy", destination: Self.privacyURL)
                }
                .buttonStyle(.ghost)
                .padding(.top, 6)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal)
            .padding(.vertical, 12)
            .background(Theme.surface)
            .overlay(alignment: .bottom) { Hairline() }
            .accessibilityElement(children: .contain)
        }
    }
}

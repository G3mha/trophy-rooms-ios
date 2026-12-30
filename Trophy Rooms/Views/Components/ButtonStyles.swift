import SwiftUI

/// Apple's Liquid Glass buttons: `.primary` is the tinted one (`.glassProminent`), `.secondary` the
/// clear one (`.glass`). The app tint is off-white, so a tinted button draws its label in `bg`.
/// A `role: .destructive` button turns `Theme.destructive`. Put buttons that sit side by side
/// in a `GlassEffectContainer`, so their glass is rendered together.
struct CapsuleButtonStyle: PrimitiveButtonStyle {
    var prominent: Bool
    var size: ControlSize = .large
    var shape: ButtonBorderShape = .capsule
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        Group {
            if prominent {
                Button(role: configuration.role, action: configuration.trigger) {
                    configuration.label.foregroundStyle(isEnabled ? Theme.bg : Theme.text3)
                }
                .buttonStyle(.glassProminent)
            } else {
                Button(configuration)
                    .buttonStyle(.glass)
            }
        }
        .buttonBorderShape(shape)
        .controlSize(size)
        .tint(configuration.role == .destructive ? Theme.destructive : nil)
    }
}

/// The `.secondary` button, for a `Menu`. A menu drops a custom button style and draws its label as
/// plain text, so it needs Apple's `.glass` given to it directly.
struct CapsuleMenuStyle: MenuStyle {
    var size: ControlSize = .large
    var shape: ButtonBorderShape = .capsule

    func makeBody(configuration: Configuration) -> some View {
        Menu(configuration)
            .menuStyle(.button)
            .buttonStyle(.glass)
            .buttonBorderShape(shape)
            .controlSize(size)
    }
}

/// Text only
struct GhostButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(configuration.role == .destructive ? Theme.destructive : Theme.text)
            .contentShape(Rectangle())
            .opacity(isEnabled ? (configuration.isPressed ? 0.85 : 1) : 0.4)
    }
}

/// An icon alone on a small glass circle: for a button inside a row, where a capsule with a word
/// crowds the row's own text. Give the button a title and a `systemImage`; VoiceOver reads the title.
struct IconButtonStyle: PrimitiveButtonStyle {
    var prominent = false

    func makeBody(configuration: Configuration) -> some View {
        Button(role: configuration.role, action: configuration.trigger) {
            configuration.label.iconLabel()
        }
        .buttonStyle(CapsuleButtonStyle(prominent: prominent, size: .small, shape: .circle))
        // The circle is 34pt, so a tap that just misses it would open the row beside it.
        // This takes those taps out to 44pt, without moving anything.
        .padding(5)
        .contentShape(Rectangle())
        .onTapGesture(perform: configuration.trigger)
        .padding(-5)
    }
}

/// The X at the end of a row. An icon can't say what it's about to undo, so a tap opens a menu with
/// that one action by name.
struct RemoveButton: View {
    let title: String
    var role: ButtonRole? = .destructive
    let isBusy: Bool
    let action: () -> Void

    var body: some View {
        Menu {
            Button(title, systemImage: "xmark", role: role, action: action)
        } label: {
            Label(title, systemImage: "xmark").loadingLabel(isBusy).iconLabel()
        }
        .menuStyle(CapsuleMenuStyle(size: .small, shape: .circle))
    }
}

private extension View {
    /// One frame for every symbol, so the circles match whichever icon is in them
    func iconLabel() -> some View {
        labelStyle(.iconOnly)
            .font(.system(size: 13, weight: .semibold))
            .frame(width: 24, height: 24)
    }
}

extension View {
    /// For a button's label: while `isLoading`, a spinner sits over the label, which stays laid out but
    /// hidden, so the button keeps its size. A primary button's spinner takes `tint: Theme.bg`.
    func loadingLabel(_ isLoading: Bool, tint: Color? = nil) -> some View {
        opacity(isLoading ? 0 : 1)
            .overlay {
                // Small, so it sits inside the label's text height instead of crowding the capsule
                if isLoading { ProgressView().controlSize(.small).tint(tint) }
            }
    }
}

extension PrimitiveButtonStyle where Self == CapsuleButtonStyle {
    static var primary: CapsuleButtonStyle { CapsuleButtonStyle(prominent: true) }
    static var secondary: CapsuleButtonStyle { CapsuleButtonStyle(prominent: false) }
}

extension MenuStyle where Self == CapsuleMenuStyle {
    static var secondary: CapsuleMenuStyle { CapsuleMenuStyle() }
}

extension ButtonStyle where Self == GhostButtonStyle {
    static var ghost: GhostButtonStyle { GhostButtonStyle() }
}

extension PrimitiveButtonStyle where Self == IconButtonStyle {
    static var icon: IconButtonStyle { IconButtonStyle() }
}

#Preview {
    VStack(spacing: 16) {
        Button("Sign in") {}.buttonStyle(.primary)
        Button("Try again") {}.buttonStyle(.secondary)
        Menu("Pick a run") {}.menuStyle(.secondary)
        Button("Cancel") {}.buttonStyle(.ghost)
        Button("Edit", systemImage: "pencil") {}.buttonStyle(.icon)
        RemoveButton(title: "Disconnect Google", isBusy: false) {}
        Button("Delete 3", role: .destructive) {}.buttonStyle(.primary)
        Button("Disabled") {}.buttonStyle(.primary).disabled(true)
    }
    .padding()
    .background(Theme.bg)
}

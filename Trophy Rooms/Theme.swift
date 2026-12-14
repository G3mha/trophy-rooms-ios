import SwiftUI

/// "Let the art do it": the website's tokens, one to one
/// (see docs/superpowers/specs/2026-12-11-ios-redesign-design.md).
/// Near-black, hairlines instead of boxes, and the trophy tiers as the only accents.
enum Theme {
    // MARK: - Surfaces and lines

    static let bg = Color(red: 0x0b / 255, green: 0x0b / 255, blue: 0x0c / 255)       // #0b0b0c
    static let surface = Color(red: 0x12 / 255, green: 0x12 / 255, blue: 0x14 / 255)  // #121214
    static let line = Color.white.opacity(0.08)
    static let lineStrong = Color.white.opacity(0.14)

    // MARK: - Text

    static let text = Color(red: 0xed / 255, green: 0xeb / 255, blue: 0xe7 / 255)     // #edebe7
    static let text2 = Color(red: 0xa1 / 255, green: 0x9f / 255, blue: 0x9a / 255)    // #a19f9a
    static let text3 = Color(red: 0x85 / 255, green: 0x83 / 255, blue: 0x80 / 255)    // #858380

    // MARK: - Tiers (the only accents) and errors

    static let bronze = Color(red: 0xc0 / 255, green: 0x85 / 255, blue: 0x52 / 255)   // #c08552
    static let silver = Color(red: 0xa9 / 255, green: 0xad / 255, blue: 0xb3 / 255)   // #a9adb3
    static let gold = Color(red: 0xd9 / 255, green: 0xb2 / 255, blue: 0x5f / 255)     // #d9b25f
    static let platinum = Color(red: 0xc6 / 255, green: 0xdc / 255, blue: 0xea / 255) // #c6dcea
    static let destructive = Color(red: 0xe5 / 255, green: 0x53 / 255, blue: 0x4b / 255) // #e5534b

    // MARK: - Display type

    /// Archivo at width 125, weight 560: a static cut of Google's variable font
    static let displayFontName = "ArchivoExpandedDisplay"

    /// Titles, section headings and big numbers. Scales with Dynamic Type.
    static func display(_ size: CGFloat, relativeTo style: Font.TextStyle = .body) -> Font {
        .custom(displayFontName, size: size, relativeTo: style)
    }

    /// For UIKit appearance proxies (nav bar titles)
    static func displayUIFont(_ size: CGFloat) -> UIFont {
        UIFont(name: displayFontName, size: size) ?? .systemFont(ofSize: size, weight: .semibold)
    }
}

/// The 1pt divider between sections and rows
struct Hairline: View {
    var body: some View {
        Rectangle()
            .fill(Theme.line)
            .frame(height: 1)
            .frame(maxWidth: .infinity)
            .accessibilityHidden(true)
    }
}

/// The small uppercase label that heads its block, such as a section header
/// in a grouped form or list
struct SectionLabel: View {
    let text: String

    init(_ text: String) {
        self.text = text
    }

    var body: some View {
        Text(text)
            .font(.caption.weight(.semibold))
            .textCase(.uppercase)
            .tracking(1.2)
            .foregroundStyle(Theme.text3)
    }
}

/// A block's label with a control on the same row, such as the trophies' Show all
struct SectionLabelRow<Accessory: View>: View {
    let text: String
    @ViewBuilder let accessory: Accessory

    init(_ text: String, @ViewBuilder accessory: () -> Accessory) {
        self.text = text
        self.accessory = accessory()
    }

    var body: some View {
        HStack(spacing: 8) {
            SectionLabel(text)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 0)
            accessory
        }
    }
}

extension View {
    /// A grouped Form or List on `Theme.bg` instead of the system background
    func themedGroupedList() -> some View {
        scrollContentBackground(.hidden)
            .background(Theme.bg)
    }

    /// Rows of a grouped Form or List: `surface` fill, `line` separators.
    /// Apply it to a Group around the sections, inside the List.
    func themedGroupedRows() -> some View {
        listRowBackground(Theme.surface)
            .listRowSeparatorTint(Theme.line)
    }
}

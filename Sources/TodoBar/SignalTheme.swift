import SwiftUI

enum SignalTheme {
    static let background = Color(red: 0.024, green: 0.024, blue: 0.032)
    static let foreground = Color(red: 0.933, green: 0.933, blue: 0.945)
    static let dim = Color(red: 0.635, green: 0.635, blue: 0.675)
    static let faint = Color(red: 0.396, green: 0.396, blue: 0.435)
    static let line = Color.white.opacity(0.10)

    static let accent = Color(red: 0.784, green: 1.0, blue: 0.235) // #C8FF3C
    static let warm = Color(red: 1.0, green: 0.847, blue: 0.302) // #FFD84D
    static let danger = Color(red: 1.0, green: 0.44, blue: 0.36)

    static let mono = Font.system(size: 9, weight: .medium, design: .monospaced)
    static let monoSmall = Font.system(size: 8, weight: .medium, design: .monospaced)
    static let monoLarge = Font.system(size: 10, weight: .medium, design: .monospaced)
    static let body = Font.system(size: 13)
    static let callout = Font.system(size: 12)
    static let caption = Font.system(size: 10.5)
}

struct SignalButtonStyle: ButtonStyle {
    var primary = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 11.5, weight: .medium))
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .foregroundStyle(primary ? SignalTheme.background : SignalTheme.foreground)
            .background(primary ? SignalTheme.accent : Color.clear)
            .overlay(
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .stroke(primary ? Color.clear : SignalTheme.line, lineWidth: 1)
            )
            .opacity(configuration.isPressed ? 0.72 : 1)
    }
}

struct SignalIconButton: View {
    let systemName: String
    let help: String
    var shortcut: KeyEquivalent?
    let action: () -> Void

    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 13))
                .foregroundStyle(hovering ? SignalTheme.foreground : SignalTheme.faint)
                .frame(width: 24, height: 22)
                .background(
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .fill(hovering ? Color.white.opacity(0.05) : Color.clear)
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .help(help)
        .accessibilityLabel(help)
        .modifier(SignalShortcut(shortcut: shortcut))
    }
}

struct SignalShortcut: ViewModifier {
    let shortcut: KeyEquivalent?

    func body(content: Content) -> some View {
        if let shortcut {
            content.keyboardShortcut(shortcut, modifiers: .command)
        } else {
            content
        }
    }
}

struct SignalSettingsButton: View {
    let title: String
    var accent = false
    var danger = false
    let action: () -> Void

    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Text(title.uppercased(with: Locale.current))
                .font(SignalTheme.mono)
                .tracking(1.0)
                .foregroundStyle(textColor)
                .padding(.horizontal, 9)
                .padding(.vertical, 6)
                .background(
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .fill(hovering ? Color.white.opacity(0.06) : Color.clear)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .stroke(strokeColor, lineWidth: 1)
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .accessibilityLabel(title)
    }

    private var textColor: Color {
        if danger { return SignalTheme.danger }
        return accent ? SignalTheme.accent : SignalTheme.dim
    }

    private var strokeColor: Color {
        if danger { return SignalTheme.danger.opacity(0.4) }
        return accent ? SignalTheme.accent.opacity(0.35) : SignalTheme.line
    }
}

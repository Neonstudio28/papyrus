import SwiftUI
import AppKit

// MARK: - Colors

extension Color {
    init(hex: String) {
        var cleaned = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        if cleaned.hasPrefix("#") { cleaned.removeFirst() }
        var value: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&value)
        let red: Double
        let green: Double
        let blue: Double
        let alpha: Double
        switch cleaned.count {
        case 8:
            red = Double((value >> 24) & 0xFF) / 255
            green = Double((value >> 16) & 0xFF) / 255
            blue = Double((value >> 8) & 0xFF) / 255
            alpha = Double(value & 0xFF) / 255
        case 6:
            red = Double((value >> 16) & 0xFF) / 255
            green = Double((value >> 8) & 0xFF) / 255
            blue = Double(value & 0xFF) / 255
            alpha = 1
        default:
            red = 1; green = 1; blue = 1; alpha = 1
        }
        self.init(.sRGB, red: red, green: green, blue: blue, opacity: alpha)
    }
}

extension NSColor {
    convenience init(hex: String) {
        var cleaned = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        if cleaned.hasPrefix("#") { cleaned.removeFirst() }
        var value: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&value)
        self.init(
            srgbRed: CGFloat((value >> 16) & 0xFF) / 255,
            green: CGFloat((value >> 8) & 0xFF) / 255,
            blue: CGFloat(value & 0xFF) / 255,
            alpha: 1
        )
    }
}

enum Theme {
    // MARK: Appearance

    /// Every colour resolves against the window's own appearance, so switching
    /// between the graphite and paper themes repaints the app in place.
    static func adaptive(_ light: NSColor, _ dark: NSColor) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light
        })
    }

    static func adaptive(light: String, dark: String) -> Color {
        adaptive(NSColor(hex: light), NSColor(hex: dark))
    }

    /// Type and hairlines: white at `alpha` on graphite, black at the same
    /// weight on paper. One number keeps both themes equally legible.
    static func ink(_ alpha: Double) -> Color {
        adaptive(
            NSColor(srgbRed: 0.05, green: 0.05, blue: 0.06, alpha: alpha),
            NSColor(srgbRed: 1, green: 1, blue: 1, alpha: alpha)
        )
    }

    /// Scrims and shadows. A white page needs roughly half the weight of a
    /// black one before the same overlay starts to read as grime.
    static func shade(_ alpha: Double) -> Color {
        adaptive(
            NSColor.black.withAlphaComponent(alpha * 0.45),
            NSColor.black.withAlphaComponent(alpha)
        )
    }

    // Window chrome. Three quiet, closely related neutrals keep the columns
    // legible without turning the app into a stack of floating cards.
    static let base = adaptive(light: "F3F1EC", dark: "0A0A0C")
    static let sidebar = adaptive(light: "EDEAE4", dark: "0F0F11")
    static let list = adaptive(light: "F9F8F5", dark: "121214")
    static let reader = adaptive(light: "FFFFFF", dark: "171719")
    static let card = adaptive(light: "FFFFFF", dark: "1B1B1E")

    // One warm accent, with a few desaturated companions for account dots.
    // The light theme deepens them so labels and icons keep their contrast.
    static let warm = adaptive(light: "8F5514", dark: "D9A066")
    static let warmFill = adaptive(light: "E2AC72", dark: "D9A066")
    static let onAccent = adaptive(light: "2A1B08", dark: "17120C")
    static let cool = adaptive(light: "3F617C", dark: "8AA6BD")
    static let violet = adaptive(light: "6A5C82", dark: "A99BC1")
    static let mint = adaptive(light: "2F6B54", dark: "83B39D")
    static let danger = adaptive(light: "A63D33", dark: "D98C82")

    static let text = ink(0.92)
    static let secondary = ink(0.60)
    static let tertiary = ink(0.42)
    static let hairline = ink(0.085)
    static let fill = ink(0.05)
    static let selected = ink(0.07)
    static let hover = ink(0.04)

    static let accent = LinearGradient(
        colors: [warm, warm.opacity(0.72)],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    static let accentHorizontal = LinearGradient(
        colors: [warm, warm.opacity(0.78)],
        startPoint: .leading,
        endPoint: .trailing
    )

    static let accentVertical = LinearGradient(
        colors: [warm, warm.opacity(0.72)],
        startPoint: .top,
        endPoint: .bottom
    )

    /// Tabular digits without the typewriter look of a monospaced face.
    static func mono(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight).monospacedDigit()
    }

    static func ui(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight)
    }
}

// MARK: - Surfaces

struct GlassSurface: ViewModifier {
    var radius: CGFloat = 12
    var tint: Color? = nil

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        content
            .background(.ultraThinMaterial, in: shape)
            .background(shape.fill((tint ?? Theme.card).opacity(0.42)))
            .overlay(shape.strokeBorder(Theme.hairline, lineWidth: 1))
    }
}

/// A quiet card used for onboarding and transient content. The main columns
/// are deliberately flat; only secondary content gets a raised surface.
struct PanelSurface: View {
    var radius: CGFloat = 12
    var darkness: Double = 0.36

    @EnvironmentObject private var preferences: Preferences

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        let strength = min(max(preferences.glassIntensity, 0), 1)

        ZStack {
            shape.fill(.ultraThinMaterial)
            shape.fill(Theme.card.opacity(0.55 + 0.18 * (1 - strength)))
            shape.fill(
                LinearGradient(
                    colors: [Theme.ink(0.03), Color.clear],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
        }
        .overlay(shape.strokeBorder(Theme.hairline, lineWidth: 1))
        .clipShape(shape)
        .shadow(color: Theme.shade(0.18), radius: 14, x: 0, y: 8)
    }
}

/// The rail behind the sidebar. Kept flat so account rows read like a native
/// source list rather than content sitting on a light table.
struct RailSurface: View {
    @EnvironmentObject private var preferences: Preferences

    var body: some View {
        ZStack {
            if preferences.sidebarTranslucent {
                Rectangle().fill(.ultraThinMaterial)
                Rectangle().fill(Theme.sidebar.opacity(0.62))
            } else {
                Rectangle().fill(Theme.sidebar)
            }
            LinearGradient(
                colors: [Theme.ink(0.02), Color.clear],
                startPoint: .top,
                endPoint: .bottom
            )
        }
    }
}

/// The Papurus mark: the hand-drawn sun from Resources/brand, shipped as a
/// template image so it tints with whatever colour the surrounding UI uses.
struct BrandMark: View {
    var size: CGFloat = 18
    var color: Color = .white

    var body: some View {
        Group {
            if let url = Bundle.main.url(forResource: "BrandLogo", withExtension: "png"),
               let image = NSImage(contentsOf: url) {
                Image(nsImage: image)
                    .renderingMode(.template)
                    .resizable()
                    .interpolation(.high)
                    .scaledToFit()
            } else {
                LucideIcon(name: "scroll-text", size: size, color: color)
            }
        }
        .foregroundStyle(color)
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

extension View {
    func glassSurface(radius: CGFloat = 12, tint: Color? = nil) -> some View {
        modifier(GlassSurface(radius: radius, tint: tint))
    }

    func hairlineOverlay(radius: CGFloat = 12) -> some View {
        overlay(
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .strokeBorder(Theme.hairline, lineWidth: 1)
        )
    }
}

// MARK: - Small components

/// Section and metadata labels. Deliberately sentence case and proportional;
/// the old tracked all-caps treatment read more like a dashboard than mail.
struct MonoLabel: View {
    var text: String
    var size: CGFloat = 10.5
    var color: Color = Theme.tertiary

    var body: some View {
        Text(text)
            .font(Theme.ui(size, .semibold))
            .tracking(0.15)
            .foregroundStyle(color)
    }
}

struct AccountAvatar: View {
    var initials: String
    var color: Color
    var size: CGFloat = 22

    var body: some View {
        let shape = Circle()
        ZStack {
            shape.fill(color.opacity(0.16))
            Text(initials)
                .font(Theme.ui(size * 0.38, .semibold))
                .foregroundStyle(color)
        }
        .frame(width: size, height: size)
        .overlay(shape.strokeBorder(color.opacity(0.28), lineWidth: 0.8))
    }
}

struct HoverBackground: ViewModifier {
    var radius: CGFloat = 8
    var intensity: Double = 0.05

    @State private var hovering = false

    func body(content: Content) -> some View {
        content
            .background(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .fill(Theme.ink(hovering ? intensity : 0))
            )
            .onHover { hovering = $0 }
    }
}

struct IconGlassButton: View {
    var symbol: String
    var help: String
    var action: () -> Void

    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            LucideIcon(name: symbol, size: 13, color: hovering ? Theme.text : Theme.secondary)
                .frame(width: 28, height: 28)
                .background(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(Theme.ink(hovering ? 0.08 : 0))
                )
                .contentShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .animation(.easeOut(duration: 0.12), value: hovering)
        .help(help)
    }
}

struct CapsuleAction: View {
    var title: String
    var symbol: String
    var isActive: Bool = false
    var action: () -> Void

    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                LucideIcon(
                    name: symbol,
                    size: 11.5,
                    color: isActive ? Theme.warm : (hovering ? Theme.text : Theme.secondary)
                )
                Text(title)
                    .font(Theme.ui(12, .medium))
            }
            .foregroundStyle(isActive ? Theme.warm : (hovering ? Theme.text : Theme.secondary))
            .padding(.horizontal, 11)
            .frame(height: 28)
            .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(isActive ? Theme.warm.opacity(0.12) : Theme.ink(hovering ? 0.08 : 0.05))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .strokeBorder(isActive ? Theme.warm.opacity(0.28) : Theme.hairline, lineWidth: 0.8)
            )
            .contentShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .animation(.easeOut(duration: 0.12), value: hovering)
    }
}

// MARK: - Date labels

enum TimeLabel {
    static func compact(_ date: Date) -> String {
        let now = Date()
        let interval = now.timeIntervalSince(date)
        if interval < 60 { return "Now" }
        if interval < 3600 { return "\(Int(interval / 60))m" }
        if Calendar.current.isDateInToday(date) {
            return date.formatted(.dateTime.hour().minute())
        }
        if Calendar.current.isDateInYesterday(date) { return "Yesterday" }
        if interval < 6 * 86_400 { return date.formatted(.dateTime.weekday(.abbreviated)) }
        if Calendar.current.component(.year, from: date) == Calendar.current.component(.year, from: now) {
            return date.formatted(.dateTime.month(.abbreviated).day())
        }
        return date.formatted(.dateTime.year().month(.abbreviated))
    }

    static func long(_ date: Date) -> String {
        date.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day().hour().minute())
    }
}

// MARK: - Type

enum Fonts {
    /// The interface uses the system face throughout. Custom display type in
    /// list rows and controls was the main source of the "template" feel.
    static func funnel(_ size: CGFloat, weight: CGFloat = 500) -> Font {
        .system(size: size, weight: swiftWeight(weight))
    }

    /// New York through SwiftUI's serif design, reserved for the reading pane
    /// and the welcome screen.
    static func redaction(_ size: CGFloat) -> Font {
        .system(size: size, weight: .semibold, design: .serif)
    }

    private static func swiftWeight(_ weight: CGFloat) -> Font.Weight {
        switch weight {
        case ..<450: return .regular
        case ..<550: return .medium
        case ..<650: return .semibold
        default: return .bold
        }
    }
}

enum FontLoader {
    static func register() {
        let directory = Bundle.main.resourceURL?.appendingPathComponent("fonts")
            ?? Bundle.main.bundleURL.appendingPathComponent("Contents/Resources/fonts")
        guard let files = try? FileManager.default.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: nil
        ) else { return }
        for file in files where ["ttf", "otf"].contains(file.pathExtension.lowercased()) {
            CTFontManagerRegisterFontsForURL(file as CFURL, .process, nil)
        }
    }
}

// MARK: - Buttons

struct PrimaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Theme.ui(12.5, .semibold))
            .foregroundStyle(Theme.onAccent)
            .padding(.horizontal, 15)
            .frame(height: 30)
            .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(Theme.warmFill.opacity(configuration.isPressed ? 0.78 : 1))
            )
            .contentShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
    }
}

struct SecondaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Theme.ui(12.5, .medium))
            .foregroundStyle(Theme.text)
            .padding(.horizontal, 13)
            .frame(height: 30)
            .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(Theme.ink(configuration.isPressed ? 0.11 : 0.07))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .strokeBorder(Theme.hairline, lineWidth: 0.8)
            )
            .contentShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
    }
}

// MARK: - Settings chrome

/// A restrained graphite window surface. The old blue radial glow competed
/// with the content; this keeps the chrome in the background.
struct SettingsSurface: View {
    var body: some View {
        ZStack {
            Rectangle().fill(.ultraThinMaterial)
            LinearGradient(
                colors: [Theme.sidebar, Theme.base],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            RadialGradient(
                colors: [Theme.warm.opacity(0.035), .clear],
                center: .topTrailing,
                startRadius: 10,
                endRadius: 480
            )
        }
    }
}

struct SettingsCard: ViewModifier {
    var radius: CGFloat = 10

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        content
            .background(shape.fill(Theme.ink(0.035)))
            .overlay(shape.strokeBorder(Theme.hairline, lineWidth: 1))
            .clipShape(shape)
    }
}

extension View {
    func settingsCard(radius: CGFloat = 10) -> some View {
        modifier(SettingsCard(radius: radius))
    }
}

struct ChoiceChip: View {
    var title: String
    var symbol: String? = nil
    var isSelected: Bool
    var action: () -> Void

    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                if let symbol {
                    LucideIcon(
                        name: symbol,
                        size: 11,
                        color: isSelected ? Theme.warm : Theme.ink(hovering ? 0.78 : 0.58)
                    )
                }
                Text(title)
                    .font(Theme.ui(11.5, isSelected ? .semibold : .medium))
                    .foregroundStyle(
                        isSelected
                            ? Theme.warm
                            : Theme.ink(hovering ? 0.78 : 0.58)
                    )
                    .lineLimit(1)
            }
                .padding(.horizontal, 11)
                .frame(height: 26)
                .background(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(isSelected ? Theme.warm.opacity(0.13) : Theme.ink(hovering ? 0.07 : 0.04))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .strokeBorder(
                            isSelected ? Theme.warm.opacity(0.32) : Theme.hairline,
                            lineWidth: 0.8
                        )
                )
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .animation(.easeOut(duration: 0.12), value: hovering)
    }
}

/// Makes the Settings window opaque-dark and hides its title text so the
/// custom chrome runs edge to edge.
struct SettingsWindowStyler: NSViewRepresentable {
    /// Pure window-chrome helper: it must never take part in hit testing,
    /// otherwise it swallows every mouse click in the Settings window.
    private final class PassThroughView: NSView {
        override func hitTest(_ point: NSPoint) -> NSView? { nil }
    }

    func makeNSView(context: Context) -> NSView {
        let view = PassThroughView(frame: .zero)
        DispatchQueue.main.async {
            guard let window = view.window else { return }
            window.isOpaque = true
            window.backgroundColor = .windowBackgroundColor
            window.titleVisibility = .hidden
            window.titlebarAppearsTransparent = true
            window.styleMask.insert(.fullSizeContentView)
            window.minSize = NSSize(width: 720, height: 560)
        }
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {}
}

// MARK: - Window

struct WindowConfigurator: NSViewRepresentable {
    /// Window-chrome helper only; never intercept clicks meant for the UI.
    private final class PassThroughView: NSView {
        override func hitTest(_ point: NSPoint) -> NSView? { nil }
    }

    func makeNSView(context: Context) -> NSView {
        let view = PassThroughView(frame: .zero)
        DispatchQueue.main.async {
            guard let window = view.window else { return }
            window.isOpaque = true
            window.backgroundColor = .windowBackgroundColor
            window.titleVisibility = .hidden
            window.titlebarAppearsTransparent = true
            window.styleMask.insert(.fullSizeContentView)
            window.isMovableByWindowBackground = false
            window.minSize = NSSize(width: 1080, height: 680)
        }
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {}
}

struct WindowDragArea: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView {
        DragView()
    }

    func updateNSView(_ nsView: NSView, context: Context) {}

    private final class DragView: NSView {
        override var mouseDownCanMoveWindow: Bool { true }

        override func mouseDown(with event: NSEvent) {
            window?.performDrag(with: event)
        }
    }
}

// MARK: - Notifications

extension Notification.Name {
    static let focusSearch = Notification.Name("app.corvid.focusSearch")
}

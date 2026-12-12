// Emerald & Gold design tokens (light / dark, following the system appearance), type scale, and the
// card, chip and button styles shared by the wide (Mac, iPad) and compact (iPhone) layouts.
// Tokens are named as in the UI/UX specification; colours are defined here, not in an asset catalog.
import SwiftUI
#if canImport(AppKit)
import AppKit
#elseif canImport(UIKit)
import UIKit
#endif

enum Theme {
    // MARK: colour tokens (light / dark)
    static let background = Color(light: 0xF4F8F6, dark: 0x0B1712)
    static let surface = Color(light: 0xFFFFFF, dark: 0x12241C)
    static let label = Color(light: 0x10241B, dark: 0xE3F1EA)
    static let secondaryLabel = Color(light: 0x56685F, dark: 0x93ABA0)
    static let line = Color(light: 0xCFE0D7, dark: 0x244236)
    static let primary = Color(light: 0x0F5132, dark: 0x6FD3A6)
    static let accent = Color(light: 0x047857, dark: 0x34C38F)
    static let accentSoft = Color(light: 0xE3F4EC, dark: 0x163327)
    static let buttonGold = Color(light: 0xB8892D, dark: 0xE3B95A)
    static let buttonGoldText = Color(light: 0x10241B, dark: 0x0B1712)
    static let flag = Color(light: 0x8A5306, dark: 0xF2C66B)
    static let flagBackground = Color(light: 0xFDF3D7, dark: 0x3A2E0F)
    static let edited = Color(light: 0xE6E1FB, dark: 0x2A2550)
    static let editedBorder = Color(light: 0x8B7CF0, dark: 0x8B7CF0)
    static let error = Color(light: 0xB42318, dark: 0xFF8A80)
    static let errorBackground = Color(light: 0xFEE4E2, dark: 0x3D1C19)
    /// Brand panel gradient (top-leading to bottom-trailing).
    static let brandGradient = LinearGradient(
        stops: [.init(color: Color(light: 0x0E9F6E, dark: 0x0F6B4A), location: 0),
                .init(color: Color(light: 0x0F5132, dark: 0x0C3B27), location: 0.55),
                .init(color: Color(light: 0x0A3A24, dark: 0x071F15), location: 1)],
        startPoint: .topLeading, endPoint: .bottomTrailing)
    /// Text on the brand panel.
    static let onBrand = Color.white
    static let onBrandSecondary = Color.white.opacity(0.78)
    static let onBrandGold = Color(light: 0xF2CF7A, dark: 0xF2CF7A)

    // MARK: type scale (system font, SF Pro)
    static let heroTitle = Font.system(size: 40, weight: .bold)
    static let screenTitle = Font.title2.weight(.bold)
    static let sectionLabel = Font.caption.weight(.bold)
    static let body = Font.body
    static let caption = Font.caption
    static let tileValue = Font.title3.weight(.bold)
    /// Amounts: monospaced digits, right-aligned by the caller.
    static let amount = Font.body.monospacedDigit()
    static let amountSmall = Font.callout.monospacedDigit()

    // MARK: metrics
    static let cornerRadius: CGFloat = 12
    static let smallRadius: CGFloat = 8
    static let padding: CGFloat = 16
}

extension Color {
    /// Dynamic colour from two hex values (follows the system appearance).
    init(light: UInt32, dark: UInt32) {
        #if canImport(AppKit)
        self.init(nsColor: NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.darkAqua, .vibrantDark, .accessibilityHighContrastDarkAqua]) != nil
                ? NSColor(hex: dark) : NSColor(hex: light)
        })
        #elseif canImport(UIKit)
        self.init(uiColor: UIColor { $0.userInterfaceStyle == .dark ? UIColor(hex: dark) : UIColor(hex: light) })
        #endif
    }
}

#if canImport(AppKit)
extension NSColor {
    convenience init(hex: UInt32) {
        self.init(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    }
}
#elseif canImport(UIKit)
extension UIColor {
    convenience init(hex: UInt32) {
        self.init(red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    }
}
#endif

// MARK: - Styles

/// The one gold main button of a screen.
struct GoldButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.body.weight(.semibold))
            .foregroundStyle(Theme.buttonGoldText)
            .padding(.horizontal, 18).padding(.vertical, 9)
            .background(RoundedRectangle(cornerRadius: Theme.smallRadius).fill(Theme.buttonGold))
            .opacity(enabled ? (configuration.isPressed ? 0.85 : 1) : 0.45)
            .contentShape(Rectangle())
    }
}

/// Outlined secondary button.
struct SecondaryButtonStyle: ButtonStyle {
    var tint: Color = Theme.label
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.body.weight(.semibold))
            .foregroundStyle(tint)
            .padding(.horizontal, 16).padding(.vertical, 8)
            .frame(maxWidth: .infinity)
            .background(RoundedRectangle(cornerRadius: Theme.smallRadius).fill(Theme.surface))
            .overlay(RoundedRectangle(cornerRadius: Theme.smallRadius).stroke(Theme.line))
            .opacity(configuration.isPressed ? 0.8 : 1)
            .contentShape(Rectangle())
    }
}

/// Small pill button (merge, mark as checked).
struct ChipButtonStyle: ButtonStyle {
    var tint: Color = Theme.accent
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.callout.weight(.semibold))
            .foregroundStyle(tint)
            .padding(.horizontal, 10).padding(.vertical, 5)
            .overlay(RoundedRectangle(cornerRadius: 7).stroke(tint.opacity(0.8)))
            .opacity(configuration.isPressed ? 0.7 : 1)
            .contentShape(Rectangle())
    }
}

/// Plain text link in the accent colour.
struct LinkButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.callout.weight(.semibold)).foregroundStyle(Theme.accent)
            .opacity(configuration.isPressed ? 0.6 : 1).contentShape(Rectangle())
    }
}

extension View {
    /// Surface card with a hairline border.
    func card(padding: CGFloat = Theme.padding, fill: Color = Theme.surface, stroke: Color = Theme.line) -> some View {
        self.padding(padding)
            .background(RoundedRectangle(cornerRadius: Theme.cornerRadius).fill(fill))
            .overlay(RoundedRectangle(cornerRadius: Theme.cornerRadius).stroke(stroke))
    }

    /// Upper-case section label ("PILIH JENIS DEBITUR").
    func sectionLabelStyle() -> some View {
        self.font(Theme.sectionLabel).foregroundStyle(Theme.accent).textCase(.uppercase).kerning(0.6)
    }
}

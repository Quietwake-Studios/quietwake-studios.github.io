#if canImport(UIKit)
import QuietCore
import SwiftUI
import UIKit

/// Colors for a palette, by role, in light and dark. The app follows the system unless the
/// player pins light or dark in Settings › Appearance.
public struct Theme: Sendable {
    public let palette: Palette
    /// Screen background.
    public let background: Color
    /// Cards, list rows, round buttons.
    public let surface: Color
    /// Secondary buttons, segment tracks, switches when off.
    public let surface2: Color
    /// Text.
    public let ink: Color
    /// Secondary text.
    public let muted: Color
    /// Text, icons, rings and tints in the main color (bar icons, selection outlines, links).
    public let primary: Color
    /// Solid fills in the main color with `onPrimary` on top: the daily card, prominent
    /// buttons, icon tiles, selected chips. Equal to `primary` except in Slate & rose.
    public let primaryFill: Color
    /// Text on `primaryFill`.
    public let onPrimary: Color
    /// Streaks, praise, destructive rows.
    public let accent: Color
    /// Disabled and empty things, still faintly visible.
    public let ghost: Color
    public let separator: Color
    /// Red suits on card faces.
    public let suitRed: Color
    /// Forced on the app (`preferredColorScheme`): the mode the player pinned. `nil` follows
    /// the system.
    public let colorScheme: ColorScheme?

    /// Every palette has light and dark (2026-11-08). `colorScheme` pins one (Settings ›
    /// Appearance); `nil` follows the system.
    public init(_ palette: Palette, colorScheme pinned: ColorScheme? = nil) {
        self.palette = palette
        colorScheme = pinned
        func color(_ role: Palette.Role) -> Color {
            let hex = palette.hex(role)
            let light = UIColor(hex: hex.light), dark = UIColor(hex: hex.dark)
            return Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? dark : light })
        }
        background = color(.background)
        surface = color(.surface)
        surface2 = color(.surface2)
        ink = color(.ink)
        muted = color(.muted)
        primary = color(.primary)
        primaryFill = color(.primaryFill)
        onPrimary = color(.onPrimary)
        accent = color(.accent)
        ghost = color(.ghost)
        separator = color(.separator)
        suitRed = color(.suitRed)
    }

    public var isHighContrast: Bool { palette.isHighContrast }

    /// Text on `accent` (the background reads well on every palette's accent).
    public var onAccent: Color { background }
}

extension UIColor {
    convenience init(hex: String) {
        let (r, g, b) = Contrast.components(hex)
        self.init(red: r, green: g, blue: b, alpha: 1)
    }
}

extension EnvironmentValues {
    /// The player's palette, read by every component.
    @Entry public var quietTheme = Theme(.tealCoral)
}
#endif

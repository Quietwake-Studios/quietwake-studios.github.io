/// The family's color themes, by role, as hex values (from the "Quiet Numbers · Diseño"
/// canvas, page 6). `QuietUI` turns them into colors; `PaletteTests` checks text contrast.
public enum Palette: String, CaseIterable, Codable, Sendable {
    /// `sageCoral` is the slot of Slate & rose since 2026-12-04 (it replaced Sage & coral,
    /// which looked too much like Sage & sand). The id stays, so a saved choice carries over.
    case tealCoral, sageSand, indigoPeach, sageCoral, highContrast

    public enum Role: String, CaseIterable, Sendable {
        case background, surface, surface2, ink, muted, primary, onPrimary, accent, ghost, separator
        /// Solid fills under `onPrimary` (daily card, prominent buttons, icon tiles, selected
        /// chips). The same as `primary` except in Slate & rose, whose deep slate fill is too
        /// dark to be text on its dark background (2026-12-04).
        case primaryFill
        /// Red suits on cards (Quiet Solitaire). The accent, except where it doesn't read as red.
        case suitRed
    }

    /// Surfaces get a border, so nothing depends on color alone.
    public var isHighContrast: Bool { self == .highContrast }

    /// (light, dark) hex. Every palette has both modes (2026-11-08): the player picks the theme,
    /// and light or dark follows the system unless pinned in Settings › Appearance.
    public func hex(_ role: Role) -> (light: String, dark: String) {
        let values = Self.values[self]!
        if role == .primaryFill, values[role] == nil { return values[.primary]! }
        return values[role]!
    }

    private static let values: [Palette: [Role: (String, String)]] = [
        .tealCoral: [
            .background: ("#F3F7F8", "#0F1A1D"), .surface: ("#FFFFFF", "#172629"), .surface2: ("#E3EEF0", "#1F3236"),
            .ink: ("#16201F", "#E8F1F2"), .muted: ("#5E6F72", "#8A9DA0"), .primary: ("#0E6B78", "#5BC2CF"),
            .onPrimary: ("#FFFFFF", "#062327"), .accent: ("#B9472F", "#FF9A85"), .ghost: ("#CFD8DA", "#2C3A3D"),
            .separator: ("#E3EAEC", "#263A3E"), .suitRed: ("#B9472F", "#FF9A85"),
        ],
        .sageSand: [
            .background: ("#F6F4EE", "#161A17"), .surface: ("#FFFFFF", "#1F2420"), .surface2: ("#ECE9E0", "#2A302B"),
            .ink: ("#1F2622", "#ECEFE8"), .muted: ("#5F665F", "#9AA39A"), .primary: ("#387454", "#7FC79E"),
            .onPrimary: ("#FFFFFF", "#0F2418"), .accent: ("#9A5B16", "#E0A45C"), .ghost: ("#D5D3CB", "#343A35"),
            .separator: ("#E6E2D8", "#2C322D"),
            // The amber accent doesn't read as a red suit.
            .suitRed: ("#B4503A", "#F08C74"),
        ],
        .indigoPeach: [
            .background: ("#F5F4FB", "#13121F"), .surface: ("#FFFFFF", "#1C1B2C"), .surface2: ("#E9E7F5", "#27253A"),
            .ink: ("#1A1930", "#ECEBF7"), .muted: ("#5E5C78", "#9593AE"), .primary: ("#4B48C4", "#9A98FF"),
            .onPrimary: ("#FFFFFF", "#15133A"), .accent: ("#B4521F", "#FFAE82"), .ghost: ("#D3D1E4", "#302E44"),
            .separator: ("#E4E2F0", "#2A2840"), .suitRed: ("#B4452A", "#FFAE82"),
        ],
        // Slate & rose (2026-12-04, chosen by the user): fills in deep slate #1C5466 in both
        // modes (#2F4A53 with +30 saturation); charcoal #25282C is the dark background and the
        // light ink. As text, icons and rings on dark the slate is too dark (1.8:1), so `primary`
        // there is a tint of the same hue, #73C3DB. Rose accent.
        .sageCoral: [
            .background: ("#F1F4F5", "#25282C"), .surface: ("#FFFFFF", "#2D3136"), .surface2: ("#E1E8EB", "#353B40"),
            .ink: ("#25282C", "#E8EDEF"), .muted: ("#5A646A", "#A3ADB2"), .primary: ("#1C5466", "#73C3DB"),
            .primaryFill: ("#1C5466", "#1C5466"), .onPrimary: ("#FFFFFF", "#EAF2F4"), .accent: ("#A0455C", "#EBA3B5"),
            .ghost: ("#C9D2D6", "#3C4247"), .separator: ("#DEE5E8", "#34393E"), .suitRed: ("#B3263E", "#F48C9E"),
        ],
        .highContrast: [
            .background: ("#FFFFFF", "#000000"), .surface: ("#FFFFFF", "#000000"), .surface2: ("#E6EEF9", "#14233A"),
            .ink: ("#000000", "#FFFFFF"), .muted: ("#3A3A3C", "#D1D1D6"), .primary: ("#003F91", "#6FB1FF"),
            .onPrimary: ("#FFFFFF", "#000000"), .accent: ("#B85500", "#FF9F45"), .ghost: ("#B0B0B5", "#48484A"),
            .separator: ("#000000", "#FFFFFF"),
            // A true red: the orange accent is too close to the black suits' contrast story.
            .suitRed: ("#B3001B", "#FF6B6B"),
        ],
    ]
}

/// WCAG contrast between two `#RRGGBB` colors.
public enum Contrast {
    public static func ratio(_ a: String, _ b: String) -> Double {
        let (la, lb) = (luminance(a), luminance(b))
        return (max(la, lb) + 0.05) / (min(la, lb) + 0.05)
    }

    /// Red, green, blue in 0...1.
    public static func components(_ hex: String) -> (Double, Double, Double) {
        let value = UInt32(hex.dropFirst(), radix: 16) ?? 0
        return (Double((value >> 16) & 0xFF) / 255, Double((value >> 8) & 0xFF) / 255, Double(value & 0xFF) / 255)
    }

    private static func luminance(_ hex: String) -> Double {
        func channel(_ c: Double) -> Double { c <= 0.03928 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }
        let (r, g, b) = components(hex)
        return 0.2126 * channel(r) + 0.7152 * channel(g) + 0.0722 * channel(b)
    }

    private static func pow(_ x: Double, _ y: Double) -> Double { exp(y * log(x)) }
}

import Foundation

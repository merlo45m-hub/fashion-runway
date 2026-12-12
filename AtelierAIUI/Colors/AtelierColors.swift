import SwiftUI

public struct AtelierColors {
    // Brand colors
    public static let brandPrimary = Color(red: 0.16, green: 0.18, blue: 0.22)
    public static let brandSecondary: Color = .purple
    public static let brandAccent: Color = .pink

    // Semantic colors
    public static let canvasBackground: Color = Color(uiColor: .systemBackground)
    public static let canvasGrid: Color = Color.secondary.opacity(0.35)
    public static let layerBackground: Color = Color(uiColor: .secondarySystemBackground)
    public static let panelBackground: Color = Color(uiColor: .secondarySystemBackground)
    public static let toolbarBackground: Color = Color(uiColor: .tertiarySystemBackground)

    // State colors
    public static let success: Color = .green
    public static let warning: Color = .orange
    public static let error: Color = .red
    public static let info: Color = .blue

    // Text colors
    public static let textPrimary: Color = .primary
    public static let textSecondary: Color = .secondary
    public static let textTertiary: Color = .secondary.opacity(0.7)
    public static let textOnPrimary: Color = .white

    // Interactive colors
    public static let interactiveNormal: Color = .accentColor
    public static let interactiveHover: Color = .accentColor.opacity(0.8)
    public static let interactivePressed: Color = .accentColor.opacity(0.6)
    public static let interactiveDisabled: Color = .secondary

    // Selection colors
    public static let selectionPrimary: Color = .accentColor
    public static let selectionSecondary: Color = .accentColor.opacity(0.6)

    // Blend mode colors (for UI representation)
    public static let blendModeColors: [String: Color] = [
        "normal": .primary,
        "multiply": .blue,
        "screen": .cyan,
        "overlay": .purple,
        "softLight": .pink,
        "hardLight": .red,
        "colorDodge": .orange,
        "colorBurn": .brown,
        "darken": .indigo,
        "lighten": .yellow,
        "difference": .green,
        "exclusion": .mint,
        "hue": .teal,
        "saturation": .blue,
        "color": .purple,
        "luminosity": .gray
    ]
}

public extension Color {
    static let atelier = AtelierColors.self
}
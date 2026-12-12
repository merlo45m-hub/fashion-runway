import SwiftUI

public struct AtelierColors {
    // Brand colors
    public static let brandPrimary = Color(red: 0.16, green: 0.18, blue: 0.22)
    public static let brandSecondary = .purple
    public static let brandAccent = .pink

    // Semantic colors
    public static let canvasBackground = .systemBackground
    public static let canvasGrid = Color.secondary.opacity(0.35)
    public static let layerBackground = .secondarySystemBackground
    public static let panelBackground = .secondarySystemBackground
    public static let toolbarBackground = .tertiarySystemBackground

    // State colors
    public static let success = .green
    public static let warning = .orange
    public static let error = .red
    public static let info = .blue

    // Text colors
    public static let textPrimary = .primary
    public static let textSecondary = .secondary
    public static let textTertiary = .secondary.opacity(0.7)
    public static let textOnPrimary = .white

    // Interactive colors
    public static let interactiveNormal = .accentColor
    public static let interactiveHover = .accentColor.opacity(0.8)
    public static let interactivePressed = .accentColor.opacity(0.6)
    public static let interactiveDisabled = .secondary

    // Selection colors
    public static let selectionPrimary = .accentColor
    public static let selectionSecondary = .accentColor.opacity(0.6)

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
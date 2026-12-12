import SwiftUI

public struct AtelierColors {
    // Brand colors
    public static let brandPrimary = Color("BrandPrimary", bundle: .module)
    public static let brandSecondary = Color("BrandSecondary", bundle: .module)
    public static let brandAccent = Color("BrandAccent", bundle: .module)

    // Semantic colors
    public static let canvasBackground = Color("CanvasBackground", bundle: .module)
    public static let canvasGrid = Color("CanvasGrid", bundle: .module)
    public static let layerBackground = Color("LayerBackground", bundle: .module)
    public static let panelBackground = Color("PanelBackground", bundle: .module)
    public static let toolbarBackground = Color("ToolbarBackground", bundle: .module)

    // State colors
    public static let success = Color("Success", bundle: .module)
    public static let warning = Color("Warning", bundle: .module)
    public static let error = Color("Error", bundle: .module)
    public static let info = Color("Info", bundle: .module)

    // Text colors
    public static let textPrimary = Color("TextPrimary", bundle: .module)
    public static let textSecondary = Color("TextSecondary", bundle: .module)
    public static let textTertiary = Color("TextTertiary", bundle: .module)
    public static let textOnPrimary = Color("TextOnPrimary", bundle: .module)

    // Interactive colors
    public static let interactiveNormal = Color("InteractiveNormal", bundle: .module)
    public static let interactiveHover = Color("InteractiveHover", bundle: .module)
    public static let interactivePressed = Color("InteractivePressed", bundle: .module)
    public static let interactiveDisabled = Color("InteractiveDisabled", bundle: .module)

    // Selection colors
    public static let selectionPrimary = Color("SelectionPrimary", bundle: .module)
    public static let selectionSecondary = Color("SelectionSecondary", bundle: .module)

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
import SwiftUI

public struct DesignTokens {
    // Spacing
    public struct Spacing {
        public static let xxxs: CGFloat = 2
        public static let xxs: CGFloat = 4
        public static let xs: CGFloat = 8
        public static let sm: CGFloat = 12
        public static let md: CGFloat = 16
        public static let lg: CGFloat = 24
        public static let xl: CGFloat = 32
        public static let xxl: CGFloat = 48
        public static let xxxl: CGFloat = 64
    }

    // Corner radius
    public struct CornerRadius {
        public static let xs: CGFloat = 4
        public static let sm: CGFloat = 8
        public static let md: CGFloat = 12
        public static let lg: CGFloat = 16
        public static let xl: CGFloat = 24
        public static let full: CGFloat = 9999
    }

    // Typography
    public struct Typography {
        public static let displayLarge = Font.system(size: 57, weight: .regular, design: .default)
        public static let displayMedium = Font.system(size: 45, weight: .regular, design: .default)
        public static let displaySmall = Font.system(size: 36, weight: .regular, design: .default)

        public static let headlineLarge = Font.system(size: 32, weight: .semibold, design: .default)
        public static let headlineMedium = Font.system(size: 28, weight: .semibold, design: .default)
        public static let headlineSmall = Font.system(size: 24, weight: .semibold, design: .default)

        public static let titleLarge = Font.system(size: 22, weight: .medium, design: .default)
        public static let titleMedium = Font.system(size: 16, weight: .medium, design: .default)
        public static let titleSmall = Font.system(size: 14, weight: .medium, design: .default)

        public static let bodyLarge = Font.system(size: 16, weight: .regular, design: .default)
        public static let bodyMedium = Font.system(size: 14, weight: .regular, design: .default)
        public static let bodySmall = Font.system(size: 12, weight: .regular, design: .default)

        public static let labelLarge = Font.system(size: 14, weight: .semibold, design: .default)
        public static let labelMedium = Font.system(size: 12, weight: .semibold, design: .default)
        public static let labelSmall = Font.system(size: 11, weight: .semibold, design: .default)

        public static let monoLarge = Font.system(size: 16, weight: .regular, design: .monospaced)
        public static let monoMedium = Font.system(size: 14, weight: .regular, design: .monospaced)
        public static let monoSmall = Font.system(size: 12, weight: .regular, design: .monospaced)
    }

    // Shadows
    public struct Shadow {
        public static let xs = ShadowToken(radius: 2, y: 1, opacity: 0.05)
        public static let sm = ShadowToken(radius: 4, y: 2, opacity: 0.08)
        public static let md = ShadowToken(radius: 8, y: 4, opacity: 0.1)
        public static let lg = ShadowToken(radius: 16, y: 8, opacity: 0.12)
        public static let xl = ShadowToken(radius: 24, y: 12, opacity: 0.15)
    }

    public struct ShadowToken {
        let radius: CGFloat
        let y: CGFloat
        let opacity: Double

        public func apply(to view: some View) -> some View {
            view.shadow(color: .black.opacity(opacity), radius: radius, x: 0, y: y)
        }
    }

    // Animation
    public struct Animation {
        public static let fast = SwiftUI.Animation.easeOut(duration: 0.15)
        public static let normal = SwiftUI.Animation.easeOut(duration: 0.25)
        public static let slow = SwiftUI.Animation.easeOut(duration: 0.35)
        public static let spring = SwiftUI.Animation.spring(response: 0.4, dampingFraction: 0.8)
        public static let springFast = SwiftUI.Animation.spring(response: 0.3, dampingFraction: 0.7)
    }

    // Breakpoints (for responsive design)
    public struct Breakpoints {
        public static let compact: CGFloat = 0
        public static let medium: CGFloat = 520
        public static let expanded: CGFloat = 840
        public static let large: CGFloat = 1200
        public static let extraLarge: CGFloat = 1600
    }

    // Icon sizes
    public struct IconSize {
        public static let xs: CGFloat = 12
        public static let sm: CGFloat = 16
        public static let md: CGFloat = 20
        public static let lg: CGFloat = 24
        public static let xl: CGFloat = 32
        public static let xxl: CGFloat = 48
    }

    // Border widths
    public struct BorderWidth {
        public static let hairline: CGFloat = 0.5
        public static let thin: CGFloat = 1
        public static let medium: CGFloat = 2
        public static let thick: CGFloat = 3
    }

    // Opacity
    public struct Opacity {
        public static let disabled: Double = 0.38
        public static let hover: Double = 0.08
        public static let pressed: Double = 0.12
        public static let overlay: Double = 0.32
        public static let modal: Double = 0.4
    }

    // Z-index layers
    public struct ZIndex {
        public static let base: Double = 0
        public static let dropdown: Double = 100
        public static let sticky: Double = 200
        public static let modal: Double = 400
        public static let popover: Double = 500
        public static let tooltip: Double = 600
        public static let toast: Double = 700
    }
}

public extension DesignTokens {
    static let spacing = Spacing.self
    static let radius = CornerRadius.self
    static let type = Typography.self
    static let shadow = Shadow.self
    static let animation = Animation.self
    static let breakpoint = Breakpoints.self
    static let icon = IconSize.self
    static let border = BorderWidth.self
    static let opacity = Opacity.self
    static let zIndex = ZIndex.self
}
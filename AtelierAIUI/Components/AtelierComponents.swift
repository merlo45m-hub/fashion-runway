import SwiftUI

// MARK: - AtelierButton

public struct AtelierButton: View {
    public enum Style {
        case primary
        case secondary
        case tertiary
        case destructive
        case ghost
    }

    public enum Size {
        case small
        case medium
        case large
    }

    let title: String
    let systemImage: String?
    let style: Style
    let size: Size
    let isEnabled: Bool
    let isLoading: Bool
    let action: () -> Void

    @Environment(\.accessibilityReduceMotion) var reduceMotion
    @State private var isPressed = false

    public init(
        _ title: String,
        systemImage: String? = nil,
        style: Style = .primary,
        size: Size = .medium,
        isEnabled: Bool = true,
        isLoading: Bool = false,
        action: @escaping () -> Void
    ) {
        self.title = title
        self.systemImage = systemImage
        self.style = style
        self.size = size
        self.isEnabled = isEnabled
        self.isLoading = isLoading
        self.action = action
    }

    public var body: some View {
        Button(action: {
            guard isEnabled, !isLoading else { return }
            action()
        }) {
            HStack(spacing: spacing) {
                if isLoading {
                    ProgressView()
                        .controlSize(progressSize)
                } else if let systemImage = systemImage {
                    Image(systemName: systemImage)
                        .font(iconFont)
                }
                Text(title)
                    .font(labelFont)
            }
            .foregroundStyle(foregroundColor)
            .padding(.horizontal, horizontalPadding)
            .padding(.vertical, verticalPadding)
            .frame(maxWidth: size == .large ? .infinity : nil)
            .background(backgroundColor)
            .clipShape(RoundedRectangle(cornerRadius: DesignTokens.CornerRadius.md))
            .overlay(borderOverlay)
            .scaleEffect(isPressed && !reduceMotion ? 0.98 : 1.0)
            .animation(reduceMotion ? nil : DesignTokens.Animation.fast, value: isPressed)
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled || isLoading)
        .accessibilityLabel(title)
        .accessibilityHint(isLoading ? "Loading" : "Double tap to activate")
        .accessibilityAddTraits(.isButton)
        .accessibilityValue(isEnabled ? "Enabled" : "Disabled")
        .onLongPressGesture(minimumDuration: 0, maximumDistance: .infinity, pressing: { pressing in
            isPressed = pressing
        }, perform: {})
    }

    private var spacing: CGFloat {
        switch size {
        case .small: return DesignTokens.Spacing.xxs
        case .medium: return DesignTokens.Spacing.xs
        case .large: return DesignTokens.Spacing.sm
        }
    }

    private var horizontalPadding: CGFloat {
        switch size {
        case .small: return DesignTokens.Spacing.sm
        case .medium: return DesignTokens.Spacing.md
        case .large: return DesignTokens.Spacing.lg
        }
    }

    private var verticalPadding: CGFloat {
        switch size {
        case .small: return DesignTokens.Spacing.xs
        case .medium: return DesignTokens.Spacing.sm
        case .large: return DesignTokens.Spacing.md
        }
    }

    private var labelFont: Font {
        switch size {
        case .small: return DesignTokens.Typography.labelSmall
        case .medium: return DesignTokens.Typography.labelMedium
        case .large: return DesignTokens.Typography.labelLarge
        }
    }

    private var iconFont: Font {
        switch size {
        case .small: return .system(size: DesignTokens.IconSize.sm, weight: .medium)
        case .medium: return .system(size: DesignTokens.IconSize.md, weight: .medium)
        case .large: return .system(size: DesignTokens.IconSize.lg, weight: .medium)
        }
    }

    private var progressSize: ControlSize {
        switch size {
        case .small: return .mini
        case .medium: return .small
        case .large: return .regular
        }
    }

    private var foregroundColor: Color {
        switch style {
        case .primary: return AtelierColors.textOnPrimary
        case .secondary: return AtelierColors.brandPrimary
        case .tertiary: return AtelierColors.textPrimary
        case .destructive: return AtelierColors.textOnPrimary
        case .ghost: return AtelierColors.textPrimary
        }
    }

    private var backgroundColor: Color {
        let baseOpacity = isEnabled ? 1.0 : DesignTokens.Opacity.disabled

        switch style {
        case .primary:
            return AtelierColors.brandPrimary.opacity(baseOpacity)
        case .secondary:
            return AtelierColors.brandPrimary.opacity(baseOpacity * 0.1)
        case .tertiary:
            return AtelierColors.interactiveNormal.opacity(baseOpacity * 0.1)
        case .destructive:
            return AtelierColors.error.opacity(baseOpacity)
        case .ghost:
            return Color.clear
        }
    }

    @ViewBuilder
    private var borderOverlay: some View {
        switch style {
        case .secondary:
            RoundedRectangle(cornerRadius: DesignTokens.CornerRadius.md)
                .stroke(AtelierColors.brandPrimary.opacity(isEnabled ? 1.0 : DesignTokens.Opacity.disabled), lineWidth: DesignTokens.BorderWidth.thin)
        case .tertiary:
            RoundedRectangle(cornerRadius: DesignTokens.CornerRadius.md)
                .stroke(Color.clear, lineWidth: 0)
        case .ghost:
            RoundedRectangle(cornerRadius: DesignTokens.CornerRadius.md)
                .stroke(AtelierColors.interactiveNormal.opacity(isEnabled ? 1.0 : DesignTokens.Opacity.disabled), lineWidth: DesignTokens.BorderWidth.thin)
        default:
            EmptyView()
        }
    }
}

// MARK: - AtelierTextField

public struct AtelierTextField: View {
    let label: String
    let placeholder: String
    @Binding var text: String
    let errorMessage: String?
    let keyboardType: UIKeyboardType
    let isSecure: Bool

    @FocusState private var isFocused: Bool

    public init(
        _ label: String,
        placeholder: String = "",
        text: Binding<String>,
        errorMessage: String? = nil,
        keyboardType: UIKeyboardType = .default,
        isSecure: Bool = false
    ) {
        self.label = label
        self.placeholder = placeholder
        self._text = text
        self.errorMessage = errorMessage
        self.keyboardType = keyboardType
        self.isSecure = isSecure
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.xxs) {
            if !label.isEmpty {
                Text(label)
                    .font(DesignTokens.Typography.labelSmall)
                    .foregroundStyle(AtelierColors.textSecondary)
            }

            Group {
                if isSecure {
                    SecureField(placeholder, text: $text)
                } else {
                    TextField(placeholder, text: $text)
                }
            }
            .keyboardType(keyboardType)
            .font(DesignTokens.Typography.bodyMedium)
            .padding(DesignTokens.Spacing.sm)
            .background(AtelierColors.panelBackground)
            .clipShape(RoundedRectangle(cornerRadius: DesignTokens.CornerRadius.sm))
            .overlay(
                RoundedRectangle(cornerRadius: DesignTokens.CornerRadius.sm)
                    .stroke(borderColor, lineWidth: DesignTokens.BorderWidth.thin)
            )
            .focused($isFocused)
            .accessibilityLabel(label)
            .accessibilityHint(placeholder.isEmpty ? "Enter \(label.lowercased())" : placeholder)
            .accessibilityValue(text.isEmpty ? "Empty" : text)

            if let error = errorMessage {
                Text(error)
                    .font(DesignTokens.Typography.labelSmall)
                    .foregroundStyle(AtelierColors.error)
                    .accessibilityLabel("Error: \(error)")
            }
        }
    }

    private var borderColor: Color {
        if errorMessage != nil {
            return AtelierColors.error
        } else if isFocused {
            return AtelierColors.brandPrimary
        } else {
            return AtelierColors.interactiveNormal
        }
    }
}

// MARK: - AtelierSlider

public struct AtelierSlider: View {
    let label: String
    @Binding var value: Float
    let range: ClosedRange<Float>
    let step: Float
    let unit: String?
    let accessibilityHint: String?

    public init(
        _ label: String,
        value: Binding<Float>,
        in range: ClosedRange<Float> = 0...1,
        step: Float = 0.01,
        unit: String? = nil,
        accessibilityHint: String? = nil
    ) {
        self.label = label
        self._value = value
        self.range = range
        self.step = step
        self.unit = unit
        self.accessibilityHint = accessibilityHint
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.xxs) {
            HStack {
                Text(label)
                    .font(DesignTokens.Typography.labelMedium)
                Spacer()
                Text("\(valueDisplay)\(unit ?? "")")
                    .font(DesignTokens.Typography.monoSmall)
                    .foregroundStyle(AtelierColors.textSecondary)
            }

            Slider(value: $value, in: range, step: step)
                .accessibilityLabel(label)
                .accessibilityHint(accessibilityHint ?? "Swipe up or down to adjust")
                .accessibilityValue("\(valueDisplay) percent")
                .accessibilityAdjustableAction { direction in
                    switch direction {
                    case .increment:
                        value = min(value + step, range.upperBound)
                    case .decrement:
                        value = max(value - step, range.lowerBound)
                    @unknown default:
                        break
                    }
                }
        }
    }

    private var valueDisplay: String {
        if range.upperBound <= 1.0 {
            return "\(Int(value * 100))%"
        } else {
            return String(format: "%.1f", value)
        }
    }
}

// MARK: - AtelierCard

public struct AtelierCard<Content: View>: View {
    let content: Content
    let padding: CGFloat
    let cornerRadius: CGFloat
    let shadow: DesignTokens.ShadowToken?

    public init(
        padding: CGFloat = DesignTokens.Spacing.md,
        cornerRadius: CGFloat = DesignTokens.CornerRadius.md,
        shadow: DesignTokens.ShadowToken? = DesignTokens.Shadow.sm,
        @ViewBuilder content: () -> Content
    ) {
        self.content = content()
        self.padding = padding
        self.cornerRadius = cornerRadius
        self.shadow = shadow
    }

    public var body: some View {
        content
            .padding(padding)
            .background(AtelierColors.panelBackground)
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius))
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius)
                    .stroke(AtelierColors.interactiveNormal.opacity(0.2), lineWidth: DesignTokens.BorderWidth.hairline)
            )
            .ifLet(shadow) { view, shadow in
                shadow.apply(to: view)
            }
    }
}

extension View {
    @ViewBuilder
    func ifLet<T>(_ value: T?, transform: (Self, T) -> some View) -> some View {
        if let value = value {
            transform(self, value)
        } else {
            self
        }
    }
}

// MARK: - AtelierBadge

public struct AtelierBadge: View {
    let text: String
    let systemImage: String?
    let style: Style

    public enum Style {
        case neutral
        case primary
        case success
        case warning
        case error
        case info
    }

    public init(_ text: String, systemImage: String? = nil, style: Style = .neutral) {
        self.text = text
        self.systemImage = systemImage
        self.style = style
    }

    public var body: some View {
        HStack(spacing: DesignTokens.Spacing.xxs) {
            if let systemImage = systemImage {
                Image(systemName: systemImage)
                    .font(.system(size: DesignTokens.IconSize.xs, weight: .medium))
            }
            Text(text)
                .font(DesignTokens.Typography.labelSmall)
        }
        .padding(.horizontal, DesignTokens.Spacing.sm)
        .padding(.vertical, DesignTokens.Spacing.xxs)
        .background(backgroundColor)
        .foregroundStyle(foregroundColor)
        .clipShape(Capsule())
    }

    private var backgroundColor: Color {
        switch style {
        case .neutral: return AtelierColors.interactiveNormal.opacity(0.2)
        case .primary: return AtelierColors.brandPrimary.opacity(0.2)
        case .success: return AtelierColors.success.opacity(0.2)
        case .warning: return AtelierColors.warning.opacity(0.2)
        case .error: return AtelierColors.error.opacity(0.2)
        case .info: return AtelierColors.info.opacity(0.2)
        }
    }

    private var foregroundColor: Color {
        switch style {
        case .neutral: return AtelierColors.textSecondary
        case .primary: return AtelierColors.brandPrimary
        case .success: return AtelierColors.success
        case .warning: return AtelierColors.warning
        case .error: return AtelierColors.error
        case .info: return AtelierColors.info
        }
    }
}

// MARK: - AtelierPanel

public struct AtelierPanel<Content: View>: View {
    let title: String
    let systemImage: String?
    let isCollapsible: Bool
    let content: Content

    @State private var isCollapsed = false

    public init(
        _ title: String,
        systemImage: String? = nil,
        isCollapsible: Bool = true,
        @ViewBuilder content: () -> Content
    ) {
        self.title = title
        self.systemImage = systemImage
        self.isCollapsible = isCollapsible
        self.content = content()
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button(action: {
                if isCollapsible {
                    withAnimation(DesignTokens.Animation.normal) {
                        isCollapsed.toggle()
                    }
                }
            }) {
                HStack(spacing: DesignTokens.Spacing.xs) {
                    if let systemImage = systemImage {
                        Image(systemName: systemImage)
                            .font(DesignTokens.Typography.titleMedium)
                    }
                    Text(title)
                        .font(DesignTokens.Typography.headlineSmall)
                    Spacer()
                    if isCollapsible {
                        Image(systemName: "chevron.down")
                            .font(DesignTokens.Typography.labelSmall)
                            .rotationEffect(.degrees(isCollapsed ? -90 : 0))
                            .animation(DesignTokens.Animation.fast, value: isCollapsed)
                    }
                }
                .foregroundStyle(AtelierColors.textPrimary)
            }
            .buttonStyle(.plain)

            if !isCollapsed {
                content
                    .padding(.top, DesignTokens.Spacing.md)
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .padding(DesignTokens.Spacing.md)
        .background(AtelierColors.panelBackground)
        .clipShape(RoundedRectangle(cornerRadius: DesignTokens.CornerRadius.lg))
        .overlay(
            RoundedRectangle(cornerRadius: DesignTokens.CornerRadius.lg)
                .stroke(AtelierColors.interactiveNormal.opacity(0.2), lineWidth: DesignTokens.BorderWidth.hairline)
        )
    }
}

// MARK: - AtelierDivider

public struct AtelierDivider: View {
    let axis: Axis

    public init(_ axis: Axis = .horizontal) {
        self.axis = axis
    }

    public var body: some View {
        Rectangle()
            .fill(AtelierColors.interactiveNormal.opacity(0.2))
            .frame(width: axis == .vertical ? DesignTokens.BorderWidth.hairline : nil,
                   height: axis == .horizontal ? DesignTokens.BorderWidth.hairline : nil)
    }
}

// MARK: - AtelierTooltip

public struct AtelierTooltip<Content: View>: View {
    let content: Content
    let message: String
    let position: Position

    @State private var isHovering = false

    public enum Position {
        case top, bottom, leading, trailing
    }

    public init(
        message: String,
        position: Position = .top,
        @ViewBuilder content: () -> Content
    ) {
        self.message = message
        self.position = position
        self.content = content()
    }

    public var body: some View {
        content
            .onHover { hovering in
                withAnimation(DesignTokens.Animation.fast) {
                    isHovering = hovering
                }
            }
            .overlay(alignment: tooltipAlignment) {
                if isHovering {
                    Text(message)
                        .font(DesignTokens.Typography.labelSmall)
                        .padding(DesignTokens.Spacing.sm)
                        .background(AtelierColors.textPrimary)
                        .foregroundStyle(AtelierColors.panelBackground)
                        .clipShape(RoundedRectangle(cornerRadius: DesignTokens.CornerRadius.sm))
                        .shadow(color: .black.opacity(0.2), radius: 8, x: 0, y: 4)
                        .offset(tooltipOffset)
                        .transition(.opacity.combined(with: .scale))
                        .zIndex(DesignTokens.ZIndex.tooltip)
                }
            }
    }

    private var tooltipAlignment: Alignment {
        switch position {
        case .top: return .bottom
        case .bottom: return .top
        case .leading: return .trailing
        case .trailing: return .leading
        }
    }

    private var tooltipOffset: CGSize {
        let offset: CGFloat = 8
        switch position {
        case .top: return CGSize(width: 0, height: -offset)
        case .bottom: return CGSize(width: 0, height: offset)
        case .leading: return CGSize(width: -offset, height: 0)
        case .trailing: return CGSize(width: offset, height: 0)
        }
    }
}
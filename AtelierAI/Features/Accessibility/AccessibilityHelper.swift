import SwiftUI
import UIKit

struct AccessibilityHelper {
    static func configureVoiceOver() {
        UIAccessibility.isVoiceOverRunning
    }

    static func announce(_ announcement: String) {
        UIAccessibility.post(notification: .announcement, argument: announcement)
    }

    static func layoutChanged() {
        UIAccessibility.post(notification: .layoutChanged, argument: nil)
    }

    static func screenChanged() {
        UIAccessibility.post(notification: .screenChanged, argument: nil)
    }
}

extension View {
    func accessibilityElement(
        label: String? = nil,
        hint: String? = nil,
        value: String? = nil,
        traits: AccessibilityTraits = [],
        actions: [AccessibilityAction] = []
    ) -> some View {
        self
            .accessibilityLabel(label ?? "")
            .accessibilityHint(hint ?? "")
            .accessibilityValue(value ?? "")
            .accessibilityAddTraits(traits)
            .accessibilityActions(actions)
    }

    func accessibilityCanvasElement(
        label: String,
        hint: String = "Double tap to select, drag to draw",
        traits: AccessibilityTraits = [.allowsDirectInteraction]
    ) -> some View {
        self
            .accessibilityLabel(label)
            .accessibilityHint(hint)
            .accessibilityAddTraits(traits)
            .accessibilityAction(.magicTap) {
                // Toggle drawing mode
            }
            .accessibilityAction(.escape) {
                // Exit drawing mode
            }
    }

    func accessibilityLayerElement(
        name: String,
        isVisible: Bool,
        opacity: Float,
        index: Int,
        total: Int
    ) -> some View {
        self
            .accessibilityLabel("Layer \(index + 1) of \(total): \(name)")
            .accessibilityHint("Double tap to toggle visibility. Swipe up/down to adjust opacity.")
            .accessibilityValue("\(isVisible ? "Visible" : "Hidden"), \(Int(opacity * 100))% opacity")
            .accessibilityAddTraits([.isButton, .allowsDirectInteraction])
            .accessibilityAction(named: isVisible ? "Hide Layer" : "Show Layer") {
                // Toggle visibility
            }
            .accessibilityAction(named: "Increase Opacity") {
                // Increase opacity
            }
            .accessibilityAction(named: "Decrease Opacity") {
                // Decrease opacity
            }
    }

    func accessibilityToolbarButton(
        label: String,
        hint: String,
        isSelected: Bool = false
    ) -> some View {
        self
            .accessibilityLabel(label)
            .accessibilityHint(hint)
            .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : [.isButton])
            .accessibilityValue(isSelected ? "Selected" : "Not selected")
    }
}

struct AccessibleColor {
    static let minimumContrastRatio: CGFloat = 4.5
    static let enhancedContrastRatio: CGFloat = 7.0

    static func meetsContrast(_ foreground: UIColor, _ background: UIColor, enhanced: Bool = false) -> Bool {
        let ratio = contrastRatio(foreground, background)
        return ratio >= (enhanced ? enhancedContrastRatio : minimumContrastRatio)
    }

    private static func contrastRatio(_ color1: UIColor, _ color2: UIColor) -> CGFloat {
        let l1 = relativeLuminance(color1)
        let l2 = relativeLuminance(color2)
        let lighter = max(l1, l2)
        let darker = min(l1, l2)
        return (lighter + 0.05) / (darker + 0.05)
    }

    private static func relativeLuminance(_ color: UIColor) -> CGFloat {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        color.getRed(&r, green: &g, blue: &b, alpha: &a)

        func normalize(_ c: CGFloat) -> CGFloat {
            return c <= 0.03928 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
        }

        return 0.2126 * normalize(r) + 0.7152 * normalize(g) + 0.0722 * normalize(b)
    }
}

struct ReducedMotionModifier: ViewModifier {
    @Environment(\.accessibilityReduceMotion) var reduceMotion

    func body(content: Content) -> some View {
        if reduceMotion {
            content
                .animation(nil, value: UUID())
                .transition(.identity)
        } else {
            content
        }
    }
}

struct ReduceTransparencyModifier: ViewModifier {
    @Environment(\.accessibilityReduceTransparency) var reduceTransparency

    func body(content: Content) -> some View {
        if reduceTransparency {
            content
                .background(.regularMaterial)
        } else {
            content
        }
    }
}

struct DifferentiateWithoutColorModifier: ViewModifier {
    @Environment(\.accessibilityDifferentiateWithoutColor) var differentiateWithoutColor

    func body(content: Content) -> some View {
        content.environment(\.accessibilityDifferentiateWithoutColor, differentiateWithoutColor)
    }
}

extension View {
    func accessibleAnimation() -> some View {
        modifier(ReducedMotionModifier())
    }

    func accessibleTransparency() -> some View {
        modifier(ReduceTransparencyModifier())
    }

    func accessibleColorDifferentiation() -> some View {
        modifier(DifferentiateWithoutColorModifier())
    }
}

struct VoiceControlCommand {
    let phrase: String
    let action: () -> Void
}

struct VoiceControlCommands: ViewModifier {
    let commands: [VoiceControlCommand]

    func body(content: Content) -> some View {
        content
            .onAppear {
                for command in commands {
                    UIAccessibility.voiceOverIdentifier = command.phrase
                }
            }
    }
}

extension View {
    func voiceControlCommands(_ commands: [VoiceControlCommand]) -> some View {
        modifier(VoiceControlCommands(commands: commands))
    }
}

struct SwitchControlNavigation: ViewModifier {
    func body(content: Content) -> some View {
        content
            .accessibilityElement(children: .contain)
            .accessibilityNavigationStyle(.combined)
    }
}

struct AccessibleTextField: View {
    let title: String
    let placeholder: String
    @Binding var text: String
    let errorMessage: String?
    let keyboardType: UIKeyboardType

    init(
        _ title: String,
        placeholder: String = "",
        text: Binding<String>,
        errorMessage: String? = nil,
        keyboardType: UIKeyboardType = .default
    ) {
        self.title = title
        self.placeholder = placeholder
        self._text = text
        self.errorMessage = errorMessage
        self.keyboardType = keyboardType
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)

            TextField(placeholder, text: $text)
                .keyboardType(keyboardType)
                .textFieldStyle(.roundedBorder)
                .accessibilityLabel(title)
                .accessibilityHint(placeholder.isEmpty ? "Enter \(title.lowercased())" : placeholder)
                .accessibilityValue(text.isEmpty ? "Empty" : text)
                .accessibilityAddTraits(.isSearchField)

            if let error = errorMessage {
                Text(error)
                    .font(.caption)
                    .foregroundStyle(.red)
                    .accessibilityLabel("Error: \(error)")
            }
        }
    }
}

struct AccessibleButton: View {
    let label: String
    let systemImage: String?
    let action: () -> Void
    let isDestructive: Bool
    let isEnabled: Bool
    let accessibilityHint: String?

    init(
        _ label: String,
        systemImage: String? = nil,
        isDestructive: Bool = false,
        isEnabled: Bool = true,
        accessibilityHint: String? = nil,
        action: @escaping () -> Void
    ) {
        self.label = label
        self.systemImage = systemImage
        self.isDestructive = isDestructive
        self.isEnabled = isEnabled
        self.accessibilityHint = accessibilityHint
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            HStack {
                if let systemImage = systemImage {
                    Image(systemName: systemImage)
                }
                Text(label)
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.borderedProminent)
        .tint(isDestructive ? .red : .accentColor)
        .disabled(!isEnabled)
        .accessibilityLabel(label)
        .accessibilityHint(accessibilityHint ?? "Double tap to activate")
        .accessibilityAddTraits(.isButton)
        .accessibilityValue(isEnabled ? "Enabled" : "Disabled")
    }
}

struct AccessibleSlider: View {
    let label: String
    @Binding var value: Float
    let range: ClosedRange<Float>
    let step: Float
    let accessibilityHint: String?

    init(
        _ label: String,
        value: Binding<Float>,
        in range: ClosedRange<Float> = 0...1,
        step: Float = 0.01,
        accessibilityHint: String? = nil
    ) {
        self.label = label
        self._value = value
        self.range = range
        self.step = step
        self.accessibilityHint = accessibilityHint
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("\(label): \(Int(value * 100))%")
                .font(.caption)
                .foregroundStyle(.secondary)

            Slider(value: $value, in: range, step: step)
                .accessibilityLabel(label)
                .accessibilityHint(accessibilityHint ?? "Swipe up or down to adjust")
                .accessibilityValue("\(Int(value * 100)) percent")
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
}
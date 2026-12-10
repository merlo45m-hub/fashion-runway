import Foundation
import SwiftUI

// MARK: - Localization Helper

enum L10n {
    static func localized(_ key: String, comment: String = "") -> String {
        return NSLocalizedString(key, comment: comment)
    }
}

// MARK: - String Extension

extension String {
    var localized: String {
        return L10n.localized(self)
    }

    func localized(with comment: String) -> String {
        return L10n.localized(self, comment: comment)
    }
}

// MARK: - LocalizedStringKey Extension (for SwiftUI)

extension LocalizedStringKey {
    var stringValue: String {
        let mirror = Mirror(reflecting: self)
        for child in mirror.children {
            if child.label == "key" {
                return child.value as? String ?? ""
            }
        }
        return ""
    }
}

// MARK: - View Extension for Localization

extension View {
    func localized(_ key: String, comment: String = "") -> some View {
        self
            .accessibilityLabel(key.localized)
            .accessibilityHint(comment)
    }
}

// MARK: - Format Helpers

extension Date {
    func localizedString(
        dateStyle: DateFormatter.Style = .medium,
        timeStyle: DateFormatter.Style = .short
    ) -> String {
        let formatter = DateFormatter()
        formatter.dateStyle = dateStyle
        formatter.timeStyle = timeStyle
        formatter.locale = Locale.current
        return formatter.string(from: self)
    }

    func localizedRelativeString() -> String {
        let formatter = RelativeDateTimeFormatter()
        formatter.locale = Locale.current
        formatter.unitsStyle = .full
        return formatter.localizedString(for: self, relativeTo: Date())
    }
}

extension NumberFormatter {
    static func localizedPercent() -> NumberFormatter {
        let formatter = NumberFormatter()
        formatter.numberStyle = .percent
        formatter.locale = Locale.current
        formatter.minimumFractionDigits = 0
        formatter.maximumFractionDigits = 0
        return formatter
    }

    static func localizedDecimal(fractionDigits: Int = 1) -> NumberFormatter {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.locale = Locale.current
        formatter.minimumFractionDigits = fractionDigits
        formatter.maximumFractionDigits = fractionDigits
        return formatter
    }

    static func localizedCurrency() -> NumberFormatter {
        let formatter = NumberFormatter()
        formatter.numberStyle = .currency
        formatter.locale = Locale.current
        return formatter
    }
}

extension Measurement {
    func localizedString(unitStyle: MeasurementFormatter.UnitStyle = .medium) -> String {
        let formatter = MeasurementFormatter()
        formatter.unitStyle = unitStyle
        formatter.locale = Locale.current
        return formatter.string(from: self)
    }
}

// MARK: - Pluralization Helper

func localizedPlural(
    _ count: Int,
    singular: String,
    plural: String,
    zero: String? = nil
) -> String {
    switch count {
    case 0:
        return zero ?? plural.localized
    case 1:
        return singular.localized
    default:
        return String(format: plural.localized, count)
    }
}

// MARK: - Language Detection

enum AppLanguage: String, CaseIterable {
    case english = "en"
    case spanish = "es"
    case french = "fr"
    case italian = "it"
    case japanese = "ja"
    case korean = "ko"
    case chineseSimplified = "zh-Hans"
    case chineseTraditional = "zh-Hant"

    var displayName: String {
        switch self {
        case .english: return "English"
        case .spanish: return "Español"
        case .french: return "Français"
        case .italian: return "Italiano"
        case .japanese: return "日本語"
        case .korean: return "한국어"
        case .chineseSimplified: return "简体中文"
        case .chineseTraditional: return "繁體中文"
        }
    }

    var nativeName: String {
        switch self {
        case .english: return "English"
        case .spanish: return "Español"
        case .french: return "Français"
        case .italian: return "Italiano"
        case .japanese: return "日本語"
        case .korean: return "한국어"
        case .chineseSimplified: return "简体中文"
        case .chineseTraditional: return "繁體中文"
        }
    }

    var locale: Locale {
        return Locale(identifier: rawValue)
    }

    var flag: String {
        switch self {
        case .english: return "🇺🇸"
        case .spanish: return "🇪🇸"
        case .french: return "🇫🇷"
        case .italian: return "🇮🇹"
        case .japanese: return "🇯🇵"
        case .korean: return "🇰🇷"
        case .chineseSimplified: return "🇨🇳"
        case .chineseTraditional: return "🇹🇼"
        }
    }
}

// MARK: - Language Manager

@MainActor
final class LanguageManager: ObservableObject {
    static let shared = LanguageManager()

    @Published var currentLanguage: AppLanguage = .english

    private init() {
        // Load from UserDefaults or system
        if let saved = UserDefaults.standard.string(forKey: "app.language"),
           let language = AppLanguage(rawValue: saved) {
            currentLanguage = language
        } else {
            // Use system language if supported
            let systemCode = Locale.current.languageCode ?? "en"
            currentLanguage = AppLanguage(rawValue: systemCode) ?? .english
        }
    }

    func setLanguage(_ language: AppLanguage) {
        currentLanguage = language
        UserDefaults.standard.set(language.rawValue, forKey: "app.language")

        // Update bundle language
        UserDefaults.standard.set([language.rawValue], forKey: "AppleLanguages")
        UserDefaults.standard.synchronize()

        // Post notification for views to update
        NotificationCenter.default.post(name: .languageChanged, object: language)
    }
}

extension Notification.Name {
    static let languageChanged = Notification.Name("languageChanged")
}

// MARK: - SwiftUI Environment Key

struct LanguageEnvironmentKey: EnvironmentKey {
    static let defaultValue = LanguageManager.shared
}

extension EnvironmentValues {
    var languageManager: LanguageManager {
        get { self[LanguageEnvironmentKey.self] }
        set { self[LanguageEnvironmentKey.self] = newValue }
    }
}
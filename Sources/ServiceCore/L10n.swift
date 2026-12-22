import Foundation

public enum AppLanguage: String, CaseIterable, Sendable {
    case system = "system"
    case zhHans = "zh-Hans"
    case en = "en"

    public var displayName: String {
        switch self {
        case .system: L10n.t("跟随系统", "Follow System")
        case .zhHans: "简体中文"
        case .en: "English"
        }
    }
}

public enum L10n {
    public static let storageKey = "appLanguage"

    public static var preferred: AppLanguage {
        get {
            guard let raw = UserDefaults.standard.string(forKey: storageKey),
                  let lang = AppLanguage(rawValue: raw) else { return .system }
            return lang
        }
        set {
            UserDefaults.standard.set(newValue.rawValue, forKey: storageKey)
        }
    }

    public static var isEnglish: Bool {
        switch preferred {
        case .en: return true
        case .zhHans: return false
        case .system:
            let first = Locale.preferredLanguages.first?.lowercased() ?? "en"
            return !first.hasPrefix("zh")
        }
    }

    public static func t(_ zh: String, _ en: String) -> String {
        isEnglish ? en : zh
    }
}

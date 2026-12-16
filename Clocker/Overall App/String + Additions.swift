// Copyright © 2015–2026 Adrak Studio LLC

import Cocoa

extension String {
    func filteredName() -> String {
        var filteredAddress = self

        let commaSeperatedComponents = components(separatedBy: ",")

        if let first = commaSeperatedComponents.first {
            filteredAddress = first
        }

        return filteredAddress
    }

    func localized() -> String {
        return InterfaceLanguage.localized(self)
    }
}

extension Notification.Name {
    static let interfaceLanguageDidChange = Notification.Name("ClockerInterfaceLanguageDidChange")
}

enum InterfaceLanguage: String, CaseIterable {
    case system
    case english = "en"
    case simplifiedChinese = "zh-Hans"

    private static let preferenceKey = "ClockerInterfaceLanguage"
    private static let englishBundle = bundle(for: "en")
    private static var activeBundle = selected.resolveBundle()

    static var selected: Self {
        UserDefaults.standard.string(forKey: preferenceKey).flatMap(Self.init(rawValue:)) ?? .system
    }

    var title: String {
        switch self {
        case .system: return "System".localized()
        case .english: return "English"
        case .simplifiedChinese: return "简体中文"
        }
    }

    static func migrateLegacyLanguageOverride() {
        let defaults = UserDefaults.standard
        let migrationKey = "ClockerMigratedInterfaceLanguage"
        guard !defaults.bool(forKey: migrationKey) else { return }
        if selected != .system, let appID = Bundle.main.bundleIdentifier,
           defaults.persistentDomain(forName: appID)?["AppleLanguages"] as? [String] == [selected.rawValue] {
            defaults.removeObject(forKey: "AppleLanguages")
        }
        defaults.set(true, forKey: migrationKey)
    }

    func save() {
        UserDefaults.standard.set(rawValue, forKey: Self.preferenceKey)
        Self.activeBundle = resolveBundle()
        NotificationCenter.default.post(name: .interfaceLanguageDidChange, object: nil)
    }

    static var panelDateLocale: Locale {
        let language = activeBundle?.bundleURL.deletingPathExtension().lastPathComponent
        return Locale(identifier: language == simplifiedChinese.rawValue ? "zh-Hans" : "en_US")
    }

    static func localized(_ key: String) -> String {
        let fallback = englishBundle?.localizedString(forKey: key, value: key, table: nil) ?? key
        return activeBundle?.localizedString(forKey: key, value: fallback, table: nil) ?? fallback
    }

    private func resolveBundle() -> Bundle? {
        guard self == .system else { return Self.bundle(for: rawValue) }
        let preferences = UserDefaults.standard.persistentDomain(forName: UserDefaults.globalDomain)?["AppleLanguages"] as? [String]
        let supported = Bundle.main.localizations.filter { $0 != "Base" }
        let region = Bundle.preferredLocalizations(from: supported, forPreferences: preferences ?? Locale.preferredLanguages).first
        return region.flatMap(Self.bundle(for:))
    }

    private static func bundle(for language: String) -> Bundle? {
        Bundle.main.url(forResource: language, withExtension: "lproj").flatMap(Bundle.init(url:))
    }
}

func interfaceLocalizedString(_ key: String, comment _: String) -> String {
    InterfaceLanguage.localized(key)
}

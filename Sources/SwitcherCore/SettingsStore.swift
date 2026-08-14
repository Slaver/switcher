import Foundation

/// Persists `AppSettings` as JSON in `UserDefaults`. The defaults instance is
/// injectable so tests can use an isolated suite.
public final class SettingsStore: @unchecked Sendable {
    private let defaults: UserDefaults
    private let key: String

    public init(defaults: UserDefaults = .standard, key: String = "switcher.settings") {
        self.defaults = defaults
        self.key = key
    }

    public func load() -> AppSettings {
        guard let data = defaults.data(forKey: key),
              let settings = try? JSONDecoder().decode(AppSettings.self, from: data) else {
            return AppSettings()
        }
        return settings
    }

    /// Validates before persisting, so a conflicting configuration is never saved.
    public func save(_ settings: AppSettings) throws {
        try settings.validate()
        let data = try JSONEncoder().encode(settings)
        defaults.set(data, forKey: key)
    }
}

import Foundation

struct AppSettings: Codable, Equatable, Sendable {
    var calibration: PostureCalibration?
    var postureConfiguration: PostureConfiguration
    var isPaused: Bool
    var reminderCooldown: TimeInterval
    var playAlertSound: Bool

    init(
        calibration: PostureCalibration?,
        postureConfiguration: PostureConfiguration,
        isPaused: Bool,
        reminderCooldown: TimeInterval,
        playAlertSound: Bool = true
    ) {
        self.calibration = calibration
        self.postureConfiguration = postureConfiguration
        self.isPaused = isPaused
        self.reminderCooldown = reminderCooldown
        self.playAlertSound = playAlertSound
    }

    private enum CodingKeys: String, CodingKey {
        case calibration
        case postureConfiguration
        case isPaused
        case reminderCooldown
        case playAlertSound
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        calibration = try container.decodeIfPresent(PostureCalibration.self, forKey: .calibration)
        postureConfiguration = try container.decode(PostureConfiguration.self, forKey: .postureConfiguration)
        isPaused = try container.decode(Bool.self, forKey: .isPaused)
        reminderCooldown = try container.decode(TimeInterval.self, forKey: .reminderCooldown)
        playAlertSound = try container.decodeIfPresent(Bool.self, forKey: .playAlertSound) ?? true
    }

    static let `default` = AppSettings(
        calibration: nil,
        postureConfiguration: .default,
        isPaused: false,
        reminderCooldown: 10 * 60,
        playAlertSound: true
    )
}

protocol SettingsStoring {
    func load() -> AppSettings
    func save(_ settings: AppSettings)
    func reset()
}

final class UserDefaultsSettingsStore: SettingsStoring {
    private struct Envelope: Codable {
        let version: Int
        let settings: AppSettings
    }

    private let defaults: UserDefaults
    private let key: String
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()

    init(defaults: UserDefaults = .standard, key: String = "appSettings.v1") {
        self.defaults = defaults
        self.key = key
    }

    func load() -> AppSettings {
        guard let data = defaults.data(forKey: key),
              let envelope = try? decoder.decode(Envelope.self, from: data),
              envelope.version == 1
        else {
            return .default
        }
        return envelope.settings
    }

    func save(_ settings: AppSettings) {
        guard let data = try? encoder.encode(Envelope(version: 1, settings: settings)) else {
            return
        }
        defaults.set(data, forKey: key)
    }

    func reset() {
        defaults.removeObject(forKey: key)
    }
}

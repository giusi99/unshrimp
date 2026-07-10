import XCTest
@testable import PostureCompanion

final class SettingsStoreTests: XCTestCase {
    private var suiteName: String!
    private var defaults: UserDefaults!

    override func setUp() {
        super.setUp()
        suiteName = "PostureCompanionTests.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suiteName)
        defaults = nil
        suiteName = nil
        super.tearDown()
    }

    func testRoundTripsSettings() {
        let store = UserDefaultsSettingsStore(defaults: defaults)
        var settings = AppSettings.default
        settings.calibration = PostureCalibration(
            uprightPitchDegrees: 8,
            slouchedPitchDegrees: -12,
            uprightRollDegrees: 24,
            sideLeanRollDegrees: -4,
            createdAt: Date(timeIntervalSince1970: 10)
        )
        settings.postureConfiguration.alertDelay = 7
        settings.reminderCooldown = 60
        settings.isPaused = true
        settings.playAlertSound = false

        store.save(settings)

        XCTAssertEqual(store.load(), settings)
        XCTAssertTrue(try XCTUnwrap(store.load().calibration).supportsRoll)
    }

    func testLegacySettingsWithoutAlertSoundPreserveValuesAndEnableSound() throws {
        struct LegacySettings: Codable {
            var calibration: PostureCalibration?
            var postureConfiguration: PostureConfiguration
            var isPaused: Bool
            var reminderCooldown: TimeInterval
        }
        struct LegacyEnvelope: Codable {
            let version: Int
            let settings: LegacySettings
        }

        var configuration = PostureConfiguration.default
        configuration.alertDelay = 27
        let calibration = PostureCalibration(
            uprightPitchDegrees: 9,
            slouchedPitchDegrees: -7,
            createdAt: Date(timeIntervalSince1970: 20)
        )
        let legacy = LegacyEnvelope(
            version: 1,
            settings: LegacySettings(
                calibration: calibration,
                postureConfiguration: configuration,
                isPaused: true,
                reminderCooldown: 180
            )
        )
        defaults.set(try JSONEncoder().encode(legacy), forKey: "appSettings.v1")

        let loaded = UserDefaultsSettingsStore(defaults: defaults).load()

        XCTAssertEqual(loaded.calibration, calibration)
        XCTAssertFalse(try XCTUnwrap(loaded.calibration).supportsRoll)
        XCTAssertEqual(try XCTUnwrap(loaded.calibration).schemaVersion, 1)
        XCTAssertEqual(loaded.postureConfiguration.alertDelay, 27)
        XCTAssertTrue(loaded.isPaused)
        XCTAssertEqual(loaded.reminderCooldown, 180)
        XCTAssertTrue(loaded.playAlertSound)
    }

    func testMalformedRollFieldsDoNotEnableRollDetection() throws {
        let payload = """
        {
          "version": 1,
          "settings": {
            "calibration": {
              "schemaVersion": 2,
              "uprightPitchDegrees": 9,
              "slouchedPitchDegrees": -7,
              "uprightRollDegrees": 24,
              "sideLeanRollDegrees": 27,
              "createdAt": 20
            },
            "postureConfiguration": {
              "smoothingTimeConstant": 0.35,
              "poorEntryFraction": 0.55,
              "recoveryFraction": 0.35,
              "alertDelay": 15,
              "recoveryDuration": 1.5,
              "staleSampleTimeout": 2,
              "reconnectStabilizationDuration": 1
            },
            "isPaused": false,
            "reminderCooldown": 600,
            "playAlertSound": true
          }
        }
        """
        defaults.set(Data(payload.utf8), forKey: "appSettings.v1")

        let calibration = try XCTUnwrap(UserDefaultsSettingsStore(defaults: defaults).load().calibration)

        XCTAssertEqual(calibration.schemaVersion, 2)
        XCTAssertEqual(calibration.sideSeparationDegrees, 3)
        XCTAssertFalse(calibration.supportsRoll)
    }

    func testLegacySettingsRelaunchPreservesAllValuesWithPitchOnlyCalibration() throws {
        var settings = AppSettings.default
        settings.calibration = PostureCalibration(
            uprightPitchDegrees: 8,
            slouchedPitchDegrees: -12,
            createdAt: Date(timeIntervalSince1970: 10)
        )
        settings.postureConfiguration.poorEntryFraction = 0.7
        settings.postureConfiguration.recoveryFraction = 0.5
        settings.postureConfiguration.alertDelay = 33
        settings.postureConfiguration.recoveryDuration = 2.5
        settings.isPaused = true
        settings.reminderCooldown = 420
        settings.playAlertSound = false

        let store = UserDefaultsSettingsStore(defaults: defaults)
        store.save(settings)
        let loaded = store.load()

        XCTAssertEqual(loaded, settings)
        XCTAssertFalse(try XCTUnwrap(loaded.calibration).supportsRoll)
    }

    func testInvalidOrUnknownDataUsesDefaults() {
        let store = UserDefaultsSettingsStore(defaults: defaults)
        defaults.set(Data("not json".utf8), forKey: "appSettings.v1")
        XCTAssertEqual(store.load(), .default)
    }

    func testResetRemovesSettings() {
        let store = UserDefaultsSettingsStore(defaults: defaults)
        var settings = AppSettings.default
        settings.isPaused = true
        store.save(settings)

        store.reset()

        XCTAssertEqual(store.load(), .default)
    }
}

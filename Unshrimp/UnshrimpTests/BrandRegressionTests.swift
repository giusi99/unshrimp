import XCTest
@testable import Unshrimp

/// Confirms the distributable product keeps its release identity and settings
/// schema. These unit tests run hosted inside the built `unshrimp.app`.
final class BrandRegressionTests: XCTestCase {
    func testBundleIdentifierMatchesReleaseIdentity() {
        XCTAssertEqual(Bundle.main.bundleIdentifier, "com.unshrimp.app")
    }

    func testDisplayNameIsRebrandedToUnshrimp() {
        let displayName = Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String
        XCTAssertEqual(displayName, Brand.displayName)
    }

    func testBundledAlertSoundIsPresent() {
        XCTAssertNotNil(
            Bundle.main.url(forResource: "warning-notification-sound", withExtension: "mp3")
        )
    }

    func testSettingsSchemaKeyAndVersionSurviveRebrand() {
        let suiteName = "BrandRegressionTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let store = UserDefaultsSettingsStore(defaults: defaults)
        var settings = AppSettings.default
        settings.calibration = PostureCalibration(
            uprightPitchDegrees: 4,
            slouchedPitchDegrees: -20,
            createdAt: Date(timeIntervalSince1970: 100)
        )
        settings.isPaused = true
        settings.reminderCooldown = 12 * 60
        store.save(settings)

        XCTAssertNotNil(
            defaults.data(forKey: "appSettings.v1"),
            "Rebranding must preserve the appSettings.v1 key so existing installs load without migration."
        )
        XCTAssertEqual(store.load(), settings)
    }
}

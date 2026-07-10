import Foundation

/// Single source for the user-facing product name. Internal Xcode target,
/// module, bundle identifier, and preferences key intentionally stay
/// `PostureCompanion` / `app.unshrimp.PostureCompanion` so the rebrand never
/// resets permissions, calibration, or settings.
enum Brand {
    static let displayName = "unshrimp"
}

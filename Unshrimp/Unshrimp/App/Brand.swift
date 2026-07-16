import Foundation

/// Single source for the user-facing product name. The Xcode target and Swift
/// module use `Unshrimp`, while the distributable product is `unshrimp.app`
/// with the stable bundle identifier `com.unshrimp.app`.
enum Brand {
    static let displayName = "unshrimp"
}

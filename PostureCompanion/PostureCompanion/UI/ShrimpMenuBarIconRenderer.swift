import AppKit

/// Loads the source-owned `ShrimpMenuBarIcon.svg` artwork bundled with the
/// app and tints it per posture state, caching one non-template `NSImage`
/// per state.
///
/// `NSImage(size:flipped:drawingHandler:)` re-invokes the drawing handler at
/// whatever destination rect it is asked to fill, so the same cached image
/// stays crisp both as the tiny menu-bar label and when shown larger inside
/// the opened menu.
enum ShrimpMenuBarIconRenderer {
    private static let canvasSize = NSSize(width: 18, height: 18)
    private static let artworkInset: CGFloat = 1.0
    private static var cache: [PostureIndicator: NSImage] = [:]

    private static let silhouette: NSImage? = {
        guard let url = Bundle.main.url(forResource: "ShrimpMenuBarIcon", withExtension: "svg") else {
            assertionFailure("ShrimpMenuBarIcon.svg is missing from the app bundle.")
            return nil
        }
        return NSImage(contentsOf: url)
    }()

    static func image(for indicator: PostureIndicator) -> NSImage {
        if let cached = cache[indicator] {
            return cached
        }
        let image = render(indicator)
        cache[indicator] = image
        return image
    }

    static func accessibilityDescription(for indicator: PostureIndicator) -> String {
        switch indicator {
        case .neutral: "\(Brand.displayName) posture unavailable"
        case .green: "\(Brand.displayName) posture good"
        case .yellow: "\(Brand.displayName) posture drifting"
        case .red: "\(Brand.displayName) posture poor"
        }
    }

    private static func color(for indicator: PostureIndicator) -> NSColor {
        switch indicator {
        case .neutral: .secondaryLabelColor
        case .green: .systemGreen
        case .yellow: .systemYellow
        case .red: .systemRed
        }
    }

    private static func render(_ indicator: PostureIndicator) -> NSImage {
        let color = color(for: indicator)
        let image = NSImage(size: canvasSize, flipped: false) { rect in
            let drawRect = rect.insetBy(dx: artworkInset, dy: artworkInset)
            guard let silhouette else {
                color.setFill()
                NSBezierPath(ovalIn: drawRect).fill()
                return true
            }
            // Draw the vector artwork at the requested resolution, then
            // recolor in place with sourceAtop: this replaces color only
            // where the silhouette already drew alpha, so the transparent
            // background around the shrimp is preserved.
            silhouette.draw(in: drawRect, from: .zero, operation: .sourceOver, fraction: 1.0)
            color.setFill()
            rect.fill(using: .sourceAtop)
            return true
        }
        image.isTemplate = false
        image.accessibilityDescription = accessibilityDescription(for: indicator)
        return image
    }
}

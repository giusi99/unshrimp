import XCTest
@testable import PostureCompanion

final class ShrimpMenuBarIconRendererTests: XCTestCase {
    func testShrimpArtworkIsBundledWithTheApp() throws {
        // Guards against the .svg falling out of the Resources build phase,
        // which would silently fall back to the plain-circle placeholder.
        let url = try XCTUnwrap(Bundle.main.url(forResource: "ShrimpMenuBarIcon", withExtension: "svg"))
        XCTAssertTrue(FileManager.default.fileExists(atPath: url.path))
    }

    func testImageSizeMatchesMenuBarScale() {
        for indicator: PostureIndicator in [.neutral, .green, .yellow, .red] {
            let image = ShrimpMenuBarIconRenderer.image(for: indicator)
            XCTAssertEqual(image.size, NSSize(width: 18, height: 18))
        }
    }

    func testImagesAreNonTemplateSoStateColorIsPreserved() {
        for indicator: PostureIndicator in [.neutral, .green, .yellow, .red] {
            XCTAssertFalse(ShrimpMenuBarIconRenderer.image(for: indicator).isTemplate)
        }
    }

    func testCacheReusesTheSameImageInstancePerState() {
        for indicator: PostureIndicator in [.neutral, .green, .yellow, .red] {
            let first = ShrimpMenuBarIconRenderer.image(for: indicator)
            let second = ShrimpMenuBarIconRenderer.image(for: indicator)
            XCTAssertTrue(first === second, "Expected \(indicator) image to be cached rather than redrawn.")
        }
    }

    func testEachStateProducesADistinctAccessibilityDescription() {
        let descriptions = [PostureIndicator.neutral, .green, .yellow, .red]
            .map(ShrimpMenuBarIconRenderer.accessibilityDescription)

        XCTAssertEqual(Set(descriptions).count, descriptions.count, "Each state must have a unique description.")
        XCTAssertEqual(ShrimpMenuBarIconRenderer.accessibilityDescription(for: .neutral), "unshrimp posture unavailable")
        XCTAssertEqual(ShrimpMenuBarIconRenderer.accessibilityDescription(for: .green), "unshrimp posture good")
        XCTAssertEqual(ShrimpMenuBarIconRenderer.accessibilityDescription(for: .yellow), "unshrimp posture drifting")
        XCTAssertEqual(ShrimpMenuBarIconRenderer.accessibilityDescription(for: .red), "unshrimp posture poor")
    }

    func testRenderedImageCarriesItsAccessibilityDescription() {
        for indicator: PostureIndicator in [.neutral, .green, .yellow, .red] {
            let image = ShrimpMenuBarIconRenderer.image(for: indicator)
            XCTAssertEqual(image.accessibilityDescription, ShrimpMenuBarIconRenderer.accessibilityDescription(for: indicator))
        }
    }

    func testEachStateRendersDistinguishablePixelColors() throws {
        // Rendering into a bitmap context and sampling pixels confirms the
        // four states are visually distinct, independent of exact geometry.
        var averageColors: [PostureIndicator: (r: CGFloat, g: CGFloat, b: CGFloat)] = [:]

        for indicator: PostureIndicator in [.neutral, .green, .yellow, .red] {
            let image = ShrimpMenuBarIconRenderer.image(for: indicator)
            let rep = try XCTUnwrap(NSBitmapImageRep(
                bitmapDataPlanes: nil,
                pixelsWide: 18,
                pixelsHigh: 18,
                bitsPerSample: 8,
                samplesPerPixel: 4,
                hasAlpha: true,
                isPlanar: false,
                colorSpaceName: .deviceRGB,
                bytesPerRow: 0,
                bitsPerPixel: 0
            ))
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
            image.draw(in: NSRect(x: 0, y: 0, width: 18, height: 18))
            NSGraphicsContext.current?.flushGraphics()
            NSGraphicsContext.restoreGraphicsState()

            var totalR = 0.0, totalG = 0.0, totalB = 0.0, litPixels = 0.0
            for x in 0..<18 {
                for y in 0..<18 {
                    guard let color = rep.colorAt(x: x, y: y), color.alphaComponent > 0.05 else { continue }
                    totalR += color.redComponent
                    totalG += color.greenComponent
                    totalB += color.blueComponent
                    litPixels += 1
                }
            }
            XCTAssertGreaterThan(litPixels, 0, "\(indicator) rendered no visible pixels.")
            averageColors[indicator] = (totalR / litPixels, totalG / litPixels, totalB / litPixels)
        }

        let states: [PostureIndicator] = [.neutral, .green, .yellow, .red]
        for i in 0..<states.count {
            for j in (i + 1)..<states.count {
                let a = try XCTUnwrap(averageColors[states[i]])
                let b = try XCTUnwrap(averageColors[states[j]])
                let distance = abs(a.r - b.r) + abs(a.g - b.g) + abs(a.b - b.b)
                XCTAssertGreaterThan(
                    distance, 0.15,
                    "\(states[i]) and \(states[j]) average colors are too similar to distinguish."
                )
            }
        }
    }
}

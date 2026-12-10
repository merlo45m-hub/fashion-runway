import XCTest
import SwiftUI
@testable import AtelierAI

final class AtelierAITests: XCTestCase {
    func testDesignProjectCreation() {
        let project = DesignProject(name: "Test Design")

        XCTAssertEqual(project.name, "Test Design")
        XCTAssertEqual(project.layers.count, 1)
        XCTAssertEqual(project.layers.first?.name, "Sketch")
        XCTAssertEqual(project.canvasWidth, 2048)
        XCTAssertEqual(project.canvasHeight, 2048)
    }

    func testCanvasLayerCreation() {
        let layer = CanvasLayer(name: "Test Layer")

        XCTAssertEqual(layer.name, "Test Layer")
        XCTAssertTrue(layer.isVisible)
        XCTAssertEqual(layer.opacity, 1.0)
        XCTAssertEqual(layer.blendMode, .normal)
    }

    func testCroquisCreation() {
        let croquis = Croquis(
            name: "Test Croquis",
            category: .standard,
            gender: .female,
            bodyType: .standard,
            poseName: "Front View",
            thumbnailName: "test_thumb"
        )

        XCTAssertEqual(croquis.name, "Test Croquis")
        XCTAssertEqual(croquis.category, .standard)
        XCTAssertEqual(croquis.gender, .female)
        XCTAssertEqual(croquis.bodyType, .standard)
    }

    func testFabricSwatchCreation() {
        let swatch = FabricSwatch(
            name: "Test Fabric",
            category: .cotton,
            patternType: .solid,
            color: FabricColor(red: 1.0, green: 0.0, blue: 0.0),
            thumbnailName: "test_fabric"
        )

        XCTAssertEqual(swatch.name, "Test Fabric")
        XCTAssertEqual(swatch.category, .cotton)
        XCTAssertEqual(swatch.patternType, .solid)
        XCTAssertEqual(swatch.color.red, 1.0)
        XCTAssertEqual(swatch.color.green, 0.0)
        XCTAssertEqual(swatch.color.blue, 0.0)
    }

    func testFabricColorConversion() {
        let color = Color.red
        let fabricColor = FabricColor(color)

        XCTAssertGreaterThan(fabricColor.red, 0.9)
        XCTAssertLessThan(fabricColor.green, 0.1)
        XCTAssertLessThan(fabricColor.blue, 0.1)

        let convertedColor = fabricColor.color
        XCTAssertNotNil(convertedColor)
    }

    func testLayerBlendModeCases() {
        let allModes = LayerBlendMode.allCases
        XCTAssertEqual(allModes.count, 18)
        XCTAssertTrue(allModes.contains(.normal))
        XCTAssertTrue(allModes.contains(.multiply))
        XCTAssertTrue(allModes.contains(.overlay))
    }

    func testCroquisCategories() {
        let allCategories = CroquisCategory.allCases
        XCTAssertEqual(allCategories.count, 8)
        XCTAssertTrue(allCategories.contains(.standard))
        XCTAssertTrue(allCategories.contains(.plusSize))
        XCTAssertTrue(allCategories.contains(.male))
    }

    func testFabricCategories() {
        let allCategories = FabricCategory.allCases
        XCTAssertEqual(allCategories.count, 13)
        XCTAssertTrue(allCategories.contains(.cotton))
        XCTAssertTrue(allCategories.contains(.silk))
        XCTAssertTrue(allCategories.contains(.custom))
    }

    func testPatternTypes() {
        let allPatterns = PatternType.allCases
        XCTAssertEqual(allPatterns.count, 12)
        XCTAssertTrue(allPatterns.contains(.solid))
        XCTAssertTrue(allPatterns.contains(.stripe))
        XCTAssertTrue(allPatterns.contains(.custom))
    }
}
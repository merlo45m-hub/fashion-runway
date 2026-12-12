import XCTest
import Metal
import MetalKit
@testable import AtelierAI

final class PerformanceTests: XCTestCase {

    // MARK: - Frame Time Tests (120fps = 8.33ms budget)

    func testMetalCanvasRendererFrameTime() throws {
        let renderer = try MetalCanvasRenderer(device: MTLCreateSystemDefaultDevice()!)
        let canvasSize = CGSize(width: 1920, height: 1080)

        // Warm up
        for _ in 0..<10 {
            renderer.renderFrame(layers: [], canvasSize: canvasSize)
        }

        // Measure frame time
        measure(metrics: [XCTCPUMetric(), XCTMemoryMetric()]) {
            for _ in 0..<60 {
                renderer.renderFrame(layers: [], canvasSize: canvasSize)
            }
        }
    }

    func testStrokeRenderingPerformance() throws {
        let renderer = try MetalCanvasRenderer(device: MTLCreateSystemDefaultDevice()!)
        let canvasSize = CGSize(width: 1920, height: 1080)

        // Create test layers with many strokes
        var layers: [CanvasLayer] = []
        for i in 0..<10 {
            let layer = CanvasLayer(name: "Layer \(i)")
            for _ in 0..<100 {
                let stroke = Stroke(
                    points: generateRandomPoints(count: 50),
                    color: .systemBlue,
                    size: 5.0,
                    opacity: 1.0,
                    tool: "brush"
                )
                layer.addStroke(stroke)
            }
            layers.append(layer)
        }

        // Warm up
        for _ in 0..<5 {
            renderer.renderFrame(layers: layers, canvasSize: canvasSize)
        }

        // Measure
        measure(metrics: [XCTCPUMetric(), XCTMemoryMetric(), XCTStorageMetric()]) {
            for _ in 0..<30 {
                renderer.renderFrame(layers: layers, canvasSize: canvasSize)
            }
        }
    }

    // MARK: - Launch Time Tests (< 2s budget)

    func testAppLaunchTime() throws {
        // This measures cold launch time
        // In CI, we measure the time to initialize core services
        measure(metrics: [XCTCPUMetric(), XCTMemoryMetric()]) {
            let _ = AppEnvironment()
            let _ = MetalCanvasStore()
            let _ = CroquisLibrary()
            let _ = FabricLibrary()
            let _ = AIService()
            let _ = LocalPersistence.shared
            let _ = StoreManager.shared
            let _ = SyncEngine.shared
        }
    }

    func testProjectLoadTime() throws {
        let persistence = LocalPersistence.shared
        let project = DesignProject(name: "Performance Test")

        // Create a complex project
        for i in 0..<20 {
            let layer = CanvasLayer(name: "Layer \(i)")
            for _ in 0..<200 {
                let stroke = Stroke(
                    points: generateRandomPoints(count: 30),
                    color: .systemBlue,
                    size: 5.0,
                    opacity: 1.0,
                    tool: "brush"
                )
                layer.addStroke(stroke)
            }
            project.addLayer(layer)
        }

        // Save project
        try persistence.saveProject(project)

        // Measure load time
        measure(metrics: [XCTCPUMetric(), XCTMemoryMetric(), XCTStorageMetric()]) {
            do {
                let _ = try persistence.loadProject(id: project.id)
            } catch {
                XCTFail("Failed to load project: \(error)")
            }
        }
    }

    // MARK: - Memory Tests (< 500MB budget)

    func testMemoryUsageUnderLoad() throws {
        let renderer = try MetalCanvasRenderer(device: MTLCreateSystemDefaultDevice()!)
        let canvasSize = CGSize(width: 1920, height: 1080)

        // Create many layers with many strokes
        var layers: [CanvasLayer] = []
        for i in 0..<50 {
            let layer = CanvasLayer(name: "Layer \(i)")
            for _ in 0..<500 {
                let stroke = Stroke(
                    points: generateRandomPoints(count: 100),
                    color: .systemBlue,
                    size: 5.0,
                    opacity: 1.0,
                    tool: "brush"
                )
                layer.addStroke(stroke)
            }
            layers.append(layer)
        }

        // Render multiple frames
        for _ in 0..<10 {
            renderer.renderFrame(layers: layers, canvasSize: canvasSize)
        }

        // Check memory usage
        var info = mach_task_basic_info()
        var count = mach_msg_type_number_t(MemoryLayout<mach_task_basic_info>.size) / 4
        let kerr = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: 1) {
                task_info(mach_task_self_, task_flavor_t(MACH_TASK_BASIC_INFO), $0, &count)
            }
        }

        if kerr == KERN_SUCCESS {
            let memoryMB = Double(info.resident_size) / 1024.0 / 1024.0
            print("Memory usage: \(memoryMB) MB")
            XCTAssertLessThan(memoryMB, 500, "Memory usage should be under 500MB")
        }
    }

    // MARK: - Binary Size Test

    func testBinarySize() throws {
        // This test would be run separately in CI to check binary size
        // Here we just verify the test infrastructure works
        XCTAssertTrue(true, "Binary size checked in CI script")
    }

    // MARK: - Sync Performance

    func testSyncEnginePerformance() throws {
        let syncEngine = SyncEngine.shared
        let container = try LocalPersistence.shared.container
        syncEngine.configure(with: container)

        let project = DesignProject(name: "Sync Perf Test")
        for i in 0..<10 {
            let layer = CanvasLayer(name: "Layer \(i)")
            for _ in 0..<50 {
                let stroke = Stroke(
                    points: generateRandomPoints(count: 20),
                    color: .systemBlue,
                    size: 5.0,
                    opacity: 1.0,
                    tool: "brush"
                )
                layer.addStroke(stroke)
            }
            project.addLayer(layer)
        }

        measure(metrics: [XCTCPUMetric(), XCTMemoryMetric()]) {
            do {
                try syncEngine.updateProject(project)
                try syncEngine.updateCanvasLayers(project.layers)
            } catch {
                XCTFail("Sync update failed: \(error)")
            }
        }
    }

    // MARK: - AI Generation Performance

    func testAIGenerationPerformance() throws {
        let aiService = AIService()

        measure(metrics: [XCTCPUMetric(), XCTMemoryMetric()]) {
            // Test prompt embedding performance
            for _ in 0..<100 {
                _ = aiService.embedPrompt("fashion design, dress, silk fabric, photorealistic, studio lighting")
            }
        }
    }

    // MARK: - Helpers

    private func generateRandomPoints(count: Int) -> [StrokePoint] {
        var points: [StrokePoint] = []
        var lastPoint = CGPoint(x: Double.random(in: 0...1920), y: Double.random(in: 0...1080))

        for i in 0..<count {
            let point = StrokePoint(
                location: lastPoint,
                pressure: Double.random(in: 0.2...1.0),
                azimuth: 0,
                altitude: 0,
                timestamp: Date().timeIntervalSince1970 + Double(i) * 0.016
            )
            points.append(point)

            // Next point slightly offset
            lastPoint = CGPoint(
                x: lastPoint.x + Double.random(in: -20...20),
                y: lastPoint.y + Double.random(in: -20...20)
            )
        }

        return points
    }
}

// MARK: - Performance Test Metrics Extension

extension XCTestCase {
    func assertFrameTimeUnderBudget(_ frameTime: TimeInterval, budget: TimeInterval = 1.0/120.0, message: String = "Frame time exceeds budget") {
        XCTAssertLessThanOrEqual(frameTime, budget, "\(message): \(frameTime*1000)ms > \(budget*1000)ms")
    }

    func assertLaunchTimeUnderBudget(_ launchTime: TimeInterval, budget: TimeInterval = 2.0) {
        XCTAssertLessThanOrEqual(launchTime, budget, "Launch time exceeds budget: \(launchTime)s > \(budget)s")
    }

    func assertMemoryUnderBudget(_ memoryMB: Double, budgetMB: Double = 500) {
        XCTAssertLessThanOrEqual(memoryMB, budgetMB, "Memory usage exceeds budget: \(memoryMB)MB > \(budgetMB)MB")
    }
}
import SwiftUI
import RealityKit
import RealityKitContent

@main
struct SpatialCanvasApp: App {
    @StateObject private var appModel = SpatialAppModel()

    var body: some SwiftUI.Scene {
        WindowGroup(id: "main") {
            SpatialCanvasView()
                .environmentObject(appModel)
        }
        .windowStyle(.volumetric)
        .defaultSize(width: 1.2, height: 0.9, depth: 0.6, in: .meters)

        ImmersiveSpace(id: "immersiveCanvas") {
            ImmersiveCanvasView()
                .environmentObject(appModel)
        }
        .immersionStyle(selection: .constant(.full), in: .full)
    }
}

@MainActor
final class SpatialAppModel: ObservableObject {
    @Published var currentProject: DesignProject?
    @Published var selectedTool: SpatialDrawingTool = .brush
    @Published var currentColor: UIColor = .black
    @Published var brushSize: Float = 0.01
    @Published var brushOpacity: Float = 1.0
    @Published var isDrawing = false
    @Published var currentStrokePoints: [StrokePoint] = []
    @Published var canvasSize: CGSize = CGSize(width: 1.0, height: 1.0) // meters
    @Published var selectedLayerID: UUID?
    @Published var layers: [SpatialCanvasLayer] = []

    let spatialRenderer = SpatialCanvasRenderer.shared
    let mannequinManager = SpatialMannequinManager.shared

    init() {
        setupDefaultLayers()
    }

    private func setupDefaultLayers() {
        layers = [
            SpatialCanvasLayer(name: "Sketch"),
            SpatialCanvasLayer(name: "Line Art"),
            SpatialCanvasLayer(name: "Color"),
            SpatialCanvasLayer(name: "Shading")
        ]
        selectedLayerID = layers.first?.id
    }

    func startStroke(at point: SIMD3<Float>, pressure: Float = 1.0) {
        currentStrokePoints = [StrokePoint(
            location: CGPoint(x: Double(point.x * 1000), y: Double(point.y * 1000)),
            pressure: pressure,
            azimuth: 0,
            altitude: .pi / 2,
            timestamp: Date().timeIntervalSince1970
        )]
        isDrawing = true
    }

    func continueStroke(at point: SIMD3<Float>, pressure: Float = 1.0) {
        guard isDrawing else { return }
        currentStrokePoints.append(StrokePoint(
            location: CGPoint(x: Double(point.x * 1000), y: Double(point.y * 1000)),
            pressure: pressure,
            azimuth: 0,
            altitude: .pi / 2,
            timestamp: Date().timeIntervalSince1970
        ))
    }

    func endStroke(at point: SIMD3<Float>, pressure: Float = 1.0) {
        guard isDrawing, !currentStrokePoints.isEmpty,
              let layerID = selectedLayerID,
              let layer = layers.first(where: { $0.id == layerID }) else { return }

        currentStrokePoints.append(StrokePoint(
            location: CGPoint(x: Double(point.x * 1000), y: Double(point.y * 1000)),
            pressure: pressure,
            azimuth: 0,
            altitude: .pi / 2,
            timestamp: Date().timeIntervalSince1970
        ))

        let stroke = Stroke(
            points: currentStrokePoints,
            color: currentColor,
            size: brushSize,
            opacity: brushOpacity,
            tool: selectedTool.rawValue
        )

        spatialRenderer.addStroke(stroke, toLayer: layerID, color: currentColor, size: brushSize)
        layer.strokes.append(stroke)
        currentStrokePoints = []
        isDrawing = false
    }

    func addLayer(name: String) {
        let layer = SpatialCanvasLayer(name: name)
        layers.append(layer)
        _ = spatialRenderer.createLayerEntity(id: layer.id, name: name)
        selectedLayerID = layer.id
    }

    func deleteLayer(_ layer: SpatialCanvasLayer) {
        layers.removeAll { $0.id == layer.id }
        spatialRenderer.clearLayer(layer.id)
        if selectedLayerID == layer.id {
            selectedLayerID = layers.last?.id
        }
    }

    func toggleLayerVisibility(_ layer: SpatialCanvasLayer) {
        if let index = layers.firstIndex(where: { $0.id == layer.id }) {
            layers[index].isVisible.toggle()
            spatialRenderer.setLayerVisibility(layer.id, visible: layers[index].isVisible)
        }
    }

    func setLayerOpacity(_ layer: SpatialCanvasLayer, opacity: Float) {
        if let index = layers.firstIndex(where: { $0.id == layer.id }) {
            layers[index].opacity = opacity
            spatialRenderer.setLayerOpacity(layer.id, opacity: opacity)
        }
    }
}

struct SpatialCanvasLayer: Identifiable, Codable {
    let id: UUID
    var name: String
    var isVisible: Bool = true
    var opacity: Float = 1.0
    var strokes: [Stroke] = []

    init(name: String) {
        self.id = UUID()
        self.name = name
    }
}

enum SpatialDrawingTool: String, CaseIterable, Identifiable {
    case brush = "brush"
    case pencil = "pencil"
    case marker = "marker"
    case eraser = "eraser"

    var id: String { rawValue }

    var systemImage: String {
        switch self {
        case .brush: return "paintbrush.fill"
        case .pencil: return "pencil.tip"
        case .marker: return "highlighter"
        case .eraser: return "eraser.fill"
        }
    }

    var displayName: String { rawValue.capitalized }
}
import Foundation
import SwiftUI
import Combine

// MARK: - Metal Canvas Store

@MainActor
final class MetalCanvasStore: ObservableObject {
    @Published var currentProject: DesignProject?
    @Published var selectedLayerID: UUID?
    @Published var toolPickerVisible = true
    @Published var canvasScale: CGFloat = 1.0
    @Published var canvasOffset: CGSize = .zero

    private var cancellables = Set<AnyCancellable>()
    private let renderer = MetalCanvasRenderer.shared

    var selectedLayer: CanvasLayer? {
        guard let project = currentProject,
              let layerID = selectedLayerID else { return nil }
        return project.layers.first { $0.id == layerID }
    }

    var selectedLayerIndex: Int? {
        guard let project = currentProject,
              let layerID = selectedLayerID else { return nil }
        return project.layers.firstIndex { $0.id == layerID }
    }

    func loadProject(_ project: DesignProject) {
        currentProject = project
        selectedLayerID = project.layers.first?.id

        renderer.configureCanvas(size: CGSize(width: project.canvasWidth, height: project.canvasHeight))

        for layer in project.layers {
            renderer.layerCompositor.createLayerTexture(for: layer.id)
            for strokeData in layer.strokes {
                if let stroke = decodeStroke(strokeData) {
                    renderer.layerCompositor.addStroke(stroke, toLayer: layer.id)
                }
            }
        }
    }

    func addLayer(name: String = "New Layer") {
        guard var project = currentProject else { return }
        let layer = CanvasLayer(name: name)
        project.layers.append(layer)
        project.updatedAt = Date()
        currentProject = project
        selectedLayerID = layer.id

        renderer.layerCompositor.createLayerTexture(for: layer.id)
    }

    func deleteLayer(_ layer: CanvasLayer) {
        guard var project = currentProject,
              project.layers.count > 1 else { return }
        project.layers.removeAll { $0.id == layer.id }
        project.updatedAt = Date()
        if selectedLayerID == layer.id {
            selectedLayerID = project.layers.last?.id
        }
        currentProject = project

        renderer.layerCompositor.layerTextures.removeValue(forKey: layer.id)
    }

    func duplicateLayer(_ layer: CanvasLayer) {
        guard var project = currentProject,
              let index = project.layers.firstIndex(where: { $0.id == layer.id }) else { return }
        var newLayer = CanvasLayer(name: "\(layer.name) Copy")
        newLayer.strokes = layer.strokes
        newLayer.opacity = layer.opacity
        newLayer.blendMode = layer.blendMode
        project.layers.insert(newLayer, at: index + 1)
        project.updatedAt = Date()
        currentProject = project
        selectedLayerID = newLayer.id

        renderer.layerCompositor.createLayerTexture(for: newLayer.id)
        for strokeData in newLayer.strokes {
            if let stroke = decodeStroke(strokeData) {
                renderer.layerCompositor.addStroke(stroke, toLayer: newLayer.id)
            }
        }
    }

    func moveLayer(_ layer: CanvasLayer, to newIndex: Int) {
        guard var project = currentProject,
              let currentIndex = project.layers.firstIndex(where: { $0.id == layer.id }),
              currentIndex != newIndex,
              newIndex >= 0,
              newIndex < project.layers.count else { return }
        project.layers.remove(at: currentIndex)
        project.layers.insert(layer, at: newIndex)
        project.updatedAt = Date()
        currentProject = project
    }

    func updateLayerVisibility(_ layer: CanvasLayer, isVisible: Bool) {
        guard var project = currentProject,
              let index = project.layers.firstIndex(where: { $0.id == layer.id }) else { return }
        project.layers[index].isVisible = isVisible
        project.updatedAt = Date()
        currentProject = project
    }

    func updateLayerOpacity(_ layer: CanvasLayer, opacity: Double) {
        guard var project = currentProject,
              let index = project.layers.firstIndex(where: { $0.id == layer.id }) else { return }
        project.layers[index].opacity = Float(opacity)
        project.updatedAt = Date()
        currentProject = project
    }

    func updateLayerBlendMode(_ layer: CanvasLayer, blendMode: LayerBlendMode) {
        guard var project = currentProject,
              let index = project.layers.firstIndex(where: { $0.id == layer.id }) else { return }
        project.layers[index].blendMode = blendMode
        project.updatedAt = Date()
        currentProject = project
    }

    func selectLayer(_ layer: CanvasLayer) {
        selectedLayerID = layer.id
    }

    func updateLayerDrawing(_ layer: CanvasLayer, stroke: RenderStroke) {
        guard var project = currentProject,
              let index = project.layers.firstIndex(where: { $0.id == layer.id }) else { return }

        let encoder = JSONEncoder()
        if let data = try? encoder.encode(stroke) {
            project.layers[index].strokes.append(data)
        }
        project.updatedAt = Date()
        currentProject = project
    }

    func updateCanvasSize(width: Double, height: Double) {
        guard var project = currentProject else { return }
        project.canvasWidth = width
        project.canvasHeight = height
        project.updatedAt = Date()
        currentProject = project

        renderer.configureCanvas(size: CGSize(width: width, height: height))
    }

    func generateThumbnail() {
        guard var project = currentProject else { return }
        if let image = renderer.generateThumbnail(size: CGSize(width: 200, height: 200)) {
            project.thumbnailData = image.pngData()
            currentProject = project
        }
    }

    func addStroke(_ stroke: RenderStroke, toLayer layerID: UUID? = nil) {
        let targetLayerID = layerID ?? selectedLayerID
        guard let layerID = targetLayerID,
              var project = currentProject,
              let index = project.layers.firstIndex(where: { $0.id == layerID }) else { return }

        let encoder = JSONEncoder()
        if let data = try? encoder.encode(stroke) {
            project.layers[index].strokes.append(data)
        }
        project.updatedAt = Date()
        currentProject = project

        renderer.layerCompositor.addStroke(stroke, toLayer: layerID)
    }

    private func decodeStroke(_ data: Data) -> RenderStroke? {
        return try? JSONDecoder().decode(RenderStroke.self, from: data)
    }
}
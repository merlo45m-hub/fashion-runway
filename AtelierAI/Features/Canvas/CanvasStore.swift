import Foundation
import SwiftUI
import PencilKit
import Combine

@MainActor
final class CanvasStore: ObservableObject {
    @Published var currentProject: DesignProject?
    @Published var selectedLayerID: UUID?
    @Published var toolPickerVisible = true
    @Published var canvasScale: CGFloat = 1.0
    @Published var canvasOffset: CGSize = .zero

    private var cancellables = Set<AnyCancellable>()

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
    }

    func addLayer(name: String = "New Layer") {
        guard var project = currentProject else { return }
        let layer = CanvasLayer(name: name)
        project.layers.append(layer)
        project.updatedAt = Date()
        currentProject = project
        selectedLayerID = layer.id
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
    }

    func duplicateLayer(_ layer: CanvasLayer) {
        guard var project = currentProject,
              let index = project.layers.firstIndex(where: { $0.id == layer.id }) else { return }
        var newLayer = CanvasLayer(name: "\(layer.name) Copy")
        newLayer.drawingData = layer.drawingData
        newLayer.opacity = layer.opacity
        newLayer.blendMode = layer.blendMode
        project.layers.insert(newLayer, at: index + 1)
        project.updatedAt = Date()
        currentProject = project
        selectedLayerID = newLayer.id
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
        project.layers[index].opacity = opacity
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

    func updateLayerDrawing(_ layer: CanvasLayer, drawing: PKDrawing) {
        guard var project = currentProject,
              let index = project.layers.firstIndex(where: { $0.id == layer.id }) else { return }
        project.layers[index].drawingData = drawing.dataRepresentation()
        project.updatedAt = Date()
        currentProject = project
    }

    func updateCanvasSize(width: Double, height: Double) {
        guard var project = currentProject else { return }
        project.canvasWidth = width
        project.canvasHeight = height
        project.updatedAt = Date()
        currentProject = project
    }

    func generateThumbnail(from canvasView: PKCanvasView) {
        guard var project = currentProject else { return }
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: 200, height: 200))
        let image = renderer.image { _ in
            canvasView.drawing.image(from: canvasView.bounds, scale: 1.0).draw(in: CGRect(origin: .zero, size: CGSize(width: 200, height: 200)))
        }
        project.thumbnailData = image.pngData()
        currentProject = project
    }
}
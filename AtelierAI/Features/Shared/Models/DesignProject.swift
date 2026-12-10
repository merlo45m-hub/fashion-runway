import Foundation
import PencilKit

struct DesignProject: Identifiable, Codable {
    let id: UUID
    var name: String
    var description: String
    var canvasWidth: Double
    var canvasHeight: Double
    var layers: [CanvasLayer]
    var selectedCroquisID: UUID?
    var createdAt: Date
    var updatedAt: Date
    var thumbnailData: Data?

    init(name: String) {
        self.id = UUID()
        self.name = name
        self.description = ""
        self.canvasWidth = 2048
        self.canvasHeight = 2048
        self.layers = [CanvasLayer(name: "Sketch")]
        self.selectedCroquisID = nil
        self.createdAt = Date()
        self.updatedAt = Date()
        self.thumbnailData = nil
    }
}

struct CanvasLayer: Identifiable, Codable {
    let id: UUID
    var name: String
    var isVisible: Bool
    var opacity: Double
    var drawingData: Data
    var blendMode: LayerBlendMode

    init(name: String) {
        self.id = UUID()
        self.name = name
        self.isVisible = true
        self.opacity = 1.0
        self.drawingData = Data()
        self.blendMode = .normal
    }
}

enum LayerBlendMode: String, Codable, CaseIterable {
    case normal = "normal"
    case multiply = "multiply"
    case screen = "screen"
    case overlay = "overlay"
    case softLight = "softLight"
    case hardLight = "hardLight"
    case colorDodge = "colorDodge"
    case colorBurn = "colorBurn"
    case darken = "darken"
    case lighten = "lighten"
    case difference = "difference"
    case exclusion = "exclusion"
    case hue = "hue"
    case saturation = "saturation"
    case color = "color"
    case luminosity = "luminosity"

    var displayName: String {
        rawValue.capitalized
    }
}
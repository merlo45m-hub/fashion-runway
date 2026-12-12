import Foundation
import Metal
import UIKit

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
    var settings: ProjectSettings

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
        self.settings = ProjectSettings()
    }
}

struct ProjectSettings: Codable {
    var canvasBackgroundColor: CodableColor = CodableColor(UIColor.systemBackground)
    var gridEnabled: Bool = true
    var gridSize: CGFloat = 64
    var snapToGrid: Bool = false
    var units: CanvasUnits = .metric
    var defaultExportScale: CGFloat = 1.0
    var autoSaveEnabled: Bool = true
    var autoSaveInterval: TimeInterval = 30

    enum CanvasUnits: String, Codable, CaseIterable {
        case metric = "metric"
        case imperial = "imperial"
    }
}

struct CodableColor: Codable {
    let red: Float
    let green: Float
    let blue: Float
    let alpha: Float

    init(_ color: UIColor) {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        color.getRed(&r, green: &g, blue: &b, alpha: &a)
        self.red = Float(r)
        self.green = Float(g)
        self.blue = Float(b)
        self.alpha = Float(a)
    }

    init(red: Float, green: Float, blue: Float, alpha: Float = 1.0) {
        self.red = red
        self.green = green
        self.blue = blue
        self.alpha = alpha
    }

    var uiColor: UIColor {
        UIColor(red: CGFloat(red), green: CGFloat(green), blue: CGFloat(blue), alpha: CGFloat(alpha))
    }

    static let systemBackground = CodableColor(UIColor.systemBackground)
}

struct CanvasLayer: Identifiable, Codable {
    let id: UUID
    var name: String
    var isVisible: Bool = true
    var opacity: Float = 1.0
    var blendMode: LayerBlendMode = .normal
    var strokes: [Data] = []

    var drawingData: Data { strokes.first ?? Data() }

    init(name: String) {
        self.id = UUID()
        self.name = name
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

    var metalBlendOperation: MTLBlendOperation {
        switch self {
        case .normal: return .add
        case .multiply: return .add
        case .screen: return .add
        case .overlay: return .add
        case .softLight: return .add
        case .hardLight: return .add
        case .colorDodge: return .add
        case .colorBurn: return .add
        case .darken: return .min
        case .lighten: return .max
        case .difference: return .add
        case .exclusion: return .add
        case .hue: return .add
        case .saturation: return .add
        case .color: return .add
        case .luminosity: return .add
        }
    }

    var sourceBlendFactor: MTLBlendFactor {
        switch self {
        case .normal: return .sourceAlpha
        case .multiply: return .destinationColor
        case .screen: return .oneMinusDestinationColor
        case .overlay: return .sourceAlpha
        case .softLight: return .sourceAlpha
        case .hardLight: return .sourceAlpha
        case .colorDodge: return .sourceAlpha
        case .colorBurn: return .sourceAlpha
        case .darken: return .one
        case .lighten: return .one
        case .difference: return .oneMinusDestinationColor
        case .exclusion: return .oneMinusDestinationColor
        case .hue: return .sourceAlpha
        case .saturation: return .sourceAlpha
        case .color: return .sourceAlpha
        case .luminosity: return .sourceAlpha
        }
    }

    var destinationBlendFactor: MTLBlendFactor {
        switch self {
        case .normal: return .oneMinusSourceAlpha
        case .multiply: return .oneMinusSourceAlpha
        case .screen: return .one
        case .overlay: return .oneMinusSourceAlpha
        case .softLight: return .oneMinusSourceAlpha
        case .hardLight: return .oneMinusSourceAlpha
        case .colorDodge: return .oneMinusSourceAlpha
        case .colorBurn: return .oneMinusSourceAlpha
        case .darken: return .one
        case .lighten: return .one
        case .difference: return .one
        case .exclusion: return .one
        case .hue: return .oneMinusSourceAlpha
        case .saturation: return .oneMinusSourceAlpha
        case .color: return .oneMinusSourceAlpha
        case .luminosity: return .oneMinusSourceAlpha
        }
    }

    var blendModeIndex: UInt32 {
        switch self {
        case .normal: return 0
        case .multiply: return 1
        case .screen: return 2
        case .overlay: return 3
        case .softLight: return 4
        case .hardLight: return 5
        case .colorDodge: return 6
        case .colorBurn: return 7
        case .darken: return 8
        case .lighten: return 9
        case .difference: return 10
        case .exclusion: return 11
        case .hue: return 12
        case .saturation: return 13
        case .color: return 14
        case .luminosity: return 15
        }
    }

    var cgBlendMode: CGBlendMode {
        switch self {
        case .normal: return .normal
        case .multiply: return .multiply
        case .screen: return .screen
        case .overlay: return .overlay
        case .softLight: return .softLight
        case .hardLight: return .hardLight
        case .colorDodge: return .colorDodge
        case .colorBurn: return .colorBurn
        case .darken: return .darken
        case .lighten: return .lighten
        case .difference: return .difference
        case .exclusion: return .exclusion
        case .hue: return .hue
        case .saturation: return .saturation
        case .color: return .color
        case .luminosity: return .luminosity
        }
    }
}
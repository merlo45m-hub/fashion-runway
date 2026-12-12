import Foundation
import SwiftUI
import UniformTypeIdentifiers

// MARK: - Plugin Types

public enum PluginType: String, CaseIterable, Codable, Sendable {
    case exporter = "exporter"
    case brush = "brush"
    case tool = "tool"
    case aiModel = "aiModel"
    case fabricSimulator = "fabricSimulator"
    case importer = "importer"
    case filter = "filter"
    case format = "format"
}

// MARK: - Plugin Metadata

public struct PluginMetadata: Codable, Sendable, Identifiable {
    public let id: String // Bundle identifier
    public let name: String
    public let version: String
    public let author: String
    public let description: String
    public let type: PluginType
    public let supportedPlatforms: [Platform]
    public let minimumAppVersion: String
    public let capabilities: [PluginCapability]
    public let utTypes: [String] // For importers/exporters
    public let iconName: String?
    public let license: String?

    public enum Platform: String, Codable, Sendable {
        case iOS = "iOS"
        case macOS = "macOS"
        case visionOS = "visionOS"
    }

    public enum PluginCapability: String, Codable, Sendable {
        case canvasAccess = "canvasAccess"
        case layerAccess = "layerAccess"
        case projectAccess = "projectAccess"
        case fileSystemAccess = "fileSystemAccess"
        case networkAccess = "networkAccess"
        case cameraAccess = "cameraAccess"
        case photoLibraryAccess = "photoLibraryAccess"
    }
}

// MARK: - Plugin Protocol

@MainActor
public protocol AtelierPlugin: AnyObject, Sendable {
    nonisolated static var metadata: PluginMetadata { get }

    // Called when plugin is loaded
    func activate() async throws

    // Called when plugin is unloaded
    func deactivate() async

    // Get SwiftUI view for plugin UI (if applicable)
    @ViewBuilder
    func makeUI() -> AnyView?

    // Handle custom URL scheme actions
    func handleURL(_ url: URL) async -> Bool
}

// MARK: - Exporter Plugin

@MainActor
public protocol ExporterPlugin: AtelierPlugin {
    func export(project: DesignProject, options: ExportOptions) async throws -> Data
    func supportedFormats() -> [UTType]
    func validateExport(project: DesignProject) -> ExportValidation
}

public struct ExportOptions: Codable, Sendable {
    public var format: UTType
    public var includeRenderings: Bool
    public var includeAnnotations: Bool
    public var scale: CGFloat
    public var quality: Float // 0-1

    public init(
        format: UTType,
        includeRenderings: Bool = true,
        includeAnnotations: Bool = true,
        scale: CGFloat = 1.0,
        quality: Float = 0.9
    ) {
        self.format = format
        self.includeRenderings = includeRenderings
        self.includeAnnotations = includeAnnotations
        self.scale = scale
        self.quality = quality
    }
}

public struct ExportValidation: Sendable {
    public let isValid: Bool
    public let warnings: [String]
    public let errors: [String]

    public init(isValid: Bool, warnings: [String] = [], errors: [String] = []) {
        self.isValid = isValid
        self.warnings = warnings
        self.errors = errors
    }
}

// MARK: - Brush Plugin

@MainActor
public protocol BrushPlugin: AtelierPlugin {
    func makeBrushEngine() -> BrushEngine
    func defaultSettings() -> BrushSettings
}

public protocol BrushEngine: Sendable {
    func stroke(from points: [BrushPoint], settings: BrushSettings) -> StrokePath
    func stamp(at point: BrushPoint, settings: BrushSettings) -> StrokePath
}

public struct BrushSettings: Codable, Sendable {
    public var size: Float
    public var opacity: Float
    public var flow: Float
    public var spacing: Float
    public var jitter: Float
    public var rotation: Float
    public var scatter: Float
    public var texture: String? // Texture identifier

    public init(
        size: Float = 10,
        opacity: Float = 1.0,
        flow: Float = 1.0,
        spacing: Float = 0.25,
        jitter: Float = 0.0,
        rotation: Float = 0.0,
        scatter: Float = 0.0,
        texture: String? = nil
    ) {
        self.size = size
        self.opacity = opacity
        self.flow = flow
        self.spacing = spacing
        self.jitter = jitter
        self.rotation = rotation
        self.scatter = scatter
        self.texture = texture
    }
}

public struct BrushPoint: Codable, Sendable {
    public let location: CGPoint
    public let pressure: Float
    public let azimuth: Float
    public let altitude: Float
    public let timestamp: TimeInterval

    public init(location: CGPoint, pressure: Float, azimuth: Float, altitude: Float, timestamp: TimeInterval) {
        self.location = location
        self.pressure = pressure
        self.azimuth = azimuth
        self.altitude = altitude
        self.timestamp = timestamp
    }
}

public struct StrokePath: Sendable {
    public let vertices: [StrokeVertex]
    public let indices: [UInt16]
    public let boundingBox: CGRect

    public init(vertices: [StrokeVertex], indices: [UInt16]) {
        self.vertices = vertices
        self.indices = indices
        self.boundingBox = vertices.map { $0.position }.reduce(CGRect.null) { $0.union(CGRect(origin: $1, size: .zero)) }
    }
}

public struct StrokeVertex: Codable, Sendable {
    public let position: CGPoint
    public let normal: CGVector
    public let uv: CGPoint
    public let color: Float4
    public let pressure: Float
}

public struct Float4: Codable, Sendable {
    public let x, y, z, w: Float
}

// MARK: - Tool Plugin

@MainActor
public protocol ToolPlugin: AtelierPlugin {
    func makeTool() -> CanvasTool
    func toolBarItem() -> ToolBarItem
}

public protocol CanvasTool: Sendable {
    func onTap(at point: CGPoint, context: ToolContext) async
    func onDrag(from: CGPoint, to: CGPoint, context: ToolContext) async
    func onDragEnd(at point: CGPoint, context: ToolContext) async
    func cursor() -> NSCursor?
}

public struct ToolContext: Sendable {
    public let canvasSize: CGSize
    public let zoom: Float
    public let activeLayer: UUID
    public let brushSettings: BrushSettings
    public let currentColor: Float4
}

public struct ToolBarItem: Sendable {
    public let systemImage: String
    public let label: String
    public let shortcut: String?
    public let group: String?

    public init(systemImage: String, label: String, shortcut: String? = nil, group: String? = nil) {
        self.systemImage = systemImage
        self.label = label
        self.shortcut = shortcut
        self.group = group
    }
}

// MARK: - AI Model Plugin

@MainActor
public protocol AIModelPlugin: AtelierPlugin {
    func loadModel() async throws
    func unloadModel()
    func generate(input: AIInput) async throws -> AIOutput
    func supportedTasks() -> [AITask]
}

public enum AITask: String, Codable, Sendable {
    case textToImage = "textToImage"
    case imageToImage = "imageToImage"
    case inpainting = "inpainting"
    case outpainting = "outpainting"
    case upscale = "upscale"
    case styleTransfer = "styleTransfer"
    case designSuggestion = "designSuggestion"
    case patternGeneration = "patternGeneration"
    case colorPalette = "colorPalette"
}

public struct AIInput: Codable, Sendable {
    public let task: AITask
    public let prompt: String?
    public let negativePrompt: String?
    public let image: Data? // Base64 encoded
    public let mask: Data?
    public let parameters: [String: String]
    public let seed: UInt64?
    public let steps: Int?
    public let guidanceScale: Float?
    public let width: Int?
    public let height: Int?

    public init(
        task: AITask,
        prompt: String? = nil,
        negativePrompt: String? = nil,
        image: Data? = nil,
        mask: Data? = nil,
        parameters: [String: String] = [:],
        seed: UInt64? = nil,
        steps: Int? = nil,
        guidanceScale: Float? = nil,
        width: Int? = nil,
        height: Int? = nil
    ) {
        self.task = task
        self.prompt = prompt
        self.negativePrompt = negativePrompt
        self.image = image
        self.mask = mask
        self.parameters = parameters
        self.seed = seed
        self.steps = steps
        self.guidanceScale = guidanceScale
        self.width = width
        self.height = height
    }
}

public struct AIOutput: Codable, Sendable {
    public let images: [Data] // Base64 encoded
    public let metadata: [String: String]
    public let seed: UInt64
    public let generationTime: TimeInterval

    public init(images: [Data], metadata: [String: String] = [:], seed: UInt64, generationTime: TimeInterval) {
        self.images = images
        self.metadata = metadata
        self.seed = seed
        self.generationTime = generationTime
    }
}

// MARK: - Importer Plugin

@MainActor
public protocol ImporterPlugin: AtelierPlugin {
    func canImport(url: URL) -> Bool
    func importFile(url: URL) async throws -> ImportResult
    func supportedUTTypes() -> [UTType]
}

public struct ImportResult: Sendable {
    public let project: DesignProject?
    public let layers: [ImportedLayer]?
    public let assets: [ImportedAsset]?
    public let warnings: [String]
}

public struct ImportedLayer: Codable, Sendable {
    public let name: String
    public let imageData: Data
    public let blendMode: String
    public let opacity: Float
}

public struct ImportedAsset: Codable, Sendable {
    public let name: String
    public let type: AssetType
    public let data: Data
    public let metadata: [String: String]

    public enum AssetType: String, Codable, Sendable {
        case fabric = "fabric"
        case pattern = "pattern"
        case model3D = "model3D"
        case brush = "brush"
        case colorPalette = "colorPalette"
    }
}

// MARK: - Filter Plugin

@MainActor
public protocol FilterPlugin: AtelierPlugin {
    func apply(to layer: CanvasLayer, parameters: [String: Float]) async throws -> CanvasLayer
    func availableFilters() -> [FilterDescriptor]
}

public struct FilterDescriptor: Codable, Sendable {
    public let id: String
    public let name: String
    public let description: String
    public let parameters: [FilterParameter]
    public let category: String
}

public struct FilterParameter: Codable, Sendable {
    public let id: String
    public let name: String
    public let type: ParameterType
    public let defaultValue: Float
    public let minValue: Float
    public let maxValue: Float

    public enum ParameterType: String, Codable, Sendable {
        case float = "float"
        case int = "int"
        case bool = "bool"
        case color = "color"
        case enumType = "enum"
    }
}

// MARK: - Fabric Simulator Plugin

@MainActor
public protocol FabricSimulatorPlugin: AtelierPlugin {
    func simulate(fabric: FabricProperties, pattern: ClothPattern, mannequin: MannequinBody) async throws -> SimulationResult
    func supportedFabrics() -> [FabricPreset]
}

public struct FabricProperties: Codable, Sendable {
    public let name: String
    public let weight: Float // g/m²
    public let thickness: Float // mm
    public let stretch: Float // 0-1
    public let drape: Float // 0-1
    public let friction: Float
    public let bendingStiffness: Float
    public let shearStiffness: Float
}

public struct ClothPattern: Codable, Sendable {
    public let pieces: [PatternPiece]
    public let seams: [Seam]
}

public struct PatternPiece: Codable, Sendable {
    public let id: String
    public let name: String
    public let vertices: [CGPoint]
    public let uvCoordinates: [CGPoint]
}

public struct Seam: Codable, Sendable {
    public let pieceA: String
    public let edgeA: Int
    public let pieceB: String
    public let edgeB: Int
}

public struct MannequinBody: Codable, Sendable {
    public let measurements: BodyMeasurements
    public let morphTargets: [MorphTarget]
}

public struct SimulationResult: Sendable {
    public let vertices: [SIMD3<Float>]
    public let normals: [SIMD3<Float>]
    public let uvs: [CGPoint]
    public let simulationTime: TimeInterval
}

public struct FabricPreset: Codable, Sendable, Identifiable {
    public let id: String
    public let name: String
    public let properties: FabricProperties
    public let thumbnail: Data?
}

// MARK: - Format Plugin (for tech pack formats)

@MainActor
public protocol FormatPlugin: AtelierPlugin {
    func encode(project: DesignProject) async throws -> Data
    func decode(data: Data) async throws -> DesignProject
    func supportedUTTypes() -> [UTType]
    func validate(data: Data) -> FormatValidation
}

public struct FormatValidation: Sendable {
    public let isValid: Bool
    public let errors: [String]
    public let warnings: [String]
}

// MARK: - Plugin Manager

@MainActor
public final class PluginManager: ObservableObject {
    public static let shared = PluginManager()

    @Published public private(set) var loadedPlugins: [PluginType: [AtelierPlugin]] = [:]
    @Published public private(set) var availablePlugins: [PluginMetadata] = []

    private var pluginBundles: [URL: Bundle] = [:]
    private let pluginsDirectory: URL

    private init() {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        self.pluginsDirectory = appSupport.appendingPathComponent("AtelierAI/Plugins", isDirectory: true)
        try? FileManager.default.createDirectory(at: pluginsDirectory, withIntermediateDirectories: true)
    }

    public func discoverPlugins() async {
        do {
            let urls = try FileManager.default.contentsOfDirectory(
                at: pluginsDirectory,
                includingPropertiesForKeys: [.isDirectoryKey],
                options: [.skipsHiddenFiles]
            )

            for url in urls where url.pathExtension == "atelierplugin" {
                await loadPluginMetadata(from: url)
            }
        } catch {
            print("Failed to discover plugins: \(error)")
        }
    }

    private func loadPluginMetadata(from url: URL) async {
        let metadataURL = url.appendingPathComponent("plugin.json")
        guard let data = try? Data(contentsOf: metadataURL),
              let metadata = try? JSONDecoder().decode(PluginMetadata.self, from: data) else {
            return
        }
        availablePlugins.append(metadata)
    }

    public func loadPlugin(_ metadata: PluginMetadata) async throws -> AtelierPlugin {
        // In a real implementation, this would use Swift's dynamic library loading
        // For now, return a placeholder
        throw PluginError.notImplemented
    }

    public func unloadPlugin(_ plugin: AtelierPlugin) async {
        await plugin.deactivate()
        // Remove from loaded plugins
    }

    public func getPlugins(ofType type: PluginType) -> [AtelierPlugin] {
        loadedPlugins[type] ?? []
    }

    public func getExporters() -> [ExporterPlugin] {
        getPlugins(ofType: .exporter).compactMap { $0 as? ExporterPlugin }
    }

    public func getBrushes() -> [BrushPlugin] {
        getPlugins(ofType: .brush).compactMap { $0 as? BrushPlugin }
    }

    public func getTools() -> [ToolPlugin] {
        getPlugins(ofType: .tool).compactMap { $0 as? ToolPlugin }
    }

    public func getAIModels() -> [AIModelPlugin] {
        getPlugins(ofType: .aiModel).compactMap { $0 as? AIModelPlugin }
    }

    public func getImporters() -> [ImporterPlugin] {
        getPlugins(ofType: .importer).compactMap { $0 as? ImporterPlugin }
    }
}

public enum PluginError: Error, LocalizedError {
    case notImplemented
    case invalidBundle
    case missingMetadata
    case versionMismatch
    case missingDependency
    case activationFailed(String)

    public var errorDescription: String? {
        switch self {
        case .notImplemented: return "Plugin loading not yet implemented"
        case .invalidBundle: return "Invalid plugin bundle"
        case .missingMetadata: return "Missing plugin metadata"
        case .versionMismatch: return "Plugin version incompatible"
        case .missingDependency: return "Missing required dependency"
        case .activationFailed(let reason): return "Plugin activation failed: \(reason)"
        }
    }
}
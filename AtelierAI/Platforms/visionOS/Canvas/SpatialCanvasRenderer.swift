import RealityKit
import RealityKitContent
import Metal
import MetalKit
import simd
import SwiftUI

@MainActor
final class SpatialCanvasRenderer {
    static let shared = SpatialCanvasRenderer()

    var rootEntity: Entity?
    var canvasEntity: Entity?
    var strokeEntities: [UUID: Entity] = [:]
    var layerEntities: [UUID: Entity] = [:]

    private let device: MTLDevice
    private var commandQueue: MTLCommandQueue?
    private var strokePipeline: MTLRenderPipelineState?
    private var gridPipeline: MTLRenderPipelineState?

    private init() {
        self.device = MTLCreateSystemDefaultDevice()!
        self.commandQueue = device.makeCommandQueue()
        setupPipelines()
    }

    private func setupPipelines() {
        guard let library = device.makeDefaultLibrary() else { return }

        // Stroke pipeline for spatial rendering
        let strokeDescriptor = MTLRenderPipelineDescriptor()
        strokeDescriptor.vertexFunction = library.makeFunction(name: "spatialStrokeVertex")
        strokeDescriptor.fragmentFunction = library.makeFunction(name: "spatialStrokeFragment")
        strokeDescriptor.colorAttachments[0].pixelFormat = .bgra8Unorm
        strokeDescriptor.depthAttachmentPixelFormat = .depth32Float

        do {
            strokePipeline = try device.makeRenderPipelineState(descriptor: strokeDescriptor)
        } catch {
            print("Failed to create spatial stroke pipeline: \(error)")
        }

        // Grid pipeline
        let gridDescriptor = MTLRenderPipelineDescriptor()
        gridDescriptor.vertexFunction = library.makeFunction(name: "spatialGridVertex")
        gridDescriptor.fragmentFunction = library.makeFunction(name: "spatialGridFragment")
        gridDescriptor.colorAttachments[0].pixelFormat = .bgra8Unorm
        gridDescriptor.depthAttachmentPixelFormat = .depth32Float

        do {
            gridPipeline = try device.makeRenderPipelineState(descriptor: gridDescriptor)
        } catch {
            print("Failed to create spatial grid pipeline: \(error)")
        }
    }

    func setupCanvas(in scene: RealityKit.Scene, size: CGSize, position: SIMD3<Float> = .zero) {
        let canvasAnchor = AnchorEntity(world: position)
        rootEntity = canvasAnchor

        // Create canvas plane
        let canvasMesh = MeshResource.generatePlane(width: Float(size.width / 1000.0), depth: Float(size.height / 1000.0))
        let canvasMaterial = UnlitMaterial(color: .white.withAlphaComponent(0.95))
        canvasEntity = ModelEntity(mesh: canvasMesh, materials: [canvasMaterial])
        canvasEntity?.name = "SpatialCanvas"

        // Add grid as child
        let gridEntity = createGridEntity(size: size)
        canvasEntity?.addChild(gridEntity)

        canvasAnchor.addChild(canvasEntity!)
        scene.addAnchor(canvasAnchor)
    }

    private func createGridEntity(size: CGSize) -> Entity {
        let gridSize = Float(max(size.width, size.height) / 1000.0)
        let gridMesh = MeshResource.generatePlane(width: gridSize, depth: gridSize)
        var gridMaterial = UnlitMaterial()
        gridMaterial.color = .init(tintColor: .gray.withAlphaComponent(0.3))
        let gridEntity = ModelEntity(mesh: gridMesh, materials: [gridMaterial])
        gridEntity.name = "SpatialGrid"
        gridEntity.orientation = simd_quatf(angle: -.pi/2, axis: [1, 0, 0]) // Rotate to horizontal
        gridEntity.position.y = 0.001 // Slightly above canvas
        return gridEntity
    }

    func addStroke(_ stroke: Stroke, toLayer layerID: UUID, color: UIColor, size: Float) {
        let strokeEntity = createStrokeEntity(stroke: stroke, color: color, size: size)
        strokeEntity.name = "Stroke_\(stroke.id.uuidString)"
        strokeEntities[stroke.id] = strokeEntity

        if let layerEntity = layerEntities[layerID] {
            layerEntity.addChild(strokeEntity)
        } else if let canvas = canvasEntity {
            canvas.addChild(strokeEntity)
        }
    }

    private func createStrokeEntity(stroke: Stroke, color: UIColor, size: Float) -> Entity {
        // Create tube mesh along stroke path
        let path = stroke.points.map { SIMD3<Float>(Float($0.location.x / 1000.0), Float($0.location.y / 1000.0), 0.002) }
        let tubeMesh = createTubeMesh(path: path, radius: size / 1000.0)

        var material = UnlitMaterial()
        material.color = .init(tintColor: color)

        let entity = ModelEntity(mesh: tubeMesh, materials: [material])
        entity.name = "StrokeTube"
        return entity
    }

    private func createTubeMesh(path: [SIMD3<Float>], radius: Float) -> MeshResource {
        guard path.count > 1 else {
            return MeshResource.generateBox(size: 0.001)
        }

        var vertices: [SIMD3<Float>] = []
        var normals: [SIMD3<Float>] = []
        var indices: [UInt32] = []

        let segments = 8
        let step = 2 * Float.pi / Float(segments)

        for (i, point) in path.enumerated() {
            var tangent: SIMD3<Float>
            if i == 0 {
                tangent = normalize(path[1] - path[0])
            } else if i == path.count - 1 {
                tangent = normalize(path[i] - path[i-1])
            } else {
                tangent = normalize(path[i+1] - path[i-1])
            }

            // Create perpendicular vectors
            let up = abs(tangent.y) < 0.9 ? SIMD3<Float>(0, 1, 0) : SIMD3<Float>(0, 0, 1)
            let side = normalize(cross(tangent, up))
            let up2 = normalize(cross(side, tangent))

            for s in 0..<segments {
                let angle = Float(s) * step
                let offset = (cos(angle) * side + sin(angle) * up2) * radius
                let vertex = point + offset
                vertices.append(vertex)
                normals.append(normalize(offset))
            }
        }

        // Generate indices for tube
        for i in 0..<path.count - 1 {
            for s in 0..<segments {
                let nextS = (s + 1) % segments
                let a = UInt32(i * segments + s)
                let b = UInt32(i * segments + nextS)
                let c = UInt32((i + 1) * segments + s)
                let d = UInt32((i + 1) * segments + nextS)

                indices.append(contentsOf: [a, c, b, b, c, d])
            }
        }

        var descriptor = MeshDescriptor()
        descriptor.positions = MeshBuffer(vertices)
        descriptor.normals = MeshBuffer(normals)
        descriptor.primitives = .triangles(indices)

        do {
            return try MeshResource.generate(from: [descriptor])
        } catch {
            print("Failed to generate tube mesh: \(error)")
            return MeshResource.generateBox(size: 0.001)
        }
    }

    func createLayerEntity(id: UUID, name: String) -> Entity {
        let layerEntity = Entity()
        layerEntity.name = "Layer_\(name)_\(id.uuidString.prefix(8))"
        layerEntities[id] = layerEntity
        canvasEntity?.addChild(layerEntity)
        return layerEntity
    }

    func setLayerVisibility(_ layerID: UUID, visible: Bool) {
        layerEntities[layerID]?.isEnabled = visible
    }

    func setLayerOpacity(_ layerID: UUID, opacity: Float) {
        guard let layerEntity = layerEntities[layerID] else { return }
        for child in layerEntity.children.compactMap({ $0 as? ModelEntity }) {
            var material = child.model?.materials.first as? UnlitMaterial
            material?.color = .init(tintColor: (material?.color.tintColor ?? .white).withAlphaComponent(opacity))
            if let mat = material {
                child.model?.materials = [mat]
            }
        }
    }

    func removeStroke(_ strokeID: UUID) {
        strokeEntities[strokeID]?.removeFromParent()
        strokeEntities.removeValue(forKey: strokeID)
    }

    func clearLayer(_ layerID: UUID) {
        layerEntities[layerID]?.children.forEach { $0.removeFromParent() }
    }

    func updateCanvasTransform(position: SIMD3<Float>? = nil, rotation: simd_quatf? = nil, scale: SIMD3<Float>? = nil) {
        if let pos = position { rootEntity?.position = pos }
        if let rot = rotation { rootEntity?.orientation = rot }
        if let scl = scale { rootEntity?.scale = scl }
    }
}

// Stroke data structure for spatial rendering
struct Stroke: Identifiable, Codable {
    let id: UUID
    var points: [StrokePoint] = []
    var color: UIColor
    var size: Float
    var opacity: Float
    var tool: String
    var isComplete: Bool = false
    var createdAt: Date = Date()

    enum CodingKeys: String, CodingKey {
        case id, points, color, size, opacity, tool, isComplete, createdAt
    }

    init(id: UUID = UUID(), points: [StrokePoint], color: UIColor, size: Float, opacity: Float, tool: String) {
        self.id = id
        self.points = points
        self.color = color
        self.size = size
        self.opacity = opacity
        self.tool = tool
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        points = try container.decode([StrokePoint].self, forKey: .points)
        let colorData = try container.decode(Data.self, forKey: .color)
        color = try NSKeyedUnarchiver.unarchivedObject(ofClass: UIColor.self, from: colorData) ?? .black
        size = try container.decode(Float.self, forKey: .size)
        opacity = try container.decode(Float.self, forKey: .opacity)
        tool = try container.decode(String.self, forKey: .tool)
        isComplete = try container.decode(Bool.self, forKey: .isComplete)
        createdAt = try container.decode(Date.self, forKey: .createdAt)
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(points, forKey: .points)
        let colorData = try NSKeyedArchiver.archivedData(withRootObject: color, requiringSecureCoding: true)
        try container.encode(colorData, forKey: .color)
        try container.encode(size, forKey: .size)
        try container.encode(opacity, forKey: .opacity)
        try container.encode(tool, forKey: .tool)
        try container.encode(isComplete, forKey: .isComplete)
        try container.encode(createdAt, forKey: .createdAt)
    }
}

struct StrokePoint: Codable {
    let location: CGPoint
    let pressure: Float
    let azimuth: Float
    let altitude: Float
    let timestamp: TimeInterval
    var size: Float = 1.0
    var opacity: Float = 1.0
}
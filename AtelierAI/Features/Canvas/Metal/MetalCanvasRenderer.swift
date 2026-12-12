import Foundation
import Metal
import MetalKit
import UIKit
import Combine

// MARK: - Metal Canvas Renderer

@MainActor
final class MetalCanvasRenderer: ObservableObject {
    static let shared = MetalCanvasRenderer()

    let device: MTLDevice
    let commandQueue: MTLCommandQueue
    let renderPipeline: RenderPipeline
    let strokeManager: StrokeManager
    let layerCompositor: LayerCompositor
    let layerSampler: MTLSamplerState

    @Published var canvasSize: CGSize = CGSize(width: 2048, height: 2048)
    @Published var zoomScale: CGFloat = 1.0
    @Published var panOffset: CGSize = .zero
    @Published var isDrawing = false
    @Published var currentTool: DrawingTool = .pen
    @Published var currentColor: UIColor = .black
    @Published var currentBrushSize: CGFloat = 4.0
    @Published var currentBrushOpacity: CGFloat = 1.0

    private var displayLink: CADisplayLink?
    private var lastFrameTime: CFTimeInterval = 0
    @Published var currentFPS: Int = 0

    private init() {
        guard let device = MTLCreateSystemDefaultDevice(),
              let commandQueue = device.makeCommandQueue() else {
            fatalError("Metal not supported on this device")
        }

        self.device = device
        self.commandQueue = commandQueue
        self.renderPipeline = RenderPipeline(device: device)
        self.strokeManager = StrokeManager(device: device)
        self.layerCompositor = LayerCompositor(device: device, renderPipeline: renderPipeline)

        let samplerDescriptor = MTLSamplerDescriptor()
        samplerDescriptor.normalizedCoordinate = false
        samplerDescriptor.minFilter = .linear
        samplerDescriptor.magFilter = .linear
        samplerDescriptor.addressS = .clampToEdge
        samplerDescriptor.addressT = .clampToEdge
        self.layerSampler = device.makeSamplerState(descriptor: samplerDescriptor)!

        setupDisplayLink()
    }

    private func setupDisplayLink() {
        displayLink = CADisplayLink(target: self, selector: #selector(displayLinkCallback(_:)))
        displayLink?.preferredFrameRateRange = CAFrameRateRange(minimum: 60, maximum: 120, preferred: 120)
        displayLink?.add(to: .main, forMode: .common)
    }

    @objc private func displayLinkCallback(_ link: CADisplayLink) {
        let now = link.timestamp
        if lastFrameTime > 0 {
            let fps = Int(1.0 / (now - lastFrameTime))
            currentFPS = fps
        }
        lastFrameTime = now
    }

    func configureCanvas(size: CGSize) {
        canvasSize = size
        layerCompositor.resizeCanvas(to: size)
        strokeManager.resizeCanvas(to: size)
    }

    func startStroke(at location: CGPoint, pressure: CGFloat, azimuth: CGFloat, altitude: CGFloat) {
        isDrawing = true
        strokeManager.startStroke(
            at: location,
            pressure: pressure,
            azimuth: azimuth,
            altitude: altitude,
            color: currentColor,
            size: currentBrushSize,
            opacity: currentBrushOpacity,
            tool: currentTool
        )
    }

    func continueStroke(at location: CGPoint, pressure: CGFloat, azimuth: CGFloat, altitude: CGFloat) {
        strokeManager.continueStroke(
            at: location,
            pressure: pressure,
            azimuth: azimuth,
            altitude: altitude
        )
    }

    func endStroke(at location: CGPoint, pressure: CGFloat) {
        strokeManager.endStroke(at: location, pressure: pressure)
        isDrawing = false
    }

    func cancelStroke() {
        strokeManager.cancelStroke()
        isDrawing = false
    }

    func commitStrokeToLayer(_ layerID: UUID) {
        guard let stroke = strokeManager.finalizeStroke() else { return }
        layerCompositor.addStroke(stroke, toLayer: layerID)
    }

    func render(to drawable: CAMetalDrawable, viewport: CGRect, layers: [CanvasLayer], selectedLayerID: UUID?) {
        let commandBuffer = commandQueue.makeCommandBuffer()!
        commandBuffer.label = "Canvas Render"

        let renderPassDescriptor = MTLRenderPassDescriptor()
        renderPassDescriptor.colorAttachments[0].texture = drawable.texture
        renderPassDescriptor.colorAttachments[0].loadAction = .clear
        renderPassDescriptor.colorAttachments[0].storeAction = .store
        renderPassDescriptor.colorAttachments[0].clearColor = MTLClearColor(red: 1, green: 1, blue: 1, alpha: 1)

        let encoder = commandBuffer.makeRenderCommandEncoder(descriptor: renderPassDescriptor)!
        encoder.label = "Canvas Encoder"

        let uniforms = Uniforms(
            projectionMatrix: projectionMatrix(for: viewport),
            zoomScale: Float(zoomScale),
            panOffset: SIMD2<Float>(Float(panOffset.width), Float(panOffset.height)),
            canvasSize: SIMD2<Float>(Float(canvasSize.width), Float(canvasSize.height))
        )

        layerCompositor.encodeLayers(encoder, uniforms: uniforms, layers: layers, selectedLayerID: selectedLayerID)
        strokeManager.encodeActiveStroke(encoder, uniforms: uniforms)

        encoder.endEncoding()
        commandBuffer.present(drawable)
        commandBuffer.commit()
    }

    func generateThumbnail(size: CGSize) -> UIImage? {
        let textureDescriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .bgra8Unorm,
            width: Int(size.width),
            height: Int(size.height),
            mipmapped: false
        )
        textureDescriptor.usage = [.renderTarget, .shaderRead]
        guard let texture = device.makeTexture(descriptor: textureDescriptor) else { return nil }

        let commandBuffer = commandQueue.makeCommandBuffer()!
        let renderPassDescriptor = MTLRenderPassDescriptor()
        renderPassDescriptor.colorAttachments[0].texture = texture
        renderPassDescriptor.colorAttachments[0].loadAction = .clear
        renderPassDescriptor.colorAttachments[0].storeAction = .store
        renderPassDescriptor.colorAttachments[0].clearColor = MTLClearColor(red: 1, green: 1, blue: 1, alpha: 1)

        let encoder = commandBuffer.makeRenderCommandEncoder(descriptor: renderPassDescriptor)!
        let uniforms = Uniforms(
            projectionMatrix: projectionMatrix(for: CGRect(origin: .zero, size: size)),
            zoomScale: 1.0,
            panOffset: .zero,
            canvasSize: SIMD2<Float>(Float(canvasSize.width), Float(canvasSize.height))
        )
        encoder.endEncoding()
        commandBuffer.commit()
        commandBuffer.waitUntilCompleted()

        let ciImage = CIImage(mtlTexture: texture, options: nil)
        let context = CIContext(mtlDevice: device)
        guard let cgImage = context.createCGImage(ciImage!, from: ciImage!.extent) else { return nil }
        return UIImage(cgImage: cgImage)
    }

    private func projectionMatrix(for viewport: CGRect) -> matrix_float4x4 {
        let ortho = matrix_identity_float4x4
        ortho[0][0] = 2.0 / Float(viewport.width)
        ortho[1][1] = -2.0 / Float(viewport.height)
        ortho[3][0] = -1.0
        ortho[3][1] = 1.0
        return ortho
    }

    func updateZoom(_ scale: CGFloat, anchor: CGPoint? = nil) {
        let oldScale = zoomScale
        zoomScale = max(0.1, min(20.0, scale))

        if let anchor = anchor {
            let scaleFactor = zoomScale / oldScale
            panOffset.width = anchor.x - (anchor.x - panOffset.width) * scaleFactor
            panOffset.height = anchor.y - (anchor.y - panOffset.height) * scaleFactor
        }
    }

    func updatePan(_ delta: CGSize) {
        panOffset.width += delta.width / zoomScale
        panOffset.height += delta.height / zoomScale
    }

    func resetView() {
        zoomScale = 1.0
        panOffset = .zero
    }

    func screenToCanvas(_ point: CGPoint) -> CGPoint {
        return CGPoint(
            x: (point.x - panOffset.width) / zoomScale,
            y: (point.y - panOffset.height) / zoomScale
        )
    }

    func canvasToScreen(_ point: CGPoint) -> CGPoint {
        return CGPoint(
            x: point.x * zoomScale + panOffset.width,
            y: point.y * zoomScale + panOffset.height
        )
    }
}

// MARK: - Uniforms

struct Uniforms {
    var projectionMatrix: matrix_float4x4
    var zoomScale: Float
    var panOffset: SIMD2<Float>
    var canvasSize: SIMD2<Float>
}

// MARK: - Drawing Tool

enum DrawingTool: String, CaseIterable, Codable {
    case pen = "pen"
    case pencil = "pencil"
    case marker = "marker"
    case brush = "brush"
    case eraser = "eraser"
    case lasso = "lasso"

    var displayName: String { rawValue.capitalized }
    var systemImage: String {
        switch self {
        case .pen: return "pencil.tip"
        case .pencil: return "pencil"
        case .marker: return "highlighter"
        case .brush: return "paintbrush"
        case .eraser: return "eraser"
        case .lasso: return "lasso"
        }
    }
}

// MARK: - Canvas Layer (Metal-compatible)

// Uses the shared CanvasLayer and LayerBlendMode from DesignProject.swift

// MARK: - RenderStroke

struct RenderStroke: Identifiable, Codable {
    let id = UUID()
    var points: [RenderStrokePoint] = []
    var color: UIColor
    var size: CGFloat
    var opacity: CGFloat
    var tool: DrawingTool
    var isComplete = false
    var createdAt = Date()

    var boundingBox: CGRect {
        guard !points.isEmpty else { return .zero }
        var minX = points[0].location.x
        var maxX = points[0].location.x
        var minY = points[0].location.y
        var maxY = points[0].location.y
        for point in points {
            minX = min(minX, point.location.x)
            maxX = max(maxX, point.location.x)
            minY = min(minY, point.location.y)
            maxY = max(maxY, point.location.y)
        }
        return CGRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
    }

    enum CodingKeys: String, CodingKey {
        case id, points, color, size, opacity, tool, isComplete, createdAt
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        points = try container.decode([RenderStrokePoint].self, forKey: .points)
        let colorData = try container.decode(Data.self, forKey: .color)
        color = try NSKeyedUnarchiver.unarchivedObject(ofClass: UIColor.self, from: colorData) ?? .black
        size = try container.decode(CGFloat.self, forKey: .size)
        opacity = try container.decode(CGFloat.self, forKey: .opacity)
        tool = try container.decode(DrawingTool.self, forKey: .tool)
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

    init(points: [RenderStrokePoint] = [], color: UIColor, size: CGFloat, opacity: CGFloat, tool: DrawingTool, isComplete: Bool = false, createdAt: Date = Date()) {
        self.id = UUID()
        self.points = points
        self.color = color
        self.size = size
        self.opacity = opacity
        self.tool = tool
        self.isComplete = isComplete
        self.createdAt = createdAt
    }
}

struct RenderStrokePoint: Codable {
    let location: CGPoint
    let pressure: CGFloat
    let azimuth: CGFloat
    let altitude: CGFloat
    let timestamp: TimeInterval
    var size: CGFloat = 1.0
    var opacity: CGFloat = 1.0

    enum CodingKeys: String, CodingKey {
        case location, pressure, azimuth, altitude, timestamp, size, opacity
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        location = try container.decode(CGPoint.self, forKey: .location)
        pressure = try container.decode(CGFloat.self, forKey: .pressure)
        azimuth = try container.decode(CGFloat.self, forKey: .azimuth)
        altitude = try container.decode(CGFloat.self, forKey: .altitude)
        timestamp = try container.decode(TimeInterval.self, forKey: .timestamp)
        size = try container.decode(CGFloat.self, forKey: .size)
        opacity = try container.decode(CGFloat.self, forKey: .opacity)
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(location, forKey: .location)
        try container.encode(pressure, forKey: .pressure)
        try container.encode(azimuth, forKey: .azimuth)
        try container.encode(altitude, forKey: .altitude)
        try container.encode(timestamp, forKey: .timestamp)
        try container.encode(size, forKey: .size)
        try container.encode(opacity, forKey: .opacity)
    }

    init(location: CGPoint, pressure: CGFloat, azimuth: CGFloat, altitude: CGFloat, timestamp: TimeInterval, size: CGFloat = 1.0, opacity: CGFloat = 1.0) {
        self.location = location
        self.pressure = pressure
        self.azimuth = azimuth
        self.altitude = altitude
        self.timestamp = timestamp
        self.size = size
        self.opacity = opacity
    }
}

// MARK: - Render Pipeline

final class RenderPipeline {
    let device: MTLDevice
    let strokePipelineState: MTLRenderPipelineState
    let layerPipelineState: MTLRenderPipelineState
    let gridPipelineState: MTLRenderPipelineState
    let depthStencilState: MTLDepthStencilState

    init(device: MTLDevice) {
        self.device = device

        let library = device.makeDefaultLibrary()!

        // RenderStroke pipeline (for active drawing)
        let strokeDescriptor = MTLRenderPipelineDescriptor()
        strokeDescriptor.label = "RenderStroke Pipeline"
        strokeDescriptor.vertexFunction = library.makeFunction(name: "strokeVertex")
        strokeDescriptor.fragmentFunction = library.makeFunction(name: "strokeFragment")
        strokeDescriptor.colorAttachments[0].pixelFormat = .bgra8Unorm
        strokeDescriptor.colorAttachments[0].isBlendingEnabled = true
        strokeDescriptor.colorAttachments[0].sourceRGBBlendFactor = .sourceAlpha
        strokeDescriptor.colorAttachments[0].destinationRGBBlendFactor = .oneMinusSourceAlpha
        strokeDescriptor.colorAttachments[0].sourceAlphaBlendFactor = .sourceAlpha
        strokeDescriptor.colorAttachments[0].destinationAlphaBlendFactor = .oneMinusSourceAlpha
        strokePipelineState = try! device.makeRenderPipelineState(descriptor: strokeDescriptor)

        // Layer pipeline (for composited layers)
        let layerDescriptor = MTLRenderPipelineDescriptor()
        layerDescriptor.label = "Layer Pipeline"
        layerDescriptor.vertexFunction = library.makeFunction(name: "layerVertex")
        layerDescriptor.fragmentFunction = library.makeFunction(name: "layerFragment")
        layerDescriptor.colorAttachments[0].pixelFormat = .bgra8Unorm
        layerDescriptor.colorAttachments[0].isBlendingEnabled = true
        layerPipelineState = try! device.makeRenderPipelineState(descriptor: layerDescriptor)

        // Grid pipeline
        let gridDescriptor = MTLRenderPipelineDescriptor()
        gridDescriptor.label = "Grid Pipeline"
        gridDescriptor.vertexFunction = library.makeFunction(name: "gridVertex")
        gridDescriptor.fragmentFunction = library.makeFunction(name: "gridFragment")
        gridDescriptor.colorAttachments[0].pixelFormat = .bgra8Unorm
        gridDescriptor.colorAttachments[0].isBlendingEnabled = true
        gridDescriptor.colorAttachments[0].sourceRGBBlendFactor = .sourceAlpha
        gridDescriptor.colorAttachments[0].destinationRGBBlendFactor = .oneMinusSourceAlpha
        gridPipelineState = try! device.makeRenderPipelineState(descriptor: gridDescriptor)

        // Depth stencil
        let depthDescriptor = MTLDepthStencilDescriptor()
        depthDescriptor.depthCompareFunction = .always
        depthDescriptor.isDepthWriteEnabled = false
        depthStencilState = device.makeDepthStencilState(descriptor: depthDescriptor)!
    }
}

// MARK: - RenderStroke Manager

final class StrokeManager {
    let device: MTLDevice
    var currentStroke: RenderStroke?
    var activeStrokeBuffer: MTLBuffer?
    var maxPoints = 2048
    var canvasSize: CGSize = CGSize(width: 2048, height: 2048)

    init(device: MTLDevice) {
        self.device = device
        activeStrokeBuffer = device.makeBuffer(length: maxPoints * MemoryLayout<StrokeVertex>.stride, options: .storageModeShared)
    }

    func resizeCanvas(to size: CGSize) {
        canvasSize = size
    }

    func startStroke(at location: CGPoint, pressure: CGFloat, azimuth: CGFloat, altitude: CGFloat, color: UIColor, size: CGFloat, opacity: CGFloat, tool: DrawingTool) {
        var stroke = RenderStroke(color: color, size: size, opacity: opacity, tool: tool)
        let point = RenderStrokePoint(location: location, pressure: pressure, azimuth: azimuth, altitude: altitude, timestamp: CACurrentMediaTime())
        stroke.points.append(point)
        currentStroke = stroke
    }

    func continueStroke(at location: CGPoint, pressure: CGFloat, azimuth: CGFloat, altitude: CGFloat) {
        guard var stroke = currentStroke else { return }
        let point = RenderStrokePoint(location: location, pressure: pressure, azimuth: azimuth, altitude: altitude, timestamp: CACurrentMediaTime())
        stroke.points.append(point)
        currentStroke = stroke
    }

    func endStroke(at location: CGPoint, pressure: CGFloat) {
        guard var stroke = currentStroke else { return }
        let point = RenderStrokePoint(location: location, pressure: pressure, azimuth: 0, altitude: .pi/2, timestamp: CACurrentMediaTime())
        stroke.points.append(point)
        stroke.isComplete = true
        currentStroke = stroke
    }

    func cancelStroke() {
        currentStroke = nil
    }

    func finalizeStroke() -> RenderStroke? {
        guard let stroke = currentStroke, stroke.isComplete, stroke.points.count > 1 else { return nil }
        currentStroke = nil
        return stroke
    }

    func encodeActiveStroke(_ encoder: MTLRenderCommandEncoder, uniforms: Uniforms) {
        guard let stroke = currentStroke, stroke.points.count > 1 else { return }

        let vertices = stroke.points.map { point -> StrokeVertex in
            var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
            stroke.color.getRed(&red, green: &green, blue: &blue, alpha: &alpha)
            let size = stroke.size * point.pressure * point.size
            return StrokeVertex(
                position: SIMD2<Float>(Float(point.location.x), Float(point.location.y)),
                size: Float(size),
                color: SIMD4<Float>(Float(red), Float(green), Float(blue), Float(alpha * stroke.opacity * point.opacity)),
                pressure: Float(point.pressure),
                azimuth: Float(point.azimuth),
                altitude: Float(point.altitude)
            )
        }

        let buffer = device.makeBuffer(bytes: vertices, length: vertices.count * MemoryLayout<StrokeVertex>.stride, options: .storageModeShared)!
        encoder.setRenderPipelineState(renderPipeline.strokePipelineState)
        encoder.setDepthStencilState(renderPipeline.depthStencilState)
        encoder.setVertexBuffer(buffer, offset: 0, index: 0)
        encoder.setVertexBytes(&uniforms, length: MemoryLayout<Uniforms>.stride, index: 1)
        encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: vertices.count * 4, instanceCount: 1)
    }

    private var renderPipeline: RenderPipeline {
        MetalCanvasRenderer.shared.renderPipeline
    }
}

// MARK: - Layer Compositor

final class LayerCompositor {
    let device: MTLDevice
    let renderPipeline: RenderPipeline
    var layerTextures: [UUID: MTLTexture] = [:]
    var canvasSize: CGSize = CGSize(width: 2048, height: 2048)
    var tileSize = 512
    var tilesX: Int { Int(ceil(canvasSize.width / CGFloat(tileSize))) }
    var tilesY: Int { Int(ceil(canvasSize.height / CGFloat(tileSize))) }

    init(device: MTLDevice, renderPipeline: RenderPipeline) {
        self.device = device
        self.renderPipeline = renderPipeline
    }

    func resizeCanvas(to size: CGSize) {
        canvasSize = size
        tilesX = Int(ceil(canvasSize.width / CGFloat(tileSize)))
        tilesY = Int(ceil(canvasSize.height / CGFloat(tileSize)))
        layerTextures.removeAll()
    }

    func addStroke(_ stroke: RenderStroke, toLayer layerID: UUID) {
        if layerTextures[layerID] == nil {
            createLayerTexture(for: layerID)
        }
        renderStrokeToTexture(stroke, layerID: layerID)
    }

    func createLayerTexture(for layerID: UUID) {
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .bgra8Unorm,
            width: Int(canvasSize.width),
            height: Int(canvasSize.height),
            mipmapped: false
        )
        descriptor.usage = [.renderTarget, .shaderRead]
        descriptor.storageMode = .private
        layerTextures[layerID] = device.makeTexture(descriptor: descriptor)
    }

    func renderStrokeToTexture(_ stroke: RenderStroke, layerID: UUID) {
        guard let texture = layerTextures[layerID] else { return }

        let commandBuffer = device.makeCommandQueue()?.makeCommandBuffer()!
        commandBuffer?.label = "Layer RenderStroke Render"

        let renderPassDescriptor = MTLRenderPassDescriptor()
        renderPassDescriptor.colorAttachments[0].texture = texture
        renderPassDescriptor.colorAttachments[0].loadAction = .load
        renderPassDescriptor.colorAttachments[0].storeAction = .store

        guard let encoder = commandBuffer?.makeRenderCommandEncoder(descriptor: renderPassDescriptor) else { return }
        encoder.label = "RenderStroke to Layer"

        let vertices = stroke.points.map { point -> StrokeVertex in
            var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
            stroke.color.getRed(&red, green: &green, blue: &blue, alpha: &alpha)
            let size = stroke.size * point.pressure * point.size
            return StrokeVertex(
                position: SIMD2<Float>(Float(point.location.x), Float(point.location.y)),
                size: Float(size),
                color: SIMD4<Float>(Float(red), Float(green), Float(blue), Float(alpha * stroke.opacity * point.opacity)),
                pressure: Float(point.pressure),
                azimuth: Float(point.azimuth),
                altitude: Float(point.altitude)
            )
        }

        let buffer = device.makeBuffer(bytes: vertices, length: vertices.count * MemoryLayout<StrokeVertex>.stride, options: .storageModeShared)!
        let uniforms = Uniforms(
            projectionMatrix: projectionMatrix(),
            zoomScale: 1.0,
            panOffset: .zero,
            canvasSize: SIMD2<Float>(Float(canvasSize.width), Float(canvasSize.height))
        )

        encoder.setRenderPipelineState(renderPipeline.strokePipelineState)
        encoder.setDepthStencilState(renderPipeline.depthStencilState)
        encoder.setVertexBuffer(buffer, offset: 0, index: 0)
        encoder.setVertexBytes(&uniforms, length: MemoryLayout<Uniforms>.stride, index: 1)
        encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: vertices.count * 4, instanceCount: 1)
        encoder.endEncoding()
        commandBuffer?.commit()
    }

    func encodeLayers(_ encoder: MTLRenderCommandEncoder, uniforms: Uniforms, layers: [CanvasLayer], selectedLayerID: UUID?) {
        encoder.setRenderPipelineState(renderPipeline.layerPipelineState)
        encoder.setDepthStencilState(renderPipeline.depthStencilState)

        var sortedLayers = layers.filter { $0.isVisible }.sorted { $0.id.uuidString < $1.id.uuidString }

        for (index, layer) in sortedLayers.enumerated() {
            guard let texture = layerTextures[layer.id] else { continue }

            var blendMode = layer.blendMode
            if layer.id == selectedLayerID {
                // Highlight selected layer
            }

            var fragmentUniforms = LayerFragmentUniforms(
                opacity: layer.opacity,
                blendMode: blendModeIndex(blendMode),
                isSelected: layer.id == selectedLayerID ? 1 : 0
            )

            encoder.setFragmentTexture(texture, index: 0)
            encoder.setFragmentSamplerState(layerSampler, index: 0)
            encoder.setFragmentBytes(&fragmentUniforms, length: MemoryLayout<LayerFragmentUniforms>.stride, index: 0)

            let vertices = layerQuadVertices()
            let vertexBuffer = device.makeBuffer(bytes: vertices, length: vertices.count * MemoryLayout<LayerVertex>.stride, options: .storageModeShared)!
            encoder.setVertexBuffer(vertexBuffer, offset: 0, index: 0)
            encoder.setVertexBytes(&uniforms, length: MemoryLayout<Uniforms>.stride, index: 1)
            encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)
        }
    }

    private func projectionMatrix() -> matrix_float4x4 {
        let ortho = matrix_identity_float4x4
        ortho[0][0] = 2.0 / Float(canvasSize.width)
        ortho[1][1] = -2.0 / Float(canvasSize.height)
        ortho[3][0] = -1.0
        ortho[3][1] = 1.0
        return ortho
    }

    private func layerQuadVertices() -> [LayerVertex] {
        let w = Float(canvasSize.width)
        let h = Float(canvasSize.height)
        return [
            LayerVertex(position: SIMD2<Float>(0, 0), texCoord: SIMD2<Float>(0, 1)),
            LayerVertex(position: SIMD2<Float>(w, 0), texCoord: SIMD2<Float>(1, 1)),
            LayerVertex(position: SIMD2<Float>(0, h), texCoord: SIMD2<Float>(0, 0)),
            LayerVertex(position: SIMD2<Float>(w, h), texCoord: SIMD2<Float>(1, 0))
        ]
    }

    private func blendModeIndex(_ mode: LayerBlendMode) -> UInt32 {
        return mode.blendModeIndex
    }
}

// MARK: - Vertex Structures

struct StrokeVertex {
    var position: SIMD2<Float>
    var size: Float
    var color: SIMD4<Float>
    var pressure: Float
    var azimuth: Float
    var altitude: Float
}

struct LayerVertex {
    var position: SIMD2<Float>
    var texCoord: SIMD2<Float>
}

struct LayerFragmentUniforms {
    var opacity: Float
    var blendMode: UInt32
    var isSelected: UInt32
    var _padding: Float = 0
}
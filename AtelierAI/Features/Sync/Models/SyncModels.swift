import Foundation
import Automerge

typealias DocumentID = String

struct SyncProject: Codable {
    let id: UUID
    var name: String
    var createdAt: Date
    var updatedAt: Date
    var thumbnailData: Data?
    var settings: ProjectSettings

    init(from project: DesignProject) {
        self.id = project.id
        self.name = project.name
        self.createdAt = project.createdAt
        self.updatedAt = project.updatedAt
        self.thumbnailData = project.thumbnailData
        self.settings = project.settings
    }
}

struct SyncCanvasLayer: Codable {
    let id: UUID
    var name: String
    var isVisible: Bool
    var opacity: Float
    var blendMode: LayerBlendMode
    var strokes: [Data]
    var order: Int

    init(from layer: CanvasLayer, order: Int) {
        self.id = layer.id
        self.name = layer.name
        self.isVisible = layer.isVisible
        self.opacity = layer.opacity
        self.blendMode = layer.blendMode
        self.strokes = layer.strokes
        self.order = order
    }
}

struct SyncCanvasAnnotation: Codable {
    let id: UUID
    let layerID: UUID
    let authorID: UUID
    let authorName: String
    var text: String
    var position: CGPoint
    var color: SyncColor
    var createdAt: Date
    var updatedAt: Date
    var isResolved: Bool
    var replies: [SyncAnnotationReply]

    init(from annotation: CanvasAnnotation) {
        self.id = annotation.id
        self.layerID = annotation.layerID
        self.authorID = annotation.authorID
        self.authorName = annotation.authorName
        self.text = annotation.text
        self.position = annotation.position
        self.color = SyncColor(annotation.color)
        self.createdAt = annotation.createdAt
        self.updatedAt = annotation.updatedAt
        self.isResolved = annotation.isResolved
        self.replies = annotation.replies.map { SyncAnnotationReply(from: $0) }
    }
}

struct SyncAnnotationReply: Codable {
    let id: UUID
    let authorID: UUID
    let authorName: String
    var text: String
    var createdAt: Date
}

struct SyncColor: Codable {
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

    var uiColor: UIColor {
        UIColor(red: CGFloat(red), green: CGFloat(green), blue: CGFloat(blue), alpha: CGFloat(alpha))
    }
}

extension DesignProject {
    func toSyncRepresentation() -> SyncProject {
        SyncProject(from: self)
    }

    func applySyncRepresentation(_ sync: SyncProject) {
        self.name = sync.name
        self.updatedAt = sync.updatedAt
        self.thumbnailData = sync.thumbnailData
        self.settings = sync.settings
    }
}

extension CanvasLayer {
    func toSyncRepresentation() -> SyncCanvasLayer {
        let order = Int.random(in: 0..<1000)
        return SyncCanvasLayer(from: self, order: order)
    }

    func applySyncRepresentation(_ sync: SyncCanvasLayer) {
        self.name = sync.name
        self.isVisible = sync.isVisible
        self.opacity = sync.opacity
        self.blendMode = sync.blendMode
        self.strokes = sync.strokes
    }
}

extension CanvasAnnotation {
    func toSyncRepresentation() -> SyncCanvasAnnotation {
        SyncCanvasAnnotation(from: self)
    }

    convenience init(from sync: SyncCanvasAnnotation) {
        self.init(
            id: sync.id,
            layerID: sync.layerID,
            authorID: sync.authorID,
            authorName: sync.authorName,
            text: sync.text,
            position: sync.position,
            color: sync.color.uiColor,
            createdAt: sync.createdAt,
            updatedAt: sync.updatedAt,
            isResolved: sync.isResolved,
            replies: sync.replies.map { CanvasAnnotation.Reply(from: $0) }
        )
    }
}

extension CanvasAnnotation.Reply {
    init(from sync: SyncAnnotationReply) {
        self.id = sync.id
        self.authorID = sync.authorID
        self.authorName = sync.authorName
        self.text = sync.text
        self.createdAt = sync.createdAt
    }
}
import Foundation
import SwiftData
import SwiftUI

@Model
final class CanvasAnnotation {
    @Attribute(.unique) var id: UUID
    var layerID: UUID
    var authorID: UUID
    var authorName: String
    var text: String
    var positionX: Double
    var positionY: Double
    var colorRed: Double
    var colorGreen: Double
    var colorBlue: Double
    var colorAlpha: Double
    var createdAt: Date
    var updatedAt: Date
    var isResolved: Bool

    @Relationship(deleteRule: .cascade, inverse: \CanvasAnnotationReply.annotation)
    var replies: [CanvasAnnotationReply] = []

    init(
        id: UUID = UUID(),
        layerID: UUID,
        authorID: UUID,
        authorName: String,
        text: String,
        position: CGPoint,
        color: UIColor,
        createdAt: Date = Date(),
        updatedAt: Date = Date(),
        isResolved: Bool = false,
        replies: [CanvasAnnotationReply] = []
    ) {
        self.id = id
        self.layerID = layerID
        self.authorID = authorID
        self.authorName = authorName
        self.text = text
        self.positionX = position.x
        self.positionY = position.y
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        color.getRed(&r, green: &g, blue: &b, alpha: &a)
        self.colorRed = r
        self.colorGreen = g
        self.colorBlue = b
        self.colorAlpha = a
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.isResolved = isResolved
        self.replies = replies
    }

    var position: CGPoint {
        get { CGPoint(x: positionX, y: positionY) }
        set {
            positionX = newValue.x
            positionY = newValue.y
        }
    }

    var color: UIColor {
        get { UIColor(red: colorRed, green: colorGreen, blue: colorBlue, alpha: colorAlpha) }
        set {
            var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
            newValue.getRed(&r, green: &g, blue: &b, alpha: &a)
            colorRed = r
            colorGreen = g
            colorBlue = b
            colorAlpha = a
        }
    }

    struct Reply: Codable, Identifiable {
        let id: UUID
        let authorID: UUID
        let authorName: String
        var text: String
        let createdAt: Date

        init(
            id: UUID = UUID(),
            authorID: UUID,
            authorName: String,
            text: String,
            createdAt: Date = Date()
        ) {
            self.id = id
            self.authorID = authorID
            self.authorName = authorName
            self.text = text
            self.createdAt = createdAt
        }
    }
}

@Model
final class CanvasAnnotationReply {
    @Attribute(.unique) var id: UUID
    var authorID: UUID
    var authorName: String
    var text: String
    var createdAt: Date

    var annotation: CanvasAnnotation?

    init(
        id: UUID = UUID(),
        authorID: UUID,
        authorName: String,
        text: String,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.authorID = authorID
        self.authorName = authorName
        self.text = text
        self.createdAt = createdAt
    }

    convenience init(from reply: CanvasAnnotation.Reply) {
        self.init(
            id: reply.id,
            authorID: reply.authorID,
            authorName: reply.authorName,
            text: reply.text,
            createdAt: reply.createdAt
        )
    }
}

extension CanvasAnnotation {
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
            replies: sync.replies.map { CanvasAnnotationReply(from: $0) }
        )
    }

    func toSyncRepresentation() -> SyncCanvasAnnotation {
        SyncCanvasAnnotation(
            id: id,
            layerID: layerID,
            authorID: authorID,
            authorName: authorName,
            text: text,
            position: position,
            color: CodableColor(color),
            createdAt: createdAt,
            updatedAt: updatedAt,
            isResolved: isResolved,
            replies: replies.map { SyncAnnotationReply(
                id: $0.id,
                authorID: $0.authorID,
                authorName: $0.authorName,
                text: $0.text,
                createdAt: $0.createdAt
            )}
        )
    }
}
import Foundation
import SwiftUI
import SwiftData

@Model
final class LocalDesignProject {
    @Attribute(.unique) var id: UUID
    var name: String
    var projectDescription: String
    var canvasWidth: Double
    var canvasHeight: Double
    var createdAt: Date
    var updatedAt: Date
    var thumbnailData: Data?
    var selectedCroquisID: UUID?

    @Relationship(deleteRule: .cascade, inverse: \LocalCanvasLayer.project)
    var layers: [LocalCanvasLayer] = []

    init(from project: DesignProject) {
        self.id = project.id
        self.name = project.name
        self.projectDescription = project.description
        self.canvasWidth = project.canvasWidth
        self.canvasHeight = project.canvasHeight
        self.createdAt = project.createdAt
        self.updatedAt = project.updatedAt
        self.thumbnailData = project.thumbnailData
        self.selectedCroquisID = project.selectedCroquisID
        self.layers = project.layers.map { LocalCanvasLayer(from: $0, project: self) }
    }

    func toDesignProject() -> DesignProject {
        var project = DesignProject(name: name)
        project.id = id
        project.description = projectDescription
        project.canvasWidth = canvasWidth
        project.canvasHeight = canvasHeight
        project.createdAt = createdAt
        project.updatedAt = updatedAt
        project.thumbnailData = thumbnailData
        project.selectedCroquisID = selectedCroquisID
        project.layers = layers.map { $0.toCanvasLayer() }
        return project
    }
}

@Model
final class LocalCanvasLayer {
    @Attribute(.unique) var id: UUID
    var name: String
    var layerOrder: Int
    var isVisible: Bool
    var opacity: Double
    var strokesData: Data
    var blendModeRaw: String

    var project: LocalDesignProject?

    init(from layer: CanvasLayer, project: LocalDesignProject) {
        self.id = layer.id
        self.name = layer.name
        self.layerOrder = 0
        self.isVisible = layer.isVisible
        self.opacity = layer.opacity
        self.strokesData = try! JSONEncoder().encode(layer.strokes)
        self.blendModeRaw = layer.blendMode.rawValue
        self.project = project
    }

    func toCanvasLayer() -> CanvasLayer {
        var layer = CanvasLayer(name: name)
        layer.id = id
        layer.isVisible = isVisible
        layer.opacity = Float(opacity)
        layer.strokes = (try? JSONDecoder().decode([Data].self, from: strokesData)) ?? []
        layer.blendMode = LayerBlendMode(rawValue: blendModeRaw) ?? .normal
        return layer
    }
}

@Model
final class LocalCroquis {
    @Attribute(.unique) var id: UUID
    var name: String
    var categoryRaw: String
    var genderRaw: String
    var bodyTypeRaw: String
    var poseName: String
    var thumbnailName: String
    var model3DName: String?
    var isBuiltIn: Bool

    init(from croquis: Croquis) {
        self.id = croquis.id
        self.name = croquis.name
        self.categoryRaw = croquis.category.rawValue
        self.genderRaw = croquis.gender.rawValue
        self.bodyTypeRaw = croquis.bodyType.rawValue
        self.poseName = croquis.poseName
        self.thumbnailName = croquis.thumbnailName
        self.model3DName = croquis.model3DName
        self.isBuiltIn = croquis.isBuiltIn
    }

    func toCroquis() -> Croquis {
        return Croquis(
            name: name,
            category: CroquisCategory(rawValue: categoryRaw) ?? .standard,
            gender: Gender(rawValue: genderRaw) ?? .female,
            bodyType: BodyType(rawValue: bodyTypeRaw) ?? .standard,
            poseName: poseName,
            thumbnailName: thumbnailName,
            model3DName: model3DName,
            isBuiltIn: isBuiltIn
        )
    }
}

@Model
final class LocalFabricSwatch {
    @Attribute(.unique) var id: UUID
    var name: String
    var categoryRaw: String
    var patternTypeRaw: String
    var colorRed: Double
    var colorGreen: Double
    var colorBlue: Double
    var colorAlpha: Double
    var thumbnailName: String
    var patternImageName: String?
    var repeatX: Bool
    var repeatY: Bool
    var scale: Double
    var rotation: Double
    var isBuiltIn: Bool

    init(from swatch: FabricSwatch) {
        self.id = swatch.id
        self.name = swatch.name
        self.categoryRaw = swatch.category.rawValue
        self.patternTypeRaw = swatch.patternType.rawValue
        self.colorRed = swatch.color.red
        self.colorGreen = swatch.color.green
        self.colorBlue = swatch.color.blue
        self.colorAlpha = swatch.color.alpha
        self.thumbnailName = swatch.thumbnailName
        self.patternImageName = swatch.patternImageName
        self.repeatX = swatch.repeatX
        self.repeatY = swatch.repeatY
        self.scale = swatch.scale
        self.rotation = swatch.rotation
        self.isBuiltIn = swatch.isBuiltIn
    }

    func toFabricSwatch() -> FabricSwatch {
        return FabricSwatch(
            name: name,
            category: FabricCategory(rawValue: categoryRaw) ?? .custom,
            patternType: PatternType(rawValue: patternTypeRaw) ?? .solid,
            color: FabricColor(red: colorRed, green: colorGreen, blue: colorBlue, alpha: colorAlpha),
            thumbnailName: thumbnailName,
            patternImageName: patternImageName,
            repeatX: repeatX,
            repeatY: repeatY,
            scale: scale,
            rotation: rotation,
            isBuiltIn: isBuiltIn
        )
    }
}

@MainActor
final class LocalPersistence: ObservableObject {
    static let shared = LocalPersistence()

    let container: ModelContainer
    let context: ModelContext

    private init() {
        let schema = Schema([
            LocalDesignProject.self,
            LocalCanvasLayer.self,
            LocalCroquis.self,
            LocalFabricSwatch.self,
            CanvasAnnotation.self,
            CanvasAnnotationReply.self,
        ])

        let config = ModelConfiguration(
            schema: schema,
            isStoredInMemoryOnly: false,
            allowsSave: true
        )

        do {
            container = try ModelContainer(for: schema, configurations: [config])
            context = ModelContext(container)
        } catch {
            fatalError("Failed to initialize ModelContainer: \(error)")
        }

        seedBuiltInData()
    }

    private func seedBuiltInData() {
        let croquisCount = (try? context.fetchCount(FetchDescriptor<LocalCroquis>())) ?? 0
        if croquisCount == 0 {
            for croquis in Croquis.builtInCroquis {
                context.insert(LocalCroquis(from: croquis))
            }
        }

        let fabricCount = (try? context.fetchCount(FetchDescriptor<LocalFabricSwatch>())) ?? 0
        if fabricCount == 0 {
            for swatch in FabricSwatch.builtInSwatches {
                context.insert(LocalFabricSwatch(from: swatch))
            }
        }

        try? context.save()
    }

    func saveProject(_ project: DesignProject) throws {
        let descriptor = FetchDescriptor<LocalDesignProject>(
            predicate: #Predicate { $0.id == project.id }
        )

        if let existing = try context.fetch(descriptor).first {
            existing.name = project.name
            existing.projectDescription = project.description
            existing.canvasWidth = project.canvasWidth
            existing.canvasHeight = project.canvasHeight
            existing.updatedAt = project.updatedAt
            existing.thumbnailData = project.thumbnailData
            existing.selectedCroquisID = project.selectedCroquisID

            existing.layers.forEach { context.delete($0) }
            existing.layers = project.layers.map { LocalCanvasLayer(from: $0, project: existing) }
        } else {
            let localProject = LocalDesignProject(from: project)
            context.insert(localProject)
        }

        try context.save()
    }

    func loadProject(id: UUID) throws -> DesignProject? {
        let descriptor = FetchDescriptor<LocalDesignProject>(
            predicate: #Predicate { $0.id == id }
        )
        return try context.fetch(descriptor).first?.toDesignProject()
    }

    func loadAllProjects() throws -> [DesignProject] {
        let descriptor = FetchDescriptor<LocalDesignProject>(
            sortBy: [SortDescriptor(\.updatedAt, order: .reverse)]
        )
        return try context.fetch(descriptor).map { $0.toDesignProject() }
    }

    func deleteProject(id: UUID) throws {
        let descriptor = FetchDescriptor<LocalDesignProject>(
            predicate: #Predicate { $0.id == id }
        )
        if let project = try context.fetch(descriptor).first {
            context.delete(project)
            try context.save()
        }
    }

    func loadAllCroquis() throws -> [Croquis] {
        let descriptor = FetchDescriptor<LocalCroquis>()
        return try context.fetch(descriptor).map { $0.toCroquis() }
    }

    func loadAllFabrics() throws -> [FabricSwatch] {
        let descriptor = FetchDescriptor<LocalFabricSwatch>()
        return try context.fetch(descriptor).map { $0.toFabricSwatch() }
    }

    func saveCustomCroquis(_ croquis: Croquis) throws {
        let local = LocalCroquis(from: croquis)
        context.insert(local)
        try context.save()
    }

    func saveCustomFabric(_ swatch: FabricSwatch) throws {
        let local = LocalFabricSwatch(from: swatch)
        context.insert(local)
        try context.save()
    }

    func saveAnnotation(_ annotation: CanvasAnnotation) throws {
        context.insert(annotation)
        try context.save()
    }

    func updateAnnotation(_ annotation: CanvasAnnotation) throws {
        annotation.updatedAt = Date()
        try context.save()
    }

    func deleteAnnotation(_ annotation: CanvasAnnotation) throws {
        context.delete(annotation)
        try context.save()
    }

    func fetchAnnotations(for layerID: UUID) throws -> [CanvasAnnotation] {
        let descriptor = FetchDescriptor<CanvasAnnotation>(
            predicate: #Predicate { $0.layerID == layerID },
            sortBy: [SortDescriptor(\.createdAt, order: .forward)]
        )
        return try context.fetch(descriptor)
    }

    func fetchAllAnnotations(for projectID: UUID) throws -> [CanvasAnnotation] {
        let projectDescriptor = FetchDescriptor<LocalDesignProject>(
            predicate: #Predicate { $0.id == projectID }
        )
        guard let project = try context.fetch(projectDescriptor).first else { return [] }
        let layerIDs = project.layers.map { $0.id }
        let descriptor = FetchDescriptor<CanvasAnnotation>(
            predicate: #Predicate { layerIDs.contains($0.layerID) },
            sortBy: [SortDescriptor(\.createdAt, order: .forward)]
        )
        return try context.fetch(descriptor)
    }

    func addAnnotationReply(to annotationID: UUID, reply: CanvasAnnotation.Reply) throws {
        let descriptor = FetchDescriptor<CanvasAnnotation>(
            predicate: #Predicate { $0.id == annotationID }
        )
        if let annotation = try context.fetch(descriptor).first {
            let localReply = CanvasAnnotationReply(from: reply)
            localReply.annotation = annotation
            annotation.replies.append(localReply)
            try context.save()
        }
    }
}
import RealityKit
import RealityKitContent
import ARKit
import SwiftUI
import Combine

@MainActor
final class SpatialMannequinManager: ObservableObject {
    static let shared = SpatialMannequinManager()

    @Published var mannequins: [SpatialMannequin] = []
    @Published var selectedMannequin: SpatialMannequin?
    @Published var isPlacing = false
    @Published var placementPosition: SIMD3<Float> = .zero

    private var arSession: ARKitSession?
    private var planeDetection: PlaneDetectionProvider?
    private var worldTracking: WorldTrackingProvider?
    private var immersiveContent: Entity?
    private var cancellables = Set<AnyCancellable>()

    private init() {
        setupDefaultMannequins()
    }

    private func setupDefaultMannequins() {
        mannequins = [
            SpatialMannequin(
                name: "Female Standard",
                gender: .female,
                bodyType: .standard,
                measurements: BodyMeasurements(height: 175, chest: 88, waist: 65, hips: 92)
            ),
            SpatialMannequin(
                name: "Female Petite",
                gender: .female,
                bodyType: .petite,
                measurements: BodyMeasurements(height: 160, chest: 84, waist: 62, hips: 88)
            ),
            SpatialMannequin(
                name: "Female Tall",
                gender: .female,
                bodyType: .tall,
                measurements: BodyMeasurements(height: 185, chest: 92, waist: 68, hips: 96)
            ),
            SpatialMannequin(
                name: "Female Plus",
                gender: .female,
                bodyType: .plus,
                measurements: BodyMeasurements(height: 170, chest: 105, waist: 90, hips: 110)
            ),
            SpatialMannequin(
                name: "Male Standard",
                gender: .male,
                bodyType: .standard,
                measurements: BodyMeasurements(height: 182, chest: 96, waist: 82, hips: 94)
            ),
            SpatialMannequin(
                name: "Male Athletic",
                gender: .male,
                bodyType: .athletic,
                measurements: BodyMeasurements(height: 185, chest: 105, waist: 80, hips: 96)
            )
        ]
    }

    func startARSession() async {
        arSession = ARKitSession()
        planeDetection = PlaneDetectionProvider(alignments: [.horizontal, .vertical])
        worldTracking = WorldTrackingProvider()

        do {
            try await arSession?.run([planeDetection!, worldTracking!])
            observePlaneUpdates()
        } catch {
            print("Failed to start AR session: \(error)")
        }
    }

    func stopARSession() {
        arSession?.stop()
        arSession = nil
    }

    private func observePlaneUpdates() {
        Task {
            for await update in planeDetection!.anchorUpdates {
                switch update.event {
                case .added, .updated:
                    let plane = update.anchor
                    print("Plane detected: \(plane.geometry.extent)")
                case .removed:
                    break
                }
            }
        }
    }

    func placeMannequin(_ mannequin: SpatialMannequin, at position: SIMD3<Float>) async -> Entity? {
        let entity = await createMannequinEntity(mannequin)
        entity.position = position
        entity.name = mannequin.name

        var transform = Transform()
        transform.translation = position
        transform.rotation = simd_quatf(angle: 0, axis: [0, 1, 0])
        entity.move(to: transform, relativeTo: nil, duration: 0.5, timingFunction: .easeInOut)

        return entity
    }

    private func createMannequinEntity(_ mannequin: SpatialMannequin) async -> Entity {
        let container = Entity()
        container.name = "Mannequin_\(mannequin.name)"

        // Try to load USDZ model
        if let modelEntity = try? await Entity(named: "Mannequin_\(mannequin.gender.rawValue)_\(mannequin.bodyType.rawValue)", in: realityKitContentBundle) {
            container.addChild(modelEntity)
            applyMorphTargets(modelEntity, measurements: mannequin.measurements)
        } else {
            // Procedural fallback
            let procedural = createProceduralMannequin(gender: mannequin.gender, bodyType: mannequin.bodyType)
            applyMorphTargets(procedural, measurements: mannequin.measurements)
            container.addChild(procedural)
        }

        // Add cloth simulation if fabric selected
        if let fabric = mannequin.currentFabric {
            let clothEntity = await createClothEntity(for: mannequin, fabric: fabric)
            container.addChild(clothEntity)
        }

        return container
    }

    private func createProceduralMannequin(gender: MannequinGender, bodyType: BodyType) -> Entity {
        let mannequin = Entity()
        mannequin.name = "ProceduralMannequin"

        // Body proportions based on gender and body type
        let proportions = bodyProportions(for: gender, bodyType: bodyType)

        // Torso
        let torsoMesh = MeshResource.generateBox(size: [proportions.chestWidth, proportions.torsoHeight, proportions.chestDepth])
        var torsoMaterial = PhysicallyBasedMaterial()
        torsoMaterial.baseColor = .init(tintColor: .systemFill)
        torsoMaterial.roughness = 0.8
        torsoMaterial.metallic = 0.0
        let torso = ModelEntity(mesh: torsoMesh, materials: [torsoMaterial])
        torso.position.y = proportions.torsoHeight / 2
        torso.name = "Torso"
        mannequin.addChild(torso)

        // Head
        let headMesh = MeshResource.generateSphere(radius: proportions.headRadius)
        var headMaterial = PhysicallyBasedMaterial()
        headMaterial.baseColor = .init(tintColor: .systemFill)
        let head = ModelEntity(mesh: headMesh, materials: [headMaterial])
        head.position.y = proportions.torsoHeight + proportions.headRadius
        head.name = "Head"
        mannequin.addChild(head)

        // Arms
        let armMesh = MeshResource.generateCylinder(height: proportions.armLength, radius: proportions.armRadius)
        var armMaterial = PhysicallyBasedMaterial()
        armMaterial.baseColor = .init(tintColor: .systemFill)
        armMaterial.roughness = 0.8

        let leftArm = ModelEntity(mesh: armMesh, materials: [armMaterial])
        leftArm.position = [-proportions.chestWidth/2 - proportions.armRadius, proportions.torsoHeight * 0.75, 0]
        leftArm.orientation = simd_quatf(angle: .pi/2, axis: [0, 0, 1])
        leftArm.name = "LeftArm"
        mannequin.addChild(leftArm)

        let rightArm = leftArm.clone(recursive: true)
        rightArm.position.x *= -1
        rightArm.name = "RightArm"
        mannequin.addChild(rightArm)

        // Legs
        let legMesh = MeshResource.generateCylinder(height: proportions.legLength, radius: proportions.legRadius)
        var legMaterial = PhysicallyBasedMaterial()
        legMaterial.baseColor = .init(tintColor: .systemFill)

        let leftLeg = ModelEntity(mesh: legMesh, materials: [legMaterial])
        leftLeg.position = [-proportions.hipWidth/4, -proportions.legLength/2, 0]
        leftLeg.name = "LeftLeg"
        mannequin.addChild(leftLeg)

        let rightLeg = leftLeg.clone(recursive: true)
        rightLeg.position.x *= -1
        rightLeg.name = "RightLeg"
        mannequin.addChild(rightLeg)

        return mannequin
    }

    private func bodyProportions(for gender: MannequinGender, bodyType: BodyType) -> MannequinProportions {
        var p = MannequinProportions()

        switch (gender, bodyType) {
        case (.female, .standard):
            p = MannequinProportions(height: 1.75, chestWidth: 0.35, chestDepth: 0.22, hipWidth: 0.37,
                                     torsoHeight: 0.65, headRadius: 0.09, armLength: 0.65, armRadius: 0.045,
                                     legLength: 0.85, legRadius: 0.06)
        case (.female, .petite):
            p = MannequinProportions(height: 1.60, chestWidth: 0.33, chestDepth: 0.21, hipWidth: 0.35,
                                     torsoHeight: 0.60, headRadius: 0.085, armLength: 0.60, armRadius: 0.042,
                                     legLength: 0.78, legRadius: 0.055)
        case (.female, .tall):
            p = MannequinProportions(height: 1.85, chestWidth: 0.37, chestDepth: 0.23, hipWidth: 0.39,
                                     torsoHeight: 0.68, headRadius: 0.095, armLength: 0.68, armRadius: 0.048,
                                     legLength: 0.90, legRadius: 0.065)
        case (.female, .plus):
            p = MannequinProportions(height: 1.70, chestWidth: 0.42, chestDepth: 0.28, hipWidth: 0.44,
                                     torsoHeight: 0.65, headRadius: 0.09, armLength: 0.63, armRadius: 0.055,
                                     legLength: 0.82, legRadius: 0.07)
        case (.male, .standard):
            p = MannequinProportions(height: 1.82, chestWidth: 0.38, chestDepth: 0.25, hipWidth: 0.35,
                                     torsoHeight: 0.70, headRadius: 0.095, armLength: 0.68, armRadius: 0.05,
                                     legLength: 0.88, legRadius: 0.065)
        case (.male, .athletic):
            p = MannequinProportions(height: 1.85, chestWidth: 0.42, chestDepth: 0.26, hipWidth: 0.36,
                                     torsoHeight: 0.72, headRadius: 0.095, armLength: 0.70, armRadius: 0.055,
                                     legLength: 0.90, legRadius: 0.07)
        }

        return p
    }

    private func applyMorphTargets(_ entity: Entity, measurements: BodyMeasurements) {
        // Apply morph targets to scale entity parts
        let scaleX = Float(measurements.chest) / 88.0 // Base reference
        let scaleY = Float(measurements.height) / 175.0
        let scaleZ = Float(measurements.waist) / 65.0

        entity.scale = [scaleX, scaleY, scaleZ]
    }

    private func createClothEntity(for mannequin: SpatialMannequin, fabric: SpatialFabric) async -> Entity {
        // Create cloth simulation entity draped over mannequin
        let clothEntity = Entity()
        clothEntity.name = "Cloth_\(fabric.name)"

        // Simple cloth mesh - in production would use particle simulation
        let clothMesh = MeshResource.generatePlane(width: 0.8, depth: 1.2)
        var clothMaterial = PhysicallyBasedMaterial()

        // Set fabric properties
        clothMaterial.baseColor = .init(tintColor: fabric.color)
        clothMaterial.roughness = fabric.roughness
        clothMaterial.metallic = fabric.metallic

        // Add normal map for fabric texture if available
        if let normalMap = fabric.normalMap {
            clothMaterial.normal = .init(texture: try? .load(normalMap))
        }

        let cloth = ModelEntity(mesh: clothMesh, materials: [clothMaterial])
        cloth.position.y = 0.9 // Chest height
        cloth.name = "ClothMesh"
        clothEntity.addChild(cloth)

        return clothEntity
    }

    // Vision Pro specific: Hand tracking for direct manipulation
    func startHandTracking() {
        // Hand tracking would be implemented via ARKit's HandTrackingProvider
        // Available in visionOS 2.0+
    }

    // Eye tracking for gaze-based selection
    func startEyeTracking() {
        // Eye tracking via ARKit's EyeTrackingProvider
    }
}

// Data models
struct SpatialMannequin: Identifiable, Codable {
    let id: UUID
    var name: String
    var gender: MannequinGender
    var bodyType: BodyType
    var measurements: BodyMeasurements
    var currentFabric: SpatialFabric?
    var morphTargets: [MorphTarget] = []

    init(name: String, gender: MannequinGender, bodyType: BodyType, measurements: BodyMeasurements) {
        self.id = UUID()
        self.name = name
        self.gender = gender
        self.bodyType = bodyType
        self.measurements = measurements
    }
}

enum MannequinGender: String, Codable, CaseIterable {
    case female = "female"
    case male = "male"
}

enum BodyType: String, Codable, CaseIterable {
    case standard = "standard"
    case petite = "petite"
    case tall = "tall"
    case plus = "plus"
    case athletic = "athletic"
}

struct BodyMeasurements: Codable {
    var height: Int // cm
    var chest: Int
    var waist: Int
    var hips: Int
}

struct MorphTarget: Codable {
    let name: String
    var value: Float // 0.0 - 1.0
}

struct SpatialFabric: Identifiable, Codable {
    let id: UUID
    var name: String
    var color: UIColor
    var roughness: Float
    var metallic: Float
    var normalMap: String? // Texture resource name
    var weight: Float // g/m²
    var stretch: Float // 0-1
    var drape: Float // 0-1

    init(name: String, color: UIColor, roughness: Float, metallic: Float, weight: Float, stretch: Float, drape: Float) {
        self.id = UUID()
        self.name = name
        self.color = color
        self.roughness = roughness
        self.metallic = metallic
        self.weight = weight
        self.stretch = stretch
        self.drape = drape
    }

    static let presets: [SpatialFabric] = [
        SpatialFabric(name: "Cotton", color: .white, roughness: 0.9, metallic: 0.0, weight: 150, stretch: 0.1, drape: 0.3),
        SpatialFabric(name: "Silk", color: .systemYellow, roughness: 0.1, metallic: 0.0, weight: 80, stretch: 0.05, drape: 0.9),
        SpatialFabric(name: "Denim", color: .systemBlue, roughness: 0.8, metallic: 0.0, weight: 350, stretch: 0.02, drape: 0.2),
        SpatialFabric(name: "Wool", color: .systemGray, roughness: 0.85, metallic: 0.0, weight: 250, stretch: 0.15, drape: 0.4),
        SpatialFabric(name: "Jersey", color: .systemPink, roughness: 0.7, metallic: 0.0, weight: 180, stretch: 0.3, drape: 0.6),
        SpatialFabric(name: "Chiffon", color: .systemPurple, roughness: 0.2, metallic: 0.0, weight: 50, stretch: 0.05, drape: 0.95)
    ]
}

struct MannequinProportions {
    var height: Float = 1.75
    var chestWidth: Float = 0.35
    var chestDepth: Float = 0.22
    var hipWidth: Float = 0.37
    var torsoHeight: Float = 0.65
    var headRadius: Float = 0.09
    var armLength: Float = 0.65
    var armRadius: Float = 0.045
    var legLength: Float = 0.85
    var legRadius: Float = 0.06
}
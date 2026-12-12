import Foundation
import RealityKit
import ARKit
import Combine
import SwiftUI
import os.log

// MARK: - Mannequin Manager

@MainActor
final class MannequinManager: ObservableObject {
    static let shared = MannequinManager()

    @Published var availableMannequins: [Mannequin] = []
    @Published var selectedMannequin: Mannequin?
    @Published var isLoading = false
    @Published var error: String?

    private let logger = Logger(subsystem: "com.atelierai", category: "MannequinManager")
    private var arView: ARView?
    private var mannequinEntities: [UUID: ModelEntity] = [:]
    private var clothSimulations: [UUID: ClothSimulation] = [:]

    private init() {
        loadBuiltInMannequins()
    }

    // MARK: - Public API

    func configureARView(_ arView: ARView) {
        self.arView = arView
        setupARSession()
    }

    func loadMannequin(_ mannequin: Mannequin) async -> ModelEntity? {
        if let cached = mannequinEntities[mannequin.id] {
            selectedMannequin = mannequin
            return cached
        }

        isLoading = true
        defer { isLoading = false }

        do {
            let entity = try await loadMannequinModel(mannequin)
            mannequinEntities[mannequin.id] = entity
            selectedMannequin = mannequin
            logger.info("Loaded mannequin: \(mannequin.name)")
            return entity
        } catch {
            self.error = "Failed to load mannequin: \(error.localizedDescription)"
            logger.error("Failed to load mannequin \(mannequin.name): \(error)")
            return nil
        }
    }

    func applyMorphTargets(_ targets: [MannequinMorphTarget: Float], to mannequinID: UUID) {
        guard let entity = mannequinEntities[mannequinID] else { return }

        for (target, value) in targets {
            if let morphTarget = entity.model?.mesh.contents.morphTargets.first(where: { $0.name == target.rawValue }) {
                morphTarget.weight = value
            }
        }
    }

    func applyBodyMeasurements(_ measurements: BodyMeasurements, to mannequinID: UUID) {
        let morphTargets = measurements.toMorphTargets()
        applyMorphTargets(morphTargets, to: mannequinID)
    }

    func simulateCloth(_ fabric: FabricProperties, on mannequinID: UUID, pattern: ClothPattern) async -> ModelEntity? {
        guard let mannequinEntity = mannequinEntities[mannequinID] else { return nil }

        let simulation = ClothSimulation(fabric: fabric, pattern: pattern)
        clothSimulations[mannequinID] = simulation

        do {
            let clothEntity = try await simulation.simulate(on: mannequinEntity)
            logger.info("Cloth simulation completed for mannequin: \(mannequinID)")
            return clothEntity
        } catch {
            self.error = "Cloth simulation failed: \(error.localizedDescription)"
            logger.error("Cloth simulation failed: \(error)")
            return nil
        }
    }

    func startARTryOn(mannequinID: UUID, fabric: FabricProperties, pattern: ClothPattern) async {
        guard let arView = arView,
              let mannequinEntity = mannequinEntities[mannequinID] else { return }

        do {
            let clothEntity = try await simulateCloth(fabric, on: mannequinID, pattern: pattern)

            let anchor = AnchorEntity(.plane(.horizontal, classification: .table, minimumBounds: [0.5, 0.5]))
            anchor.addChild(mannequinEntity.clone(recursive: true))
            if let cloth = clothEntity {
                anchor.addChild(cloth.clone(recursive: true))
            }

            arView.scene.anchors.append(anchor)
            logger.info("AR try-on session started")
        } catch {
            self.error = "AR try-on failed: \(error.localizedDescription)"
            logger.error("AR try-on failed: \(error)")
        }
    }

    func stopARTryOn() {
        arView?.scene.anchors.removeAll()
    }

    func captureSnapshot() -> UIImage? {
        guard let arView = arView else { return nil }
        return arView.snapshot()
    }

    // MARK: - Private Methods

    private func loadBuiltInMannequins() {
        availableMannequins = Mannequin.builtInMannequins
        selectedMannequin = availableMannequins.first
    }

    private func setupARSession() {
        let configuration = ARWorldTrackingConfiguration()
        configuration.planeDetection = [.horizontal, .vertical]
        configuration.environmentTexturing = .automatic
        configuration.sceneReconstruction = .meshWithClassification

        arView?.session.run(configuration, options: [.resetTracking, .removeExistingAnchors])
    }

    private func loadMannequinModel(_ mannequin: Mannequin) async throws -> ModelEntity {
        // Try to load from bundle first
        if let url = Bundle.main.url(forResource: mannequin.modelName, withExtension: "usdz", subdirectory: "Mannequins") {
            return try await ModelEntity.loadModel(contentsOf: url)
        }

        // Fallback to procedural generation
        return try generateProceduralMannequin(mannequin)
    }

    private func generateProceduralMannequin(_ mannequin: Mannequin) throws -> ModelEntity {
        let entity = ModelEntity()

        // Create base mesh for body type
        let mesh = try generateBodyMesh(for: mannequin.bodyType, gender: mannequin.gender)
        var material = PhysicallyBasedMaterial()
        material.baseColor = PhysicallyBasedMaterial.BaseColor(tint: .white.withAlphaComponent(0.8))
        material.roughness = 0.7
        material.metallic = 0.0

        let modelComponent = ModelComponent(mesh: mesh, materials: [material])
        entity.components.set(modelComponent)

        // Add morph targets for body measurements
        addMorphTargets(to: entity, for: mannequin.bodyType, gender: mannequin.gender)

        return entity
    }

    private func generateBodyMesh(for bodyType: MannequinBodyType, gender: MannequinGender) throws -> MeshResource {
        // Generate a basic human body mesh based on body type and gender
        // This is a simplified version - in production, use high-quality scanned meshes
        let height: Float
        let proportions: (chest: Float, waist: Float, hips: Float, shoulders: Float)

        switch (gender, bodyType) {
        case (.female, .standard):
            height = 1.75
            proportions = (0.88, 0.65, 0.92, 0.40)
        case (.female, .petite):
            height = 1.60
            proportions = (0.84, 0.62, 0.88, 0.38)
        case (.female, .tall):
            height = 1.85
            proportions = (0.92, 0.68, 0.96, 0.42)
        case (.female, .plus):
            height = 1.70
            proportions = (1.05, 0.90, 1.10, 0.45)
        case (.male, .standard):
            height = 1.82
            proportions = (0.96, 0.82, 0.94, 0.48)
        case (.male, .athletic):
            height = 1.85
            proportions = (1.05, 0.80, 0.96, 0.52)
        default:
            height = 1.75
            proportions = (0.88, 0.65, 0.92, 0.40)
        }

        // Create a simple capsule-based body for now
        // In production, replace with high-quality scanned meshes with morph targets
        var meshDescriptor = MeshResource.Contents()
        let torso = MeshResource.generateBox(size: [proportions.shoulders * 0.5, height * 0.35, proportions.chest * 0.25])
        meshDescriptor.models.append(torso.contents.models[0])

        return try MeshResource.generate(from: meshDescriptor)
    }

    private func addMorphTargets(to entity: ModelEntity, for bodyType: MannequinBodyType, gender: MannequinGender) {
        guard var model = entity.model else { return }

        // Add morph targets for key measurements
        let morphNames = [
            MannequinMorphTarget.height,
            .chest,
            .waist,
            .hips,
            .shoulders,
            .neck,
            .bicep,
            .thigh,
            .calf
        ]

        for name in morphNames {
            var morphTarget = MeshResource.MorphTarget()
            morphTarget.name = name.rawValue
            morphTarget.weight = 0.0
            // In production, populate with actual morph target data from scanned meshes
            model.mesh.contents.morphTargets.append(morphTarget)
        }

        entity.model = model
    }
}

// MARK: - Mannequin Model

struct Mannequin: Identifiable, Hashable {
    let id = UUID()
    let name: String
    let modelName: String
    let gender: MannequinGender
    let bodyType: MannequinBodyType
    let thumbnailName: String
    let measurements: BodyMeasurements
    let isBuiltIn: Bool

    static let builtInMannequins: [Mannequin] = [
        Mannequin(
            name: "Female Standard",
            modelName: "female_standard",
            gender: .female,
            bodyType: .standard,
            thumbnailName: "female_standard_thumb",
            measurements: BodyMeasurements.standardFemale,
            isBuiltIn: true
        ),
        Mannequin(
            name: "Female Petite",
            modelName: "female_petite",
            gender: .female,
            bodyType: .petite,
            thumbnailName: "female_petite_thumb",
            measurements: BodyMeasurements.petiteFemale,
            isBuiltIn: true
        ),
        Mannequin(
            name: "Female Tall",
            modelName: "female_tall",
            gender: .female,
            bodyType: .tall,
            thumbnailName: "female_tall_thumb",
            measurements: BodyMeasurements.tallFemale,
            isBuiltIn: true
        ),
        Mannequin(
            name: "Female Plus",
            modelName: "female_plus",
            gender: .female,
            bodyType: .plus,
            thumbnailName: "female_plus_thumb",
            measurements: BodyMeasurements.plusFemale,
            isBuiltIn: true
        ),
        Mannequin(
            name: "Male Standard",
            modelName: "male_standard",
            gender: .male,
            bodyType: .standard,
            thumbnailName: "male_standard_thumb",
            measurements: BodyMeasurements.standardMale,
            isBuiltIn: true
        ),
        Mannequin(
            name: "Male Athletic",
            modelName: "male_athletic",
            gender: .male,
            bodyType: .athletic,
            thumbnailName: "male_athletic_thumb",
            measurements: BodyMeasurements.athleticMale,
            isBuiltIn: true
        ),
    ]
}

enum MannequinGender: String, CaseIterable, Codable {
    case female = "female"
    case male = "male"
    case nonBinary = "non_binary"

    var displayName: String { rawValue.capitalized }
}

enum MannequinBodyType: String, CaseIterable, Codable {
    case standard = "standard"
    case petite = "petite"
    case tall = "tall"
    case plus = "plus"
    case athletic = "athletic"

    var displayName: String { rawValue.capitalized }
}

// MARK: - Morph Targets

enum MannequinMorphTarget: String, CaseIterable {
    case height = "height"
    case chest = "chest"
    case waist = "waist"
    case hips = "hips"
    case shoulders = "shoulders"
    case neck = "neck"
    case bicep = "bicep"
    case thigh = "thigh"
    case calf = "calf"
}

// MARK: - Body Measurements

struct BodyMeasurements: Codable, Hashable {
    var height: Float = 175 // cm
    var chest: Float = 88
    var waist: Float = 65
    var hips: Float = 92
    var shoulders: Float = 40
    var neck: Float = 34
    var bicep: Float = 28
    var thigh: Float = 52
    var calf: Float = 34

    static let standardFemale = BodyMeasurements(
        height: 175, chest: 88, waist: 65, hips: 92,
        shoulders: 40, neck: 34, bicep: 28, thigh: 52, calf: 34
    )

    static let petiteFemale = BodyMeasurements(
        height: 160, chest: 84, waist: 62, hips: 88,
        shoulders: 38, neck: 32, bicep: 26, thigh: 48, calf: 32
    )

    static let tallFemale = BodyMeasurements(
        height: 185, chest: 92, waist: 68, hips: 96,
        shoulders: 42, neck: 35, bicep: 30, thigh: 55, calf: 36
    )

    static let plusFemale = BodyMeasurements(
        height: 170, chest: 105, waist: 90, hips: 110,
        shoulders: 45, neck: 38, bicep: 36, thigh: 62, calf: 40
    )

    static let standardMale = BodyMeasurements(
        height: 182, chest: 96, waist: 82, hips: 94,
        shoulders: 48, neck: 38, bicep: 32, thigh: 54, calf: 36
    )

    static let athleticMale = BodyMeasurements(
        height: 185, chest: 105, waist: 80, hips: 96,
        shoulders: 52, neck: 40, bicep: 36, thigh: 58, calf: 38
    )

    func toMorphTargets() -> [MannequinMorphTarget: Float] {
        let base = BodyMeasurements.standardFemale
        return [
            .height: (height - base.height) / base.height,
            .chest: (chest - base.chest) / base.chest,
            .waist: (waist - base.waist) / base.waist,
            .hips: (hips - base.hips) / base.hips,
            .shoulders: (shoulders - base.shoulders) / base.shoulders,
            .neck: (neck - base.neck) / base.neck,
            .bicep: (bicep - base.bicep) / base.bicep,
            .thigh: (thigh - base.thigh) / base.thigh,
            .calf: (calf - base.calf) / base.calf
        ]
    }
}

// MARK: - Fabric Properties

struct FabricProperties: Codable {
    let name: String
    let weight: Float // g/m²
    let thickness: Float // mm
    let stretch: Float // 0-1
    let drape: Float // 0-1 (stiff to fluid)
    let friction: Float // 0-1
    let bendingStiffness: Float
    let shearStiffness: Float

    static let cotton = FabricProperties(name: "Cotton", weight: 150, thickness: 0.3, stretch: 0.05, drape: 0.4, friction: 0.6, bendingStiffness: 0.3, shearStiffness: 0.2)
    static let silk = FabricProperties(name: "Silk", weight: 80, thickness: 0.15, stretch: 0.03, drape: 0.9, friction: 0.3, bendingStiffness: 0.05, shearStiffness: 0.03)
    static let denim = FabricProperties(name: "Denim", weight: 350, thickness: 0.6, stretch: 0.02, drape: 0.2, friction: 0.7, bendingStiffness: 0.8, shearStiffness: 0.5)
    static let wool = FabricProperties(name: "Wool", weight: 250, thickness: 0.5, stretch: 0.15, drape: 0.5, friction: 0.5, bendingStiffness: 0.4, shearStiffness: 0.3)
    static let jersey = FabricProperties(name: "Jersey", weight: 180, thickness: 0.4, stretch: 0.3, drape: 0.7, friction: 0.4, bendingStiffness: 0.1, shearStiffness: 0.08)
    static let chiffon = FabricProperties(name: "Chiffon", weight: 50, thickness: 0.1, stretch: 0.02, drape: 0.95, friction: 0.2, bendingStiffness: 0.02, shearStiffness: 0.01)
}

// MARK: - Cloth Pattern

struct ClothPattern {
    let name: String
    let pieces: [PatternPiece]
    let seams: [Seam]

    struct PatternPiece: Codable, Identifiable {
        let id = UUID()
        let name: String
        let vertices: [SIMD2<Float>] // 2D pattern coordinates
        let uvCoordinates: [SIMD2<Float>]
        let fabricProperties: FabricProperties?
    }

    struct Seam: Codable {
        let pieceA: UUID
        let pieceB: UUID
        let edgeA: Int
        let edgeB: Int
        let seamType: SeamType
    }

    enum SeamType: String, Codable {
        case plain = "plain"
        case french = "french"
        case flatFel = "flat_fel"
        case overlock = "overlock"
    }
}

// MARK: - Cloth Simulation

final class ClothSimulation {
    let fabric: FabricProperties
    let pattern: ClothPattern
    private var particles: [ClothParticle] = []
    private var springs: [SpringConstraint] = []
    private let logger = Logger(subsystem: "com.atelierai", category: "ClothSimulation")

    init(fabric: FabricProperties, pattern: ClothPattern) {
        self.fabric = fabric
        self.pattern = pattern
        setupSimulation()
    }

    private func setupSimulation() {
        // Create particles from pattern pieces
        for piece in pattern.pieces {
            let pieceParticles = createParticles(for: piece)
            particles.append(contentsOf: pieceParticles)
            createSprings(for: pieceParticles, piece: piece)
        }

        // Create seam constraints
        for seam in pattern.seams {
            createSeamConstraints(seam)
        }
    }

    private func createParticles(for piece: ClothPattern.PatternPiece) -> [ClothParticle] {
        return piece.vertices.enumerated().map { index, vertex in
            ClothParticle(
                position: SIMD3<Float>(vertex.x, 0, vertex.y),
                mass: fabric.weight / 10000.0, // kg per particle
                isFixed: false
            )
        }
    }

    private func createSprings(for particles: [ClothParticle], piece: ClothPattern.PatternPiece) {
        // Structural springs (edges)
        for i in 0..<particles.count {
            for j in (i+1)..<particles.count {
                let dist = length(particles[j].position - particles[i].position)
                if dist < 0.05 { // Connect nearby vertices
                    springs.append(SpringConstraint(
                        particleA: i,
                        particleB: j,
                        restLength: dist,
                        stiffness: fabric.bendingStiffness * 1000,
                        damping: 0.1
                    ))
                }
            }
        }
    }

    private func createSeamConstraints(_ seam: ClothPattern.Seam) {
        // Find particles at seam edges and create constraints
        // Simplified implementation
    }

    func simulate(on mannequin: ModelEntity, iterations: Int = 60, timeStep: Float = 1/60) async throws -> ModelEntity {
        let mannequinBounds = mannequin.visualBounds(relativeTo: nil)
        let mannequinCenter = mannequinBounds.center

        // Run simulation
        for _ in 0..<iterations {
            stepSimulation(timeStep: timeStep, mannequinCenter: mannequinCenter)
        }

        // Create mesh from final particle positions
        return try createClothMesh()
    }

    private func stepSimulation(timeStep: Float, mannequinCenter: SIMD3<Float>) {
        // Apply gravity
        for i in particles.indices where !particles[i].isFixed {
            particles[i].velocity += SIMD3<Float>(0, -9.81, 0) * timeStep
        }

        // Solve constraints
        for _ in 0..<5 { // Constraint iterations
            for spring in springs {
                solveSpring(spring, timeStep: timeStep)
            }
        }

        // Collision with mannequin (simplified)
        for i in particles.indices where !particles[i].isFixed {
            let toCenter = particles[i].position - mannequinCenter
            let distance = length(toCenter)
            let mannequinRadius: Float = 0.2 // Approximate

            if distance < mannequinRadius {
                let normal = normalize(toCenter)
                particles[i].position = mannequinCenter + normal * mannequinRadius
                particles[i].velocity = reflect(particles[i].velocity, normal: normal) * fabric.friction
            }
        }

        // Integrate
        for i in particles.indices where !particles[i].isFixed {
            particles[i].position += particles[i].velocity * timeStep
            particles[i].velocity *= 0.99 // Air damping
        }
    }

    private func solveSpring(_ spring: SpringConstraint, timeStep: Float) {
        let pA = particles[spring.particleA]
        let pB = particles[spring.particleB]

        let delta = pB.position - pA.position
        let dist = length(delta)
        let diff = (dist - spring.restLength) / dist

        let force = delta * diff * spring.stiffness * timeStep
        let dampingForce = (pB.velocity - pA.velocity) * spring.damping * timeStep

        if !pA.isFixed {
            particles[spring.particleA].velocity += (force + dampingForce) / pA.mass
        }
        if !pB.isFixed {
            particles[spring.particleB].velocity -= (force + dampingForce) / pB.mass
        }
    }

    private func createClothMesh() throws -> ModelEntity {
        var meshDescriptor = MeshResource.Contents()

        var positions: [SIMD3<Float>] = []
        var normals: [SIMD3<Float>] = []
        var uvs: [SIMD2<Float>] = []
        var indices: [UInt32] = []

        for (i, particle) in particles.enumerated() {
            positions.append(particle.position)
            normals.append(SIMD3<Float>(0, 1, 0)) // Will be computed
            uvs.append(SIMD2<Float>(0, 0)) // Will be mapped from pattern
        }

        // Generate triangles from pattern connectivity (simplified)
        // In production, use proper triangulation

        let mesh = try MeshResource.generate(from: meshDescriptor)
        let entity = ModelEntity(mesh: mesh, materials: [createFabricMaterial()])

        return entity
    }

    private func createFabricMaterial() -> PhysicallyBasedMaterial {
        var material = PhysicallyBasedMaterial()
        material.baseColor = PhysicallyBasedMaterial.BaseColor(tint: .white)
        material.roughness = 0.8 - fabric.drape * 0.5
        material.metallic = 0.0
        return material
    }
}

// MARK: - Cloth Particle

struct ClothParticle {
    var position: SIMD3<Float>
    var velocity: SIMD3<Float> = .zero
    var mass: Float
    var isFixed: Bool
}

// MARK: - Spring Constraint

struct SpringConstraint {
    let particleA: Int
    let particleB: Int
    let restLength: Float
    let stiffness: Float
    let damping: Float
}

// MARK: - Logger Extension

private let logger = OSLog(subsystem: "com.atelierai", category: "MannequinManager")

extension OSLog {
    func info(_ message: String) {
        os_log("%{public}@", log: self, type: .info, message)
    }

    func error(_ message: String) {
        os_log("%{public}@", log: self, type: .error, message)
    }
}
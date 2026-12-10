import SwiftUI
import RealityKit
import ARKit

// MARK: - Mannequin View

struct MannequinView: View {
    @EnvironmentObject var environment: AppEnvironment
    @StateObject private var manager = MannequinManager.shared
    @State private var selectedMannequin: Mannequin?
    @State private var showingMannequinPicker = false
    @State private var showingMeasurements = false
    @State private var bodyMeasurements = BodyMeasurements()
    @State private var selectedFabric: FabricProperties = .cotton
    @State private var selectedPattern: ClothPattern = .basicTee
    @State private var isSimulating = false
    @State private var arMode = false

    var body: some View {
        NavigationStack {
            ZStack {
                if let mannequin = selectedMannequin ?? manager.selectedMannequin {
                    Mannequin3DView(
                        mannequin: mannequin,
                        measurements: $bodyMeasurements,
                        fabric: selectedFabric,
                        pattern: selectedPattern,
                        isSimulating: $isSimulating,
                        arMode: $arMode
                    )
                    .onAppear {
                        selectedMannequin = mannequin
                        bodyMeasurements = mannequin.measurements
                        Task {
                            await manager.loadMannequin(mannequin)
                        }
                    }
                } else {
                    MannequinSelectionView(onSelect: { mannequin in
                        selectedMannequin = mannequin
                    })
                }
            }
            .navigationTitle("3D Mannequin")
            .toolbar {
                ToolbarItemGroup(placement: .primaryAction) {
                    if selectedMannequin != nil {
                        Button(action: { showingMannequinPicker = true }) {
                            Label("Change Mannequin", systemImage: "figure.stand")
                        }

                        Button(action: { showingMeasurements = true }) {
                            Label("Measurements", systemImage: "ruler")
                        }

                        Menu {
                            Picker("Fabric", selection: $selectedFabric) {
                                ForEach(FabricProperties.presets, id: \.name) { fabric in
                                    Text(fabric.name).tag(fabric)
                                }
                            }

                            Picker("Pattern", selection: $selectedPattern) {
                                ForEach(ClothPattern.presets, id: \.name) { pattern in
                                    Text(pattern.name).tag(pattern)
                                }
                            }
                        } label: {
                            Label("Cloth", systemImage: "square.grid.2x2")
                        }

                        Button(action: { Task { await simulateCloth() } }) {
                            Label("Simulate", systemImage: "play.circle")
                        }
                        .disabled(isSimulating)

                        Button(action: { arMode.toggle() }) {
                            Label(arMode ? "Exit AR" : "AR Try-On", systemImage: arMode ? "arkit" : "arkit")
                        }
                    }
                }
            }
            .sheet(isPresented: $showingMannequinPicker) {
                MannequinPickerView(selectedMannequin: $selectedMannequin)
            }
            .sheet(isPresented: $showingMeasurements) {
                MeasurementsEditorView(measurements: $bodyMeasurements, mannequin: selectedMannequin)
            }
        }
    }

    private func simulateCloth() async {
        guard let mannequin = selectedMannequin else { return }
        isSimulating = true
        defer { isSimulating = false }

        // Apply measurements to mannequin
        manager.applyBodyMeasurements(bodyMeasurements, to: mannequin.id)

        // Simulate cloth
        _ = await manager.simulateCloth(selectedFabric, on: mannequin.id, pattern: selectedPattern)
    }
}

// MARK: - Mannequin 3D View

struct Mannequin3DView: UIViewRepresentable {
    let mannequin: Mannequin
    @Binding var measurements: BodyMeasurements
    let fabric: FabricProperties
    let pattern: ClothPattern
    @Binding var isSimulating: Bool
    @Binding var arMode: Bool

    func makeUIView(context: Context) -> ARView {
        let arView = ARView(frame: .zero, cameraMode: .ar, automaticallyConfigureSession: false)
        arView.environment.background = .color(.systemBackground)
        arView.renderOptions = [.disablePersonOcclusion, .disableDepthOfField, .disableMotionBlur]
        arView.cameraMode = arMode ? .ar : .nonAR

        // Add lighting
        let lightAnchor = AnchorEntity()
        let directionalLight = DirectionalLight()
        directionalLight.light.color = .white
        directionalLight.light.intensity = 2000
        directionalLight.orientation = simd_quatf(angle: -.pi/4, axis: [1, 0, 0])
        lightAnchor.addChild(directionalLight)
        arView.scene.addAnchor(lightAnchor)

        // Ambient light
        let ambientLight = AnchorEntity()
        let ambient = AmbientLight()
        ambient.light.color = .white
        ambient.light.intensity = 500
        ambientLight.addChild(ambient)
        arView.scene.addAnchor(ambientLight)

        context.coordinator.arView = arView
        context.coordinator.mannequin = mannequin
        context.coordinator.measurements = measurements
        context.coordinator.fabric = fabric
        context.coordinator.pattern = pattern

        Task {
            await context.coordinator.loadMannequin()
        }

        return arView
    }

    func updateUIView(_ uiView: ARView, context: Context) {
        uiView.cameraMode = arMode ? .ar : .nonAR
        context.coordinator.measurements = measurements
        context.coordinator.fabric = fabric
        context.coordinator.pattern = pattern

        if context.coordinator.needsMorphUpdate {
            context.coordinator.updateMorphTargets()
        }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    final class Coordinator {
        var arView: ARView?
        var mannequin: Mannequin?
        var measurements: BodyMeasurements = BodyMeasurements()
        var fabric: FabricProperties = .cotton
        var pattern: ClothPattern = .basicTee
        var mannequinEntity: ModelEntity?
        var clothEntity: ModelEntity?
        var needsMorphUpdate = false
        let manager = MannequinManager.shared

        func loadMannequin() async {
            guard let mannequin = mannequin,
                  let arView = arView else { return }

            mannequinEntity = await manager.loadMannequin(mannequin)

            if let entity = mannequinEntity {
                let anchor = AnchorEntity(world: [0, 0, -1])
                anchor.addChild(entity)
                arView.scene.addAnchor(anchor)

                // Fit to view
                let bounds = entity.visualBounds(relativeTo: nil)
                let camera = PerspectiveCamera()
                camera.fieldOfViewInDegrees = 45
                let cameraEntity = Entity()
                cameraEntity.addChild(camera)
                cameraEntity.position = [0, bounds.center.y, bounds.extents.z * 2.5]
                cameraEntity.look(at: bounds.center, from: cameraEntity.position, relativeTo: nil)
                anchor.addChild(cameraEntity)
            }
        }

        func updateMorphTargets() {
            guard let mannequin = mannequin,
                  let entity = mannequinEntity else { return }

            manager.applyBodyMeasurements(measurements, to: mannequin.id)
            needsMorphUpdate = false
        }

        func simulateCloth() async {
            guard let mannequin = mannequin else { return }

            clothEntity = await manager.simulateCloth(fabric, on: mannequin.id, pattern: pattern)

            if let cloth = clothEntity,
               let anchor = arView?.scene.anchors.first {
                // Remove old cloth
                anchor.children.forEach { child in
                    if child != mannequinEntity {
                        child.removeFromParent()
                    }
                }
                anchor.addChild(cloth)
            }
        }
    }
}

// MARK: - Mannequin Selection View

struct MannequinSelectionView: View {
    let onSelect: (Mannequin) -> Void

    var body: some View {
        VStack(spacing: 24) {
            Image(systemName: "figure.stand")
                .font(.system(size: 80))
                .foregroundStyle(.accent)

            Text("Select a Mannequin")
                .font(.title2.bold())

            Text("Choose a body type to start designing in 3D")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 16) {
                    ForEach(Mannequin.builtInMannequins) { mannequin in
                        MannequinCard(mannequin: mannequin) {
                            onSelect(mannequin)
                        }
                    }
                }
                .padding(.horizontal)
            }
        }
        .padding(40)
    }
}

struct MannequinCard: View {
    let mannequin: Mannequin
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 12) {
                RoundedRectangle(cornerRadius: 12)
                    .fill(Color.gray.opacity(0.2))
                    .frame(width: 120, height: 160)
                    .overlay {
                        Image(systemName: "figure.stand")
                            .font(.system(size: 40))
                            .foregroundStyle(.secondary)
                    }

                VStack(spacing: 4) {
                    Text(mannequin.name)
                        .font(.headline)
                    Text("\(mannequin.gender.displayName) • \(mannequin.bodyType.displayName)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .frame(width: 140)
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Mannequin Picker View

struct MannequinPickerView: View {
    @Binding var selectedMannequin: Mannequin?
    @Environment(\.dismiss) var dismiss

    var body: some View {
        NavigationStack {
            List {
                ForEach(Mannequin.builtInMannequins) { mannequin in
                    Button(action: {
                        selectedMannequin = mannequin
                        dismiss()
                    }) {
                        HStack(spacing: 16) {
                            RoundedRectangle(cornerRadius: 8)
                                .fill(Color.gray.opacity(0.2))
                                .frame(width: 60, height: 80)
                                .overlay {
                                    Image(systemName: "figure.stand")
                                        .foregroundStyle(.secondary)
                                }

                            VStack(alignment: .leading, spacing: 4) {
                                Text(mannequin.name)
                                    .font(.headline)
                                Text("\(mannequin.gender.displayName) • \(mannequin.bodyType.displayName)")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }

                            Spacer()

                            if selectedMannequin?.id == mannequin.id {
                                Image(systemName: "checkmark.circle.fill")
                                    .foregroundStyle(.accent)
                            }
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
            .navigationTitle("Select Mannequin")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}

// MARK: - Measurements Editor View

struct MeasurementsEditorView: View {
    @Binding var measurements: BodyMeasurements
    let mannequin: Mannequin?
    @Environment(\.dismiss) var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section("Body Measurements") {
                    MeasurementRow(title: "Height", value: $measurements.height, unit: "cm", range: 140...220)
                    MeasurementRow(title: "Chest", value: $measurements.chest, unit: "cm", range: 60...150)
                    MeasurementRow(title: "Waist", value: $measurements.waist, unit: "cm", range: 50...150)
                    MeasurementRow(title: "Hips", value: $measurements.hips, unit: "cm", range: 60...160)
                    MeasurementRow(title: "Shoulders", value: $measurements.shoulders, unit: "cm", range: 30...70)
                    MeasurementRow(title: "Neck", value: $measurements.neck, unit: "cm", range: 25...50)
                    MeasurementRow(title: "Bicep", value: $measurements.bicep, unit: "cm", range: 20...50)
                    MeasurementRow(title: "Thigh", value: $measurements.thigh, unit: "cm", range: 35...80)
                    MeasurementRow(title: "Calf", value: $measurements.calf, unit: "cm", range: 25...55)
                }

                Section {
                    Button("Apply to Mannequin") {
                        if let mannequin = mannequin {
                            MannequinManager.shared.applyBodyMeasurements(measurements, to: mannequin.id)
                        }
                    }
                    .frame(maxWidth: .infinity)
                }

                Section {
                    Button("Reset to Default") {
                        measurements = mannequin?.measurements ?? BodyMeasurements.standardFemale
                    }
                    .foregroundStyle(.red)
                }
            }
            .navigationTitle("Measurements")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}

struct MeasurementRow: View {
    let title: String
    @Binding var value: Float
    let unit: String
    let range: ClosedRange<Float>

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(title)
                Spacer()
                Text("\(Int(value)) \(unit)")
                    .font(.caption.monospaced())
                    .foregroundStyle(.secondary)
            }

            Slider(value: $value, in: range, step: 0.5)
        }
    }
}

// MARK: - Presets

extension FabricProperties {
    static let presets: [FabricProperties] = [.cotton, .silk, .denim, .wool, .jersey, .chiffon]
}

extension ClothPattern {
    static let basicTee = ClothPattern(
        name: "Basic Tee",
        pieces: [
            ClothPattern.PatternPiece(
                name: "Front",
                vertices: [
                    SIMD2<Float>(0.1, 0.1), SIMD2<Float>(0.4, 0.1),
                    SIMD2<Float>(0.4, 0.6), SIMD2<Float>(0.1, 0.6)
                ],
                uvCoordinates: Array(repeating: SIMD2<Float>(0, 0), count: 4)
            ),
            ClothPattern.PatternPiece(
                name: "Back",
                vertices: [
                    SIMD2<Float>(0.6, 0.1), SIMD2<Float>(0.9, 0.1),
                    SIMD2<Float>(0.9, 0.6), SIMD2<Float>(0.6, 0.6)
                ],
                uvCoordinates: Array(repeating: SIMD2<Float>(0, 0), count: 4)
            ),
            ClothPattern.PatternPiece(
                name: "Sleeve",
                vertices: [
                    SIMD2<Float>(0.2, 0.7), SIMD2<Float>(0.5, 0.7),
                    SIMD2<Float>(0.5, 0.9), SIMD2<Float>(0.2, 0.9)
                ],
                uvCoordinates: Array(repeating: SIMD2<Float>(0, 0), count: 4)
            )
        ],
        seams: []
    )

    static let presets: [ClothPattern] = [.basicTee]
}
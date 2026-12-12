import SwiftUI
import RealityKit

struct SpatialMannequinView: View {
    @EnvironmentObject var appModel: SpatialAppModel
    @State private var showingMannequinPicker = false
    @State private var showingFabricPicker = false
    @State private var showingMeasurements = false
    @State private var isPlacing = false
    @State private var placementAnchor: AnchorEntity?

    var body: some View {
        ZStack {
            // RealityView for mannequins
            RealityView { content in
                appModel.mannequinManager.immersiveContent = Entity()
                content.add(appModel.mannequinManager.immersiveContent!)
            } update: { content in
                // Update mannequin positions, animations
            }
            .gesture(spatialTapGesture)

            // Toolbar
            VStack {
                HStack {
                    Spacer()
                    SpatialMannequinToolbar(
                        selectedMannequin: $appModel.mannequinManager.selectedMannequin,
                        showingMannequinPicker: $showingMannequinPicker,
                        showingFabricPicker: $showingFabricPicker,
                        showingMeasurements: $showingMeasurements,
                        isPlacing: $isPlacing,
                        onPlace: { startPlacement() }
                    )
                    .padding()
                }
                Spacer()
            }

            // Mannequin picker sheet
            if showingMannequinPicker {
                SpatialMannequinPicker(
                    mannequins: appModel.mannequinManager.mannequins,
                    selectedMannequin: $appModel.mannequinManager.selectedMannequin,
                    isPresented: $showingMannequinPicker
                )
            }

            // Fabric picker sheet
            if showingFabricPicker {
                SpatialFabricPicker(
                    fabrics: SpatialFabric.presets,
                    selectedFabric: Binding(
                        get: { appModel.mannequinManager.selectedMannequin?.currentFabric },
                        set: { appModel.mannequinManager.selectedMannequin?.currentFabric = $0 }
                    ),
                    isPresented: $showingFabricPicker
                )
            }

            // Measurements panel
            if showingMeasurements, let mannequin = appModel.mannequinManager.selectedMannequin {
                SpatialMeasurementsPanel(mannequin: mannequin, isPresented: $showingMeasurements)
            }

            // Placement indicator
            if isPlacing {
                SpatialPlacementIndicator(isPlacing: $isPlacing, onConfirm: { position in
                    confirmPlacement(at: position)
                })
            }
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button("Enter Immersive Space") {
                        // Open immersive space
                    }
                } label: {
                    Label("Options", systemImage: "ellipsis.circle")
                }
            }
        }
    }

    var spatialTapGesture: some Gesture {
        SpatialTapGesture()
            .onEnded { value in
                if isPlacing {
                    confirmPlacement(at: value.location3D)
                }
            }
    }

    private func startPlacement() {
        guard appModel.mannequinManager.selectedMannequin != nil else { return }
        isPlacing = true
    }

    private func confirmPlacement(at position: SIMD3<Float>) {
        guard let mannequin = appModel.mannequinManager.selectedMannequin else { return }
        Task {
            if let entity = await appModel.mannequinManager.placeMannequin(mannequin, at: position) {
                appModel.mannequinManager.immersiveContent?.addChild(entity)
            }
        }
        isPlacing = false
    }
}

struct SpatialMannequinToolbar: View {
    @Binding var selectedMannequin: SpatialMannequin?
    @Binding var showingMannequinPicker: Bool
    @Binding var showingFabricPicker: Bool
    @Binding var showingMeasurements: Bool
    @Binding var isPlacing: Bool
    let onPlace: () -> Void

    var body: some View {
        HStack(spacing: 16) {
            // Mannequin selector
            Button(action: { showingMannequinPicker = true }) {
                HStack {
                    Image(systemName: "figure.stand")
                    Text(selectedMannequin?.name ?? "Select Mannequin")
                }
            }
            .buttonStyle(.bordered)
            .disabled(isPlacing)

            // Fabric selector
            Button(action: { showingFabricPicker = true }) {
                HStack {
                    Image(systemName: "square.grid.2x2")
                    Text(selectedMannequin?.currentFabric?.name ?? "Select Fabric")
                }
            }
            .buttonStyle(.bordered)
            .disabled(selectedMannequin == nil || isPlacing)

            // Measurements
            Button(action: { showingMeasurements = true }) {
                Image(systemName: "ruler")
            }
            .buttonStyle(.bordered)
            .disabled(selectedMannequin == nil)

            // Place button
            Button(action: onPlace) {
                Label("Place", systemImage: "plus.viewfinder")
            }
            .buttonStyle(.borderedProminent)
            .disabled(selectedMannequin == nil || isPlacing)

            Spacer()
        }
        .padding()
        .background(.ultraThinMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }
}

struct SpatialMannequinPicker: View {
    let mannequins: [SpatialMannequin]
    @Binding var selectedMannequin: SpatialMannequin?
    @Binding var isPresented: Bool

    var body: some View {
        NavigationStack {
            List {
                ForEach(mannequins) { mannequin in
                    Button(action: {
                        selectedMannequin = mannequin
                        isPresented = false
                    }) {
                        HStack {
                            Image(systemName: mannequin.gender == .female ? "figure.dress.line.vertical" : "figure.stand")
                                .foregroundStyle(mannequin.gender == .female ? .pink : .blue)
                            VStack(alignment: .leading) {
                                Text(mannequin.name)
                                    .font(.headline)
                                Text("\(mannequin.bodyType.rawValue.capitalized) • \(mannequin.measurements.height)cm")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            if selectedMannequin?.id == mannequin.id {
                                Image(systemName: "checkmark.circle.fill")
                                    .foregroundStyle(.accentColor)
                            }
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
            .navigationTitle("Select Mannequin")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { isPresented = false }
                }
            }
        }
        .frame(width: 400, height: 500)
    }
}

struct SpatialFabricPicker: View {
    let fabrics: [SpatialFabric]
    @Binding var selectedFabric: SpatialFabric?
    @Binding var isPresented: Bool

    var body: some View {
        NavigationStack {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 120))], spacing: 20) {
                ForEach(fabrics) { fabric in
                    Button(action: {
                        selectedFabric = fabric
                        isPresented = false
                    }) {
                        VStack(spacing: 12) {
                            Circle()
                                .fill(Color(fabric.color))
                                .frame(width: 80, height: 80)
                                .overlay {
                                    if selectedFabric?.id == fabric.id {
                                        Circle().stroke(Color.primary, lineWidth: 3)
                                    }
                                }
                                .shadow(radius: 2)

                            Text(fabric.name)
                                .font(.caption)

                            HStack(spacing: 12) {
                                Label("\(Int(fabric.roughness * 100))%", systemImage: "circle.lefthalf.filled")
                                Label("\(Int(fabric.drape * 100))%", systemImage: "arrow.down")
                            }
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                        }
                        .frame(width: 120)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding()
            .navigationTitle("Select Fabric")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { isPresented = false }
                }
            }
        }
        .frame(width: 450, height: 500)
    }
}

struct SpatialMeasurementsPanel: View {
    let mannequin: SpatialMannequin
    @Binding var isPresented: Bool

    var body: some View {
        NavigationStack {
            Form {
                Section("Body Measurements") {
                    MeasurementRow(label: "Height", value: "\(mannequin.measurements.height) cm")
                    MeasurementRow(label: "Chest", value: "\(mannequin.measurements.chest) cm")
                    MeasurementRow(label: "Waist", value: "\(mannequin.measurements.waist) cm")
                    MeasurementRow(label: "Hips", value: "\(mannequin.measurements.hips) cm")
                }

                Section("Morph Targets") {
                    ForEach(mannequin.morphTargets) { target in
                        HStack {
                            Text(target.name)
                            Spacer()
                            Slider(value: Binding(
                                get: { target.value },
                                set: { _ in } // Read-only in this view
                            ), in: 0...1)
                            .frame(width: 150)
                            Text("\(Int(target.value * 100))%")
                        }
                    }
                }
            }
            .navigationTitle("\(mannequin.name) Measurements")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { isPresented = false }
                }
            }
        }
        .frame(width: 400, height: 500)
    }
}

struct MeasurementRow: View {
    let label: String
    let value: String

    var body: some View {
        HStack {
            Text(label)
            Spacer()
            Text(value)
                .font(.system(.body, design: .monospaced))
                .foregroundStyle(.secondary)
        }
    }
}

struct SpatialPlacementIndicator: View {
    @Binding var isPlacing: Bool
    let onConfirm: (SIMD3<Float>) -> Void

    @State private var pulse = false

    var body: some View {
        VStack {
            Spacer()
            HStack {
                Spacer()
                VStack(spacing: 16) {
                    Image(systemName: "viewfinder")
                        .font(.system(size: 60))
                        .foregroundStyle(.white)
                        .scaleEffect(pulse ? 1.2 : 1.0)
                        .animation(.easeInOut(duration: 1).repeatForever(), value: pulse)
                        .onAppear { pulse = true }

                    Text("Tap to place mannequin")
                        .font(.headline)
                        .foregroundStyle(.white)

                    Button("Cancel") {
                        isPlacing = false
                    }
                    .buttonStyle(.bordered)
                    .tint(.white)
                }
                .padding(40)
                .background(.black.opacity(0.7))
                .clipShape(RoundedRectangle(cornerRadius: 20))
                Spacer()
            }
            Spacer()
        }
        .background(.black.opacity(0.3))
        .ignoresSafeArea()
    }
}
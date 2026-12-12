import SwiftUI
import RealityKit
import RealityKitContent

struct SpatialCanvasView: View {
    @EnvironmentObject var appModel: SpatialAppModel
    @State private var showingToolPanel = true
    @State private var showingLayerPanel = true
    @State private var showingColorPicker = false

    var body: some View {
        ZStack {
            // RealityView for volumetric canvas
            RealityView { content in
                appModel.spatialRenderer.setupCanvas(
                    in: content,
                    size: appModel.canvasSize * 1000 // Convert to points
                )
            }
            .gesture(spatialDragGesture)
            .gesture(spatialMagnificationGesture)

            // UI Panels
            VStack {
                HStack {
                    if showingToolPanel {
                        SpatialToolPanel(
                            selectedTool: $appModel.selectedTool,
                            brushSize: $appModel.brushSize,
                            brushOpacity: $appModel.brushOpacity,
                            currentColor: $appModel.currentColor,
                            showingColorPicker: $showingColorPicker
                        )
                        .transition(.move(edge: .leading))
                    }
                    Spacer()
                }
                Spacer()
            }

            VStack {
                Spacer()
                HStack {
                    Spacer()
                    if showingLayerPanel {
                        SpatialLayerPanel(
                            layers: $appModel.layers,
                            selectedLayerID: $appModel.selectedLayerID,
                            onToggleVisibility: { layer in
                                appModel.toggleLayerVisibility(layer)
                            },
                            onSetOpacity: { layer, opacity in
                                appModel.setLayerOpacity(layer, opacity: opacity)
                            },
                            onDelete: { layer in
                                appModel.deleteLayer(layer)
                            },
                            onAddLayer: {
                                appModel.addLayer(name: "Layer \(appModel.layers.count + 1)")
                            }
                        )
                        .transition(.move(edge: .trailing))
                    }
                }
            }

            // Color picker sheet
            if showingColorPicker {
                SpatialColorPicker(color: $appModel.currentColor, isPresented: $showingColorPicker)
            }
        }
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button(action: { showingToolPanel.toggle() }) {
                    Label("Tools", systemImage: "paintbrush")
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button(action: { showingLayerPanel.toggle() }) {
                    Label("Layers", systemImage: "square.3.layers.3d")
                }
            }
        }
    }

    var spatialDragGesture: some Gesture {
        SpatialDragGesture()
            .onChanged { value in
                let location = value.location3D
                if value.isFirstTouch {
                    appModel.startStroke(at: location, pressure: Float(value.pressure))
                } else {
                    appModel.continueStroke(at: location, pressure: Float(value.pressure))
                }
            }
            .onEnded { value in
                let location = value.location3D
                appModel.endStroke(at: location, pressure: Float(value.pressure))
            }
    }

    var spatialMagnificationGesture: some Gesture {
        MagnificationGesture3D()
            .onChanged { value in
                // Handle 3D zoom/pan
            }
    }
}

struct SpatialToolPanel: View {
    @Binding var selectedTool: SpatialDrawingTool
    @Binding var brushSize: Float
    @Binding var brushOpacity: Float
    @Binding var currentColor: UIColor
    @Binding var showingColorPicker: Bool

    var body: some View {
        VStack(spacing: 20) {
            Text("Tools")
                .font(.headline)
                .frame(maxWidth: .infinity, alignment: .leading)

            // Tool selection
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 70))], spacing: 12) {
                ForEach(SpatialDrawingTool.allCases) { tool in
                    SpatialToolButton(
                        tool: tool,
                        isSelected: selectedTool == tool,
                        action: { selectedTool = tool }
                    )
                }
            }

            Divider()

            // Brush size
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("Size")
                    Spacer()
                    Text("\(Int(brushSize * 1000))mm")
                        .font(.caption.monospaced())
                        .foregroundStyle(.secondary)
                }
                Slider(value: $brushSize, in: 0.001...0.05)
                    .accessibilityLabel("Brush size")
            }

            // Brush opacity
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("Opacity")
                    Spacer()
                    Text("\(Int(brushOpacity * 100))%")
                        .font(.caption.monospaced())
                        .foregroundStyle(.secondary)
                }
                Slider(value: $brushOpacity, in: 0...1)
                    .accessibilityLabel("Brush opacity")
            }

            Divider()

            // Color picker button
            Button(action: { showingColorPicker = true }) {
                HStack {
                    Circle()
                        .fill(Color(currentColor))
                        .frame(width: 24, height: 24)
                    Text("Color")
                    Spacer()
                    Image(systemName: "chevron.right")
                }
            }
            .buttonStyle(.bordered)

            Spacer()
        }
        .padding()
        .frame(width: 280)
        .background(.ultraThinMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 20))
        .padding()
    }
}

struct SpatialToolButton: View {
    let tool: SpatialDrawingTool
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 8) {
                Image(systemName: tool.systemImage)
                    .font(.title)
                Text(tool.displayName)
                    .font(.caption)
            }
            .frame(width: 70, height: 70)
            .background(isSelected ? Color.accentColor.opacity(0.3) : Color.gray.opacity(0.1))
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .overlay {
                if isSelected {
                    RoundedRectangle(cornerRadius: 12)
                        .stroke(Color.accentColor, lineWidth: 2)
                }
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(tool.displayName) tool")
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    }
}

struct SpatialLayerPanel: View {
    @Binding var layers: [SpatialCanvasLayer]
    @Binding var selectedLayerID: UUID?
    let onToggleVisibility: (SpatialCanvasLayer) -> Void
    let onSetOpacity: (SpatialCanvasLayer, Float) -> Void
    let onDelete: (SpatialCanvasLayer) -> Void
    let onAddLayer: () -> Void

    var body: some View {
        VStack(spacing: 16) {
            HStack {
                Text("Layers")
                    .font(.headline)
                Spacer()
                Button(action: onAddLayer) {
                    Image(systemName: "plus")
                }
                .buttonStyle(.bordered)
            }

            ForEach(layers.reversed()) { layer in
                SpatialLayerRow(
                    layer: layer,
                    isSelected: selectedLayerID == layer.id,
                    onSelect: { selectedLayerID = layer.id },
                    onToggleVisibility: { onToggleVisibility(layer) },
                    onOpacityChange: { opacity in onSetOpacity(layer, opacity) },
                    onDelete: { onDelete(layer) }
                )
            }

            Spacer()
        }
        .padding()
        .frame(width: 280)
        .background(.ultraThinMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 20))
        .padding()
    }
}

struct SpatialLayerRow: View {
    let layer: SpatialCanvasLayer
    let isSelected: Bool
    let onSelect: () -> Void
    let onToggleVisibility: () -> Void
    let onOpacityChange: (Float) -> Void
    let onDelete: () -> Void

    @State private var showingOpacity = false

    var body: some View {
        HStack(spacing: 12) {
            Button(action: onSelect) {
                HStack {
                    Image(systemName: layer.isVisible ? "eye.fill" : "eye.slash.fill")
                        .foregroundStyle(layer.isVisible ? .primary : .secondary)
                        .onTapGesture { onToggleVisibility() }

                    Text(layer.name)
                        .font(.subheadline)
                        .lineLimit(1)

                    Spacer()

                    Text("\(layer.strokes.count)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(isSelected ? Color.accentColor.opacity(0.2) : Color.clear)
                .clipShape(RoundedRectangle(cornerRadius: 8))
            }
            .buttonStyle(.plain)

            Button(action: { showingOpacity.toggle() }) {
                Image(systemName: "slider.horizontal.3")
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .popover(isPresented: $showingOpacity) {
                VStack(spacing: 16) {
                    Text("Opacity")
                        .font(.headline)
                    Slider(value: Binding(
                        get: { layer.opacity },
                        set: { onOpacityChange($0) }
                    ), in: 0...1)
                    .frame(width: 200)
                    Text("\(Int(layer.opacity * 100))%")
                        .font(.caption.monospaced())
                }
                .padding()
                .frame(width: 250)
            }

            Button(role: .destructive, action: onDelete) {
                Image(systemName: "trash")
                    .foregroundStyle(.red)
            }
            .buttonStyle(.plain)
            .opacity(isSelected ? 1 : 0)
        }
    }
}

struct SpatialColorPicker: View {
    @Binding var color: UIColor
    @Binding var isPresented: Bool

    let presetColors: [UIColor] = [
        .black, .white, .red, .blue, .green, .yellow,
        .orange, .purple, .pink, .brown, .gray, .cyan,
        .magenta, .systemPink, .systemTeal, .systemIndigo
    ]

    var body: some View {
        NavigationStack {
            VStack(spacing: 24) {
                ColorPicker("Custom Color", selection: Binding(
                    get: { Color(color) },
                    set: { color = UIColor($0) }
                ))
                .labelsHidden()
                .padding()

                LazyVGrid(columns: [GridItem(.adaptive(minimum: 50))], spacing: 12) {
                    ForEach(presetColors, id: \.self) { presetColor in
                        Circle()
                            .fill(Color(presetColor))
                            .frame(width: 50, height: 50)
                            .overlay {
                                if UIColor(Color(presetColor)).cgColor == color.cgColor {
                                    Circle().stroke(Color.primary, lineWidth: 3)
                                }
                            }
                            .onTapGesture {
                                color = presetColor
                            }
                    }
                }
                .padding()

                Spacer()
            }
            .navigationTitle("Color")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { isPresented = false }
                }
            }
        }
        .frame(width: 350, height: 450)
    }
}

// Immersive space view
struct ImmersiveCanvasView: View {
    @EnvironmentObject var appModel: SpatialAppModel

    var body: some View {
        RealityView { content in
            appModel.spatialRenderer.setupCanvas(
                in: content,
                size: appModel.canvasSize * 1000,
                position: [0, -0.5, -1.0] // Position in front of user
            )
        }
        .gesture(immersiveDragGesture)
    }

    var immersiveDragGesture: some Gesture {
        SpatialDragGesture()
            .onChanged { value in
                let location = value.location3D
                if value.isFirstTouch {
                    appModel.startStroke(at: location, pressure: Float(value.pressure))
                } else {
                    appModel.continueStroke(at: location, pressure: Float(value.pressure))
                }
            }
            .onEnded { value in
                let location = value.location3D
                appModel.endStroke(at: location, pressure: Float(value.pressure))
            }
    }
}
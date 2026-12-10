import SwiftUI
import PencilKit
import UIKit

struct DesignCanvasView: View {
    @EnvironmentObject var environment: AppEnvironment
    let project: DesignProject
    @StateObject private var canvasStore = CanvasStore()
    @State private var canvasView = PKCanvasView()
    @State private var toolPicker = PKToolPicker()
    @State private var showingLayerPanel = true
    @State private var showingBrushPanel = false

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                CanvasBackgroundView()

                CanvasContainerView(
                    canvasView: $canvasView,
                    toolPicker: $toolPicker,
                    canvasStore: canvasStore,
                    geometry: geometry
                )

                if showingLayerPanel {
                    LayerPanelView(canvasStore: canvasStore)
                        .transition(.move(edge: .leading))
                }

                VStack {
                    HStack {
                        CanvasToolbarView(
                            canvasStore: canvasStore,
                            showingLayerPanel: $showingLayerPanel,
                            showingBrushPanel: $showingBrushPanel
                        )
                        Spacer()
                    }
                    Spacer()
                }

                if showingBrushPanel {
                    BrushPanelView(canvasView: canvasView)
                        .transition(.move(edge: .trailing))
                }
            }
        }
        .onAppear {
            setupCanvas()
        }
        .onDisappear {
            canvasStore.generateThumbnail(from: canvasView)
        }
    }

    private func setupCanvas() {
        canvasStore.loadProject(project)

        canvasView.drawingPolicy = .anyInput
        canvasView.backgroundColor = .clear
        canvasView.isOpaque = false

        toolPicker.setVisible(true, forFirstResponder: canvasView)
        toolPicker.addObserver(canvasView)
        canvasView.becomeFirstResponder()

        if let layer = canvasStore.selectedLayer,
           let drawing = try? PKDrawing(data: layer.drawingData) {
            canvasView.drawing = drawing
        }
    }
}

struct CanvasContainerView: UIViewRepresentable {
    @Binding var canvasView: PKCanvasView
    @Binding var toolPicker: PKToolPicker
    @ObservedObject var canvasStore: CanvasStore
    let geometry: GeometryProxy

    func makeUIView(context: Context) -> PKCanvasView {
        canvasView.contentSize = CGSize(
            width: canvasStore.currentProject?.canvasWidth ?? 2048,
            height: canvasStore.currentProject?.canvasHeight ?? 2048
        )
        canvasView.minimumZoomScale = 0.1
        canvasView.maximumZoomScale = 10.0
        return canvasView
    }

    func updateUIView(_ uiView: PKCanvasView, context: Context) {
        if let layer = canvasStore.selectedLayer,
           let drawing = try? PKDrawing(data: layer.drawingData),
           drawing != uiView.drawing {
            uiView.drawing = drawing
        }
    }
}

struct CanvasBackgroundView: View {
    var body: some View {
        Color(UIColor.systemBackground)
            .overlay {
                GridPatternView()
            }
    }
}

struct GridPatternView: View {
    var body: some View {
        Canvas { context, size in
            let spacing: CGFloat = 20
            let color = Color.gray.opacity(0.05)

            for x in stride(from: 0, to: size.width, by: spacing) {
                context.stroke(
                    Path { $0.move(to: CGPoint(x: x, y: 0)); $0.addLine(to: CGPoint(x: x, y: size.height)) },
                    with: .color(color),
                    lineWidth: 0.5
                )
            }
            for y in stride(from: 0, to: size.height, by: spacing) {
                context.stroke(
                    Path { $0.move(to: CGPoint(x: 0, y: y)); $0.addLine(to: CGPoint(x: size.width, y: y)) },
                    with: .color(color),
                    lineWidth: 0.5
                )
            }
        }
    }
}

struct CanvasToolbarView: View {
    @ObservedObject var canvasStore: CanvasStore
    @Binding var showingLayerPanel: Bool
    @Binding var showingBrushPanel: Bool

    var body: some View {
        HStack(spacing: 12) {
            Button(action: { showingLayerPanel.toggle() }) {
                Image(systemName: "square.3.layers.3d")
                    .font(.title2)
            }
            .buttonStyle(.bordered)
            .tint(showingLayerPanel ? .accentColor : .primary)
            .accessibilityLabel(showingLayerPanel ? "Hide layer panel" : "Show layer panel")
            .accessibilityHint("Toggles the layer panel visibility")
            .accessibilityAddTraits(.isButton)

            Button(action: { showingBrushPanel.toggle() }) {
                Image(systemName: "paintbrush")
                    .font(.title2)
            }
            .buttonStyle(.bordered)
            .tint(showingBrushPanel ? .accentColor : .primary)
            .accessibilityLabel(showingBrushPanel ? "Hide brush panel" : "Show brush panel")
            .accessibilityHint("Toggles the brush settings panel visibility")
            .accessibilityAddTraits(.isButton)

            Spacer()

            if let layer = canvasStore.selectedLayer {
                Text(layer.name)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Color.gray.opacity(0.2))
                    .clipShape(Capsule())
                    .accessibilityLabel("Selected layer: \(layer.name)")
            }

            Spacer()

            ZoomControlsView(canvasStore: canvasStore)
        }
        .padding()
        .background(.ultraThinMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .padding()
    }
}

struct ZoomControlsView: View {
    @ObservedObject var canvasStore: CanvasStore

    var body: some View {
        HStack(spacing: 8) {
            Button(action: { canvasStore.canvasScale = max(0.1, canvasStore.canvasScale - 0.1) }) {
                Image(systemName: "minus.magnifyingglass")
            }
            .buttonStyle(.bordered)
            .accessibilityLabel("Zoom out")
            .accessibilityHint("Decreases canvas zoom by 10%")

            Text("\(Int(canvasStore.canvasScale * 100))%")
                .font(.caption.monospaced())
                .frame(width: 50)
                .accessibilityLabel("Current zoom level: \(Int(canvasStore.canvasScale * 100)) percent")

            Button(action: { canvasStore.canvasScale = min(10.0, canvasStore.canvasScale + 0.1) }) {
                Image(systemName: "plus.magnifyingglass")
            }
            .buttonStyle(.bordered)
            .accessibilityLabel("Zoom in")
            .accessibilityHint("Increases canvas zoom by 10%")

            Button(action: { canvasStore.canvasScale = 1.0 }) {
                Image(systemName: "arrow.counterclockwise")
            }
            .buttonStyle(.bordered)
            .accessibilityLabel("Reset zoom")
            .accessibilityHint("Resets canvas zoom to 100%")
        }
    }
}

struct LayerPanelView: View {
    @ObservedObject var canvasStore: CanvasStore
    @State private var showingAddLayer = false
    @State private var newLayerName = ""

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Layers")
                    .font(.headline)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                Button(action: { showingAddLayer = true }) {
                    Image(systemName: "plus")
                }
                .buttonStyle(.bordered)
                .accessibilityLabel("Add new layer")
                .accessibilityHint("Creates a new drawing layer in the project")
            }
            .padding()

            Divider()

            List {
                ForEach(canvasStore.currentProject?.layers.reversed() ?? []) { layer in
                    LayerRowView(
                        layer: layer,
                        isSelected: canvasStore.selectedLayerID == layer.id,
                        onSelect: { canvasStore.selectedLayerID = layer.id },
                        onVisibilityToggle: { canvasStore.updateLayerVisibility(layer, isVisible: !layer.isVisible) },
                        onDelete: { canvasStore.deleteLayer(layer) },
                        onDuplicate: { canvasStore.duplicateLayer(layer) },
                        onBlendModeChange: { mode in canvasStore.updateLayerBlendMode(layer, blendMode: mode) },
                        onOpacityChange: { opacity in canvasStore.updateLayerOpacity(layer, opacity: opacity) }
                    )
                    .listRowBackground(Color.clear)
                }
                .onMove { indices, newOffset in
                    // Handle layer reordering
                }
            }
            .listStyle(.plain)
            .accessibilityLabel("Layer list")
        }
        .frame(width: 280)
        .background(.regularMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .shadow(radius: 10)
        .padding(.leading, 16)
        .padding(.vertical, 16)
        .sheet(isPresented: $showingAddLayer) {
            NavigationStack {
                Form {
                    TextField("Layer Name", text: $newLayerName)
                        .accessibilityLabel("Layer name")
                        .accessibilityHint("Enter a name for the new layer")
                }
                .navigationTitle("New Layer")
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel") { showingAddLayer = false }
                            .accessibilityLabel("Cancel adding layer")
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Add") {
                            canvasStore.addLayer(name: newLayerName)
                            newLayerName = ""
                            showingAddLayer = false
                        }
                        .disabled(newLayerName.trimmingCharacters(in: .whitespaces).isEmpty)
                        .accessibilityLabel("Add layer")
                        .accessibilityHint("Creates the new layer with the entered name")
                    }
                }
            }
            .presentationDetents([.medium])
        }
    }
}

struct LayerRowView: View {
    let layer: CanvasLayer
    let isSelected: Bool
    let onSelect: () -> Void
    let onVisibilityToggle: () -> Void
    let onDelete: () -> Void
    let onDuplicate: () -> Void
    let onBlendModeChange: (LayerBlendMode) -> Void
    let onOpacityChange: (Double) -> Void

    @State private var showingOptions = false
    @State private var showingBlendMode = false
    @State private var showingOpacity = false

    var body: some View {
        HStack(spacing: 12) {
            Button(action: onVisibilityToggle) {
                Image(systemName: layer.isVisible ? "eye" : "eye.slash")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(layer.isVisible ? .primary : .secondary)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(layer.isVisible ? "Hide layer" : "Show layer")
            .accessibilityHint("Toggles visibility of \(layer.name) layer")

            if let drawing = try? PKDrawing(data: layer.drawingData),
               !drawing.bounds.isEmpty {
                Image(uiImage: drawing.image(from: drawing.bounds, scale: 2.0))
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(width: 40, height: 40)
                    .clipShape(RoundedRectangle(cornerRadius: 4))
                    .accessibilityHidden(true)
            } else {
                RoundedRectangle(cornerRadius: 4)
                    .fill(Color.gray.opacity(0.2))
                    .frame(width: 40, height: 40)
                    .accessibilityHidden(true)
            }

            Text(layer.name)
                .font(.subheadline)
                .lineLimit(1)
                .foregroundStyle(isSelected ? .primary : .secondary)
                .accessibilityAddTraits(isSelected ? .isSelected : [])

            Spacer()

            Menu {
                Button("Duplicate", action: onDuplicate)
                Button("Delete", role: .destructive, action: onDelete)

                Menu("Blend Mode") {
                    ForEach(LayerBlendMode.allCases) { mode in
                        Button(mode.displayName) { onBlendModeChange(mode) }
                    }
                }

                Button("Opacity") { showingOpacity = true }
            } label: {
                Image(systemName: "ellipsis.circle")
                    .font(.title3)
                    .foregroundStyle(.secondary)
            }
            .menuOrder(.fixed)
            .accessibilityLabel("Layer options for \(layer.name)")
        }
        .padding(.vertical, 8)
        .padding(.horizontal, 12)
        .background(isSelected ? Color.accentColor.opacity(0.15) : Color.clear)
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .contentShape(Rectangle())
        .onTapGesture(perform: onSelect)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Layer \(layer.name), \(layer.isVisible ? "visible" : "hidden")\(isSelected ? ", selected" : "")")
        .accessibilityHint("Double tap to select. Use layer options menu for more actions.")
        .sheet(isPresented: $showingOpacity) {
            OpacitySliderView(currentOpacity: layer.opacity, onChange: onOpacityChange)
                .presentationDetents([.medium])
        }
    }
}

struct OpacitySliderView: View {
    let currentOpacity: Double
    let onChange: (Double) -> Void
    @State private var opacity: Double
    @Environment(\.dismiss) var dismiss

    init(currentOpacity: Double, onChange: @escaping (Double) -> Void) {
        self.currentOpacity = currentOpacity
        self.onChange = onChange
        _opacity = State(initialValue: currentOpacity)
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 24) {
                Text("Layer Opacity")
                    .font(.headline)
                    .accessibilityAddTraits(.isHeader)

                VStack(spacing: 16) {
                    Slider(value: $opacity, in: 0...1) { _ in
                        onChange(opacity)
                    }
                    .accessibilityLabel("Layer opacity")
                    .accessibilityValue("\(Int(opacity * 100)) percent")
                    .accessibilityHint("Adjust layer transparency from 0 to 100 percent")

                    Text("\(Int(opacity * 100))%")
                        .font(.title.monospaced())
                        .foregroundStyle(.accent)
                        .accessibilityHidden(true)
                }
                .padding()

                Spacer()
            }
            .padding()
            .navigationTitle("Opacity")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .accessibilityLabel("Done adjusting opacity")
                }
            }
        }
    }
}

struct BrushPanelView: View {
    let canvasView: PKCanvasView
    @Environment(\.dismiss) var dismiss

    var body: some View {
        NavigationStack {
            VStack(spacing: 24) {
                Text("Brushes")
                    .font(.headline)
                    .accessibilityAddTraits(.isHeader)

                LazyVGrid(columns: [GridItem(.adaptive(minimum: 80))], spacing: 16) {
                    ForEach(PKInkingTool.InkType.allCases, id: \.self) { inkType in
                        BrushButton(inkType: inkType, canvasView: canvasView)
                    }
                }
                .padding()
                .accessibilityLabel("Brush type selection")

                Divider()

                VStack(spacing: 16) {
                    Text("Color")
                        .font(.headline)
                        .accessibilityAddTraits(.isHeader)

                    ColorPickerView(canvasView: canvasView)
                }
                .padding()

                Spacer()
            }
            .padding()
            .navigationTitle("Brush Settings")
            .navigationBarTitleDisplayMode(.inline)
        }
        .frame(width: 280)
    }
}

struct BrushButton: View {
    let inkType: PKInkingTool.InkType
    let canvasView: PKCanvasView

    var body: some View {
        Button(action: {
            canvasView.drawingPolicy = .anyInput
            canvasView.tool = PKInkingTool(inkType, color: .label, width: 2)
        }) {
            VStack(spacing: 8) {
                Image(systemName: iconForInkType(inkType))
                    .font(.title)
                Text(nameForInkType(inkType))
                    .font(.caption)
            }
            .frame(width: 80, height: 80)
            .background(Color.gray.opacity(0.1))
            .clipShape(RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(nameForInkType(inkType)) brush")
        .accessibilityHint("Selects \(nameForInkType(inkType).lowercased()) drawing tool")
        .accessibilityAddTraits(.isButton)
    }

    func iconForInkType(_ type: PKInkingTool.InkType) -> String {
        switch type {
        case .pen: return "pencil.tip"
        case .pencil: return "pencil"
        case .marker: return "highlighter"
        case .crayon: return "scribble"
        case .fountainPen: return "fountainpen"
        case .ballpointPen: return "circle.lefthalf.filled"
        case .monoline: return "line.3.horizontal"
        @unknown default: return "pencil"
        }
    }

    func nameForInkType(_ type: PKInkingTool.InkType) -> String {
        switch type {
        case .pen: return "Pen"
        case .pencil: return "Pencil"
        case .marker: return "Marker"
        case .crayon: return "Crayon"
        case .fountainPen: return "Fountain"
        case .ballpointPen: return "Ballpoint"
        case .monoline: return "Monoline"
        @unknown default: return "Tool"
        }
    }
}

struct ColorPickerView: View {
    let canvasView: PKCanvasView
    @State private var selectedColor = Color.black

    let presetColors: [Color] = [
        .black, .white, .red, .blue, .green, .yellow,
        .orange, .purple, .pink, .brown, .gray, .cyan
    ]

    var body: some View {
        VStack(spacing: 12) {
            ColorPicker("Custom Color", selection: $selectedColor)
                .labelsHidden()
                .accessibilityLabel("Custom color picker")
                .accessibilityHint("Choose any custom color for the drawing tool")
                .onChange(of: selectedColor) { newColor in
                    if let tool = canvasView.tool as? PKInkingTool {
                        canvasView.tool = PKInkingTool(tool.inkType, color: UIColor(newColor), width: tool.width)
                    }
                }

            LazyVGrid(columns: [GridItem(.adaptive(minimum: 40))], spacing: 8) {
                ForEach(presetColors, id: \.self) { color in
                    Circle()
                        .fill(color)
                        .frame(width: 40, height: 40)
                        .overlay {
                            if color == selectedColor {
                                Circle()
                                    .stroke(Color.primary, lineWidth: 3)
                            }
                        }
                        .onTapGesture {
                            selectedColor = color
                            if let tool = canvasView.tool as? PKInkingTool {
                                canvasView.tool = PKInkingTool(tool.inkType, color: UIColor(color), width: tool.width)
                            }
                        }
                        .accessibilityLabel(colorName(for: color))
                        .accessibilityAddTraits(color == selectedColor ? [.isButton, .isSelected] : .isButton)
                        .accessibilityHint("Select \(colorName(for: color)) as drawing color")
                }
            }
            .accessibilityLabel("Preset color palette")
        }
    }

    private func colorName(for color: Color) -> String {
        switch color {
        case .black: return "Black"
        case .white: return "White"
        case .red: return "Red"
        case .blue: return "Blue"
        case .green: return "Green"
        case .yellow: return "Yellow"
        case .orange: return "Orange"
        case .purple: return "Purple"
        case .pink: return "Pink"
        case .brown: return "Brown"
        case .gray: return "Gray"
        case .cyan: return "Cyan"
        default: return "Color"
        }
    }
}
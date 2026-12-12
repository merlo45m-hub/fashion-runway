import SwiftUI
import MetalKit
import Combine

// MARK: - Metal Canvas View

struct MetalCanvasView: View {
    @EnvironmentObject var environment: AppEnvironment
    let project: DesignProject
    @StateObject private var renderer = MetalCanvasRenderer.shared
    @StateObject private var canvasStore = MetalCanvasStore()
    @State private var showingLayerPanel = true
    @State private var showingBrushPanel = false
    @State private var showingColorPicker = false
    @State private var lastPanLocation: CGPoint = .zero
    @State private var isDrawing = false
    @State private var currentStrokePoints: [CGPoint] = []

    @Environment(\.accessibilityReduceMotion) var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) var voiceOverEnabled

    var body: some View {
        GeometryReader { geometry in
            canvasContent(geometry: geometry)
        }
        .onAppear {
            setupCanvas()
        }
        .onDisappear {
            canvasStore.generateThumbnail(renderer: renderer)
        }
        .sheet(isPresented: $showingBrushPanel) {
            MetalBrushPanelView(renderer: renderer)
                .presentationDetents([.medium, .large])
        }
        .sheet(isPresented: $showingColorPicker) {
            MetalColorPickerView(renderer: renderer, isPresented: $showingColorPicker)
                .presentationDetents([.medium])
        }
        .accessibleColorDifferentiation()
    }

    private func canvasContent(geometry: GeometryProxy) -> some View {
        ZStack {
                MetalCanvasRepresentable(
                    renderer: renderer,
                    canvasStore: canvasStore,
                    geometry: geometry
                )
                .accessibilityCanvasElement(
                    label: "Design canvas, \(Int(project.canvasWidth)) by \(Int(project.canvasHeight)) points",
                    hint: voiceOverEnabled ?
                        "Use two-finger drag to pan, pinch to zoom. Double tap to start drawing at center. Use rotor for layer navigation." :
                        "Drag to draw, pinch to zoom, two-finger drag to pan"
                )
                .accessibilityAddTraits([.allowsDirectInteraction])
                .accessibilityAction(named: "Start Drawing at Center") {
                    startDrawingAtCenter(geometry: geometry)
                }
                .accessibilityAction(named: "Stop Drawing") {
                    stopDrawing()
                }
                .accessibilityAction(named: "Zoom In") {
                    renderer.updateZoom(min(20.0, renderer.zoomScale + 0.5))
                }
                .accessibilityAction(named: "Zoom Out") {
                    renderer.updateZoom(max(0.1, renderer.zoomScale - 0.5))
                }
                .accessibilityAction(named: "Reset View") {
                    renderer.resetView()
                }
                .accessibilityAction(named: "Select Next Layer") {
                    selectNextLayer()
                }
                .accessibilityAction(named: "Select Previous Layer") {
                    selectPreviousLayer()
                }
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            handleDrag(value, geometry: geometry)
                        }
                        .onEnded { value in
                            handleDragEnd(value, geometry: geometry)
                        }
                )
                .gesture(
                    MagnificationGesture()
                        .onChanged { value in
                            handleMagnification(value, geometry: geometry)
                        }
                        .onEnded { _ in }
                )
                .accessibilityElement(children: .ignore)
                .accessibilityNavigationStyle(.combined)

                if showingLayerPanel {
                    LayerPanelView(canvasStore: canvasStore)
                        .transition(.move(edge: .leading))
                        .accessibleAnimation()
                }

                VStack {
                    HStack {
                        MetalCanvasToolbarView(
                            renderer: renderer,
                            canvasStore: canvasStore,
                            showingLayerPanel: $showingLayerPanel,
                            showingBrushPanel: $showingBrushPanel,
                            showingColorPicker: $showingColorPicker
                        )
                        Spacer()
                    }
                    Spacer()
                }

                if showingBrushPanel {
                    MetalBrushPanelView(renderer: renderer)
                        .transition(.move(edge: .trailing))
                        .accessibleAnimation()
                }

                if showingColorPicker {
                    MetalColorPickerView(renderer: renderer, isPresented: $showingColorPicker)
                        .transition(.opacity)
                        .accessibleAnimation()
                }
            }
        }
    }


    private func startDrawingAtCenter(geometry: GeometryProxy) {
        let center = CGPoint(x: geometry.size.width / 2, y: geometry.size.height / 2)
        let canvasPoint = renderer.screenToCanvas(center)
        renderer.startStroke(at: canvasPoint, pressure: 1.0, azimuth: 0, altitude: .pi / 2)
        isDrawing = true
        currentStrokePoints = [center]
        AccessibilityHelper.announce("Started drawing at canvas center")
    }

    private func stopDrawing() {
        if isDrawing, let layer = canvasStore.selectedLayer {
            let center = CGPoint(x: UIScreen.main.bounds.width / 2, y: UIScreen.main.bounds.height / 2)
            let canvasPoint = renderer.screenToCanvas(center)
            renderer.endStroke(at: canvasPoint, pressure: 1.0)
            renderer.commitStrokeToLayer(layer.id)
            canvasStore.updateLayerDrawingMetal(layer, renderer: renderer)
            isDrawing = false
            currentStrokePoints = []
            AccessibilityHelper.announce("Stroke committed to layer \(layer.name)")
        }
    }

    private func selectNextLayer() {
        guard let project = canvasStore.currentProject,
              let currentIndex = project.layers.firstIndex(where: { $0.id == canvasStore.selectedLayerID }) else { return }
        let nextIndex = min(currentIndex + 1, project.layers.count - 1)
        canvasStore.selectLayer(project.layers[nextIndex])
        AccessibilityHelper.announce("Selected layer: \(project.layers[nextIndex].name)")
    }

    private func selectPreviousLayer() {
        guard let project = canvasStore.currentProject,
              let currentIndex = project.layers.firstIndex(where: { $0.id == canvasStore.selectedLayerID }) else { return }
        let prevIndex = max(currentIndex - 1, 0)
        canvasStore.selectLayer(project.layers[prevIndex])
        AccessibilityHelper.announce("Selected layer: \(project.layers[prevIndex].name)")
    }

    private func setupCanvas() {
        canvasStore.loadProject(project)
        renderer.configureCanvas(size: CGSize(width: project.canvasWidth, height: project.canvasHeight))

        if let layer = canvasStore.selectedLayer {
            renderer.layerCompositor.createLayerTexture(for: layer.id)
            for strokeData in layer.strokes {
                if let stroke = decodeStroke(strokeData) {
                    renderer.layerCompositor.addStroke(stroke, toLayer: layer.id)
                }
            }
        }
    }

    private func handleDrag(_ value: DragGesture.Value, geometry: GeometryProxy) {
        let location = value.location
        let canvasPoint = renderer.screenToCanvas(location)

        if value.translation == .zero {
            renderer.startStroke(
                at: canvasPoint,
                pressure: 1.0,
                azimuth: 0,
                altitude: .pi / 2
            )
        } else {
            renderer.continueStroke(
                at: canvasPoint,
                pressure: 1.0,
                azimuth: 0,
                altitude: .pi / 2
            )
        }
    }

    private func handleDragEnd(_ value: DragGesture.Value, geometry: GeometryProxy) {
        let location = value.location
        let canvasPoint = renderer.screenToCanvas(location)
        renderer.endStroke(at: canvasPoint, pressure: 1.0)

        if let layer = canvasStore.selectedLayer {
            renderer.commitStrokeToLayer(layer.id)
            canvasStore.updateLayerDrawingMetal(layer, renderer: renderer)
        }
    }

    private func handleMagnification(_ value: MagnificationGesture.Value, geometry: GeometryProxy) {
        let anchor = geometry.frame(in: .local).origin
        renderer.updateZoom(value, anchor: anchor)
    }

    private func decodeStroke(_ data: Data) -> RenderStroke? {
        return try? JSONDecoder().decode(RenderStroke.self, from: data)
    }
}

// MARK: - Metal Canvas Representable

struct MetalCanvasRepresentable: UIViewRepresentable {
    @ObservedObject var renderer: MetalCanvasRenderer
    @ObservedObject var canvasStore: MetalCanvasStore
    let geometry: GeometryProxy

    func makeUIView(context: Context) -> MTKView {
        let mtkView = MTKView(frame: .zero, device: renderer.device)
        mtkView.delegate = context.coordinator
        mtkView.preferredFramesPerSecond = 120
        mtkView.enableSetNeedsDisplay = false
        mtkView.isPaused = false
        mtkView.framebufferOnly = false
        mtkView.colorPixelFormat = .bgra8Unorm
        mtkView.depthStencilPixelFormat = .invalid
        mtkView.sampleCount = 1
        mtkView.preferredFramesPerSecond = 120
        mtkView.autoResizeDrawable = true
        return mtkView
    }

    func updateUIView(_ uiView: MTKView, context: Context) {
        uiView.frame = geometry.frame(in: .global)
        uiView.drawableSize = CGSize(
            width: geometry.size.width * UIScreen.main.scale,
            height: geometry.size.height * UIScreen.main.scale
        )
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(renderer: renderer, canvasStore: canvasStore)
    }

    final class Coordinator: NSObject, MTKViewDelegate {
        let renderer: MetalCanvasRenderer
        let canvasStore: MetalCanvasStore

        init(renderer: MetalCanvasRenderer, canvasStore: MetalCanvasStore) {
            self.renderer = renderer
            self.canvasStore = canvasStore
        }

        func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {
            renderer.configureCanvas(size: CGSize(
                width: size.width / renderer.zoomScale,
                height: size.height / renderer.zoomScale
            ))
        }

        func draw(in view: MTKView) {
            guard let drawable = view.currentDrawable,
                  let project = canvasStore.currentProject else { return }

            let viewport = CGRect(origin: .zero, size: view.drawableSize)
            renderer.render(
                to: drawable,
                viewport: viewport,
                layers: project.layers,
                selectedLayerID: canvasStore.selectedLayerID
            )
        }
    }
}

// MARK: - Metal Canvas Toolbar

struct MetalCanvasToolbarView: View {
    @ObservedObject var renderer: MetalCanvasRenderer
    @ObservedObject var canvasStore: MetalCanvasStore
    @Binding var showingLayerPanel: Bool
    @Binding var showingBrushPanel: Bool
    @Binding var showingColorPicker: Bool

    var body: some View {
        HStack(spacing: 12) {
            Button(action: { showingLayerPanel.toggle() }) {
                Image(systemName: "square.3.layers.3d")
                    .font(.title2)
            }
            .buttonStyle(.bordered)
            .tint(showingLayerPanel ? .accentColor : .primary)
            .accessibilityLabel(showingLayerPanel ? "Hide layer panel" : "Show layer panel")

            Button(action: { showingBrushPanel.toggle() }) {
                Image(systemName: "paintbrush")
                    .font(.title2)
            }
            .buttonStyle(.bordered)
            .tint(showingBrushPanel ? .accentColor : .primary)
            .accessibilityLabel(showingBrushPanel ? "Hide brush panel" : "Show brush panel")

            Button(action: { showingColorPicker.toggle() }) {
                Image(systemName: "paintpalette")
                    .font(.title2)
            }
            .buttonStyle(.bordered)
            .tint(showingColorPicker ? .accentColor : .primary)
            .accessibilityLabel(showingColorPicker ? "Hide color picker" : "Show color picker")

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

            MetalZoomControlsView(renderer: renderer)
        }
        .padding()
        .background(.ultraThinMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .padding()
    }
}

struct MetalZoomControlsView: View {
    @ObservedObject var renderer: MetalCanvasRenderer

    var body: some View {
        HStack(spacing: 8) {
            Button(action: { renderer.updateZoom(max(0.1, renderer.zoomScale - 0.2)) }) {
                Image(systemName: "minus.magnifyingglass")
            }
            .buttonStyle(.bordered)
            .accessibilityLabel("Zoom out")

            Text("\(Int(renderer.zoomScale * 100))%")
                .font(.caption.monospaced())
                .frame(width: 50)
                .accessibilityLabel("Current zoom level: \(Int(renderer.zoomScale * 100)) percent")

            Button(action: { renderer.updateZoom(min(20.0, renderer.zoomScale + 0.2)) }) {
                Image(systemName: "plus.magnifyingglass")
            }
            .buttonStyle(.bordered)
            .accessibilityLabel("Zoom in")

            Button(action: { renderer.resetView() }) {
                Image(systemName: "arrow.counterclockwise")
            }
            .buttonStyle(.bordered)
            .accessibilityLabel("Reset view")
        }
    }
}

// MARK: - Metal Brush Panel

struct MetalBrushPanelView: View {
    @ObservedObject var renderer: MetalCanvasRenderer
    @Environment(\.dismiss) var dismiss

    var body: some View {
        NavigationStack {
            VStack(spacing: 24) {
                Text("Brushes")
                    .font(.headline)
                    .accessibilityAddTraits(.isHeader)

                LazyVGrid(columns: [GridItem(.adaptive(minimum: 80))], spacing: 16) {
                    ForEach(DrawingTool.allCases, id: \.self) { tool in
                        MetalBrushButton(tool: tool, renderer: renderer)
                    }
                }
                .padding()
                .accessibilityLabel("Brush type selection")

                Divider()

                VStack(spacing: 16) {
                    HStack {
                        Text("Size")
                            .font(.headline)
                        Spacer()
                        Text("\(Int(renderer.currentBrushSize))px")
                            .font(.caption.monospaced())
                            .foregroundStyle(.secondary)
                    }

                    Slider(value: $renderer.currentBrushSize, in: 1...100)
                        .accessibilityLabel("Brush size")
                        .accessibilityValue("\(Int(renderer.currentBrushSize)) pixels")

                    HStack {
                        Text("Opacity")
                            .font(.headline)
                        Spacer()
                        Text("\(Int(renderer.currentBrushOpacity * 100))%")
                            .font(.caption.monospaced())
                            .foregroundStyle(.secondary)
                    }

                    Slider(value: $renderer.currentBrushOpacity, in: 0...1)
                        .accessibilityLabel("Brush opacity")
                        .accessibilityValue("\(Int(renderer.currentBrushOpacity * 100)) percent")
                }
                .padding()

                Spacer()
            }
            .padding()
            .navigationTitle("Brush Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .accessibilityLabel("Done adjusting brush")
                }
            }
        }
        .frame(width: 280)
    }
}

struct MetalBrushButton: View {
    let tool: DrawingTool
    @ObservedObject var renderer: MetalCanvasRenderer

    var body: some View {
        Button(action: {
            renderer.currentTool = tool
        }) {
            VStack(spacing: 8) {
                Image(systemName: tool.systemImage)
                    .font(.title)
                Text(tool.displayName)
                    .font(.caption)
            }
            .frame(width: 80, height: 80)
            .background(renderer.currentTool == tool ? Color.accentColor.opacity(0.2) : Color.gray.opacity(0.1))
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .overlay {
                if renderer.currentTool == tool {
                    RoundedRectangle(cornerRadius: 12)
                        .stroke(Color.accentColor, lineWidth: 2)
                }
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(tool.displayName) brush")
        .accessibilityHint("Selects \(tool.displayName.lowercased()) drawing tool")
        .accessibilityAddTraits(renderer.currentTool == tool ? [.isButton, .isSelected] : .isButton)
    }
}

// MARK: - Metal Color Picker

struct MetalColorPickerView: View {
    @ObservedObject var renderer: MetalCanvasRenderer
    @Binding var isPresented: Bool
    @State private var selectedColor: Color

    let presetColors: [Color] = [
        .black, .white, .red, .blue, .green, .yellow,
        .orange, .purple, .pink, .brown, .gray, .cyan
    ]

    init(renderer: MetalCanvasRenderer, isPresented: Binding<Bool>) {
        self.renderer = renderer
        self._isPresented = isPresented
        self._selectedColor = State(initialValue: Color(renderer.currentColor))
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 24) {
                Text("Color")
                    .font(.headline)
                    .accessibilityAddTraits(.isHeader)

                ColorPicker("Custom Color", selection: $selectedColor)
                    .labelsHidden()
                    .accessibilityLabel("Custom color picker")
                    .onChange(of: selectedColor) { newColor in
                        renderer.currentColor = UIColor(newColor)
                    }

                LazyVGrid(columns: [GridItem(.adaptive(minimum: 50))], spacing: 12) {
                    ForEach(presetColors, id: \.self) { color in
                        Circle()
                            .fill(color)
                            .frame(width: 50, height: 50)
                            .overlay {
                                if color == selectedColor {
                                    Circle()
                                        .stroke(Color.primary, lineWidth: 3)
                                }
                            }
                            .onTapGesture {
                                selectedColor = color
                                renderer.currentColor = UIColor(color)
                            }
                            .accessibilityLabel(colorName(for: color))
                            .accessibilityAddTraits(color == selectedColor ? [.isButton, .isSelected] : .isButton)
                    }
                }
                .accessibilityLabel("Preset color palette")

                Spacer()
            }
            .padding()
            .navigationTitle("Color Picker")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { isPresented = false }
                        .accessibilityLabel("Done selecting color")
                }
            }
        }
        .frame(width: 300)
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

// MARK: - Extensions for MetalCanvasStore

extension MetalCanvasStore {
    func updateLayerDrawingMetal(_ layer: CanvasLayer, renderer: MetalCanvasRenderer) {
        guard var project = currentProject,
              let index = project.layers.firstIndex(where: { $0.id == layer.id }) else { return }

        if let stroke = renderer.strokeManager.finalizeStroke() {
            let encoder = JSONEncoder()
            if let data = try? encoder.encode(stroke) {
                project.layers[index].strokes = [data]
            }
        }

        project.updatedAt = Date()
        currentProject = project
    }

    func generateThumbnail(renderer: MetalCanvasRenderer) {
        guard var project = currentProject else { return }
        if let image = renderer.generateThumbnail(size: CGSize(width: 200, height: 200)) {
            project.thumbnailData = image.pngData()
            currentProject = project
        }
    }
}
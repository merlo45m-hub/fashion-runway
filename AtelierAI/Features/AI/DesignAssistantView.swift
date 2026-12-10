import SwiftUI

struct DesignAssistantView: View {
    @EnvironmentObject var environment: AppEnvironment
    let project: DesignProject
    @StateObject private var assistant = AIService()
    @StateObject private var onDeviceAI = OnDeviceAIService()
    @State private var messageText = ""
    @State private var showingGenerationOptions = false
    @State private var selectedTask = AIService.GenerationTask.sketchToRender
    @State private var showingOnDeviceAI = false
    @State private var showingModelManager = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                if onDeviceAI.isAvailable {
                    OnDeviceAIStatusBar(onDeviceAI: onDeviceAI)
                }

                if !assistant.availableModels.isEmpty {
                    ModelStatusBar(models: assistant.availableModels)
                }

                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(spacing: 16) {
                            ForEach(assistant.messages) { message in
                                MessageBubbleView(message: message)
                                    .id(message.id)
                            }

                            if assistant.isGenerating {
                                GeneratingIndicatorView(task: assistant.currentTask, progress: assistant.generationProgress)
                                    .id("generating")
                            }

                            if onDeviceAI.isProcessing {
                                OnDeviceProcessingView()
                                    .id("ondevice-processing")
                            }
                        }
                        .padding()
                    }
                    .onChange(of: assistant.messages.count) { _ in
                        if let last = assistant.messages.last {
                            withAnimation {
                                proxy.scrollTo(last.id, anchor: .bottom)
                            }
                        } else if assistant.isGenerating {
                            withAnimation {
                                proxy.scrollTo("generating", anchor: .bottom)
                            }
                        } else if onDeviceAI.isProcessing {
                            withAnimation {
                                proxy.scrollTo("ondevice-processing", anchor: .bottom)
                            }
                        }
                    }
                }

                Divider()

                AssistantInputView(
                    messageText: $messageText,
                    onSend: { text in
                        assistant.sendMessage(text, project: project)
                        messageText = ""
                    },
                    onGenerate: { showingGenerationOptions = true },
                    onDeviceAI: onDeviceAI,
                    project: project
                )
            }
            .navigationTitle("AI Assistant")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Menu {
                        ForEach(AIService.GenerationTask.allCases) { task in
                            Button(action: {
                                selectedTask = task
                                assistant.generateWithCurrentCanvas(task: task.rawValue, project: project)
                            }) {
                                Label(task.displayName, systemImage: task.icon)
                            }
                        }

                        Divider()

                        if onDeviceAI.isAvailable {
                            Button(action: { showingOnDeviceAI = true }) {
                                Label("On-Device AI Tools", systemImage: "cpu")
                            }
                        }

                        Divider()

                        Button(action: { showingModelManager = true }) {
                            Label("Model Manager", systemImage: "cube.box")
                        }
                    } label: {
                        Image(systemName: "sparkles")
                    }
                }
            }
            .sheet(isPresented: $showingGenerationOptions) {
                GenerationOptionsView(
                    selectedTask: $selectedTask,
                    onGenerate: { task in
                        assistant.generateWithCurrentCanvas(task: task.rawValue, project: project)
                        showingGenerationOptions = false
                    }
                )
            }
            .sheet(isPresented: $showingOnDeviceAI) {
                OnDeviceAIToolsView(onDeviceAI: onDeviceAI, project: project)
            }
            .sheet(isPresented: $showingModelManager) {
                ModelManagerView(aiService: assistant)
            }
        }
    }
}

struct ModelStatusBar: View {
    let models: [AIService.CoreMLModelInfo]

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(models) { model in
                    HStack(spacing: 6) {
                        Image(systemName: model.isLoaded ? "checkmark.circle.fill" : "exclamationmark.circle")
                            .font(.caption)
                            .foregroundStyle(model.isLoaded ? .green : .orange)

                        Text(model.task.displayName)
                            .font(.caption.weight(.medium))
                            .foregroundStyle(.secondary)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(.regularMaterial)
                    .clipShape(Capsule())
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
        }
    }
}

struct OnDeviceAIStatusBar: View {
    @ObservedObject var onDeviceAI: OnDeviceAIService

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "cpu.fill")
                .font(.caption)
                .foregroundStyle(.green)

            Text("On-Device AI Available")
                .font(.caption.weight(.medium))
                .foregroundStyle(.secondary)

            Spacer()

            if let error = onDeviceAI.lastError {
                Text(error)
                    .font(.caption2)
                    .foregroundStyle(.red)
                    .lineLimit(1)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background(.regularMaterial)
    }
}

struct OnDeviceProcessingView: View {
    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "cpu")
                .font(.title2)
                .foregroundStyle(.orange)

            VStack(alignment: .leading, spacing: 4) {
                Text("Processing on device...")
                    .font(.subheadline.weight(.medium))
                Text("Using Foundation Models")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            ProgressView()
                .controlSize(.small)

            Spacer()
        }
        .padding()
        .background(Color.orange.opacity(0.1))
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }
}

struct OnDeviceAIToolsView: View {
    @ObservedObject var onDeviceAI: OnDeviceAIService
    let project: DesignProject
    @Environment(\.dismiss) var dismiss
    @State private var selectedTool = 0
    @State private var toolResponse = ""
    @State private var isLoading = false

    private let tools = [
        ("Design Suggestion", "sparkles", "Ask for design advice"),
        ("Technical Specs", "doc.text", "Generate tech pack specs"),
        ("Color Analysis", "paintpalette", "Analyze color palette"),
        ("Fabric Recommendation", "square.grid.2x2", "Get fabric suggestions"),
    ]

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Picker("Tool", selection: $selectedTool) {
                    ForEach(0..<tools.count, id: \.self) { index in
                        Label(tools[index].0, systemImage: tools[index].1)
                            .tag(index)
                    }
                }
                .pickerStyle(.segmented)
                .padding()

                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        Text(tools[selectedTool].2)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .padding(.horizontal)

                        ToolInputView(
                            tool: tools[selectedTool].0,
                            onDeviceAI: onDeviceAI,
                            project: project,
                            response: $toolResponse,
                            isLoading: $isLoading
                        )
                        .padding(.horizontal)

                        if !toolResponse.isEmpty {
                            ResponseView(response: toolResponse)
                                .padding(.horizontal)
                        }
                    }
                    .padding(.vertical)
                }
            }
            .navigationTitle("On-Device AI Tools")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}

struct ToolInputView: View {
    let tool: String
    @ObservedObject var onDeviceAI: OnDeviceAIService
    let project: DesignProject
    @Binding var response: String
    @Binding var isLoading: Bool

    @State private var query = ""
    @State private var garmentType = "dress"
    @State private var season = "Spring/Summer"

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            switch tool {
            case "Design Suggestion":
                TextField("Ask for design advice...", text: $query, axis: .vertical)
                    .textFieldStyle(.roundedBorder)
                    .lineLimit(3...6)

            case "Technical Specs":
                Text("Generate technical specifications for the current project")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)

            case "Color Analysis":
                Text("Analyze the color palette from selected fabrics")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)

            case "Fabric Recommendation":
                HStack {
                    TextField("Garment type", text: $garmentType)
                        .textFieldStyle(.roundedBorder)

                    Picker("Season", selection: $season) {
                        Text("Spring/Summer").tag("Spring/Summer")
                        Text("Fall/Winter").tag("Fall/Winter")
                        Text("Resort").tag("Resort")
                        Text("Pre-Fall").tag("Pre-Fall")
                    }
                    .pickerStyle(.menu)
                }

            default:
                EmptyView()
            }

            Button(action: runTool) {
                HStack {
                    if isLoading {
                        ProgressView()
                            .controlSize(.small)
                    }
                    Text(isLoading ? "Processing..." : "Run \(tool)")
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .disabled(isLoading || (tool == "Design Suggestion" && query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty))
        }
    }

    private func runTool() {
        isLoading = true
        response = ""

        Task {
            let context = DesignContext(
                projectName: project.name,
                selectedCroquis: nil,
                selectedFabrics: [],
                layerCount: project.layers.count
            )

            let result: String
            switch tool {
            case "Design Suggestion":
                result = await onDeviceAI.generateDesignSuggestion(for: query, context: context)
            case "Technical Specs":
                result = await onDeviceAI.generateTechnicalSpecs(for: project)
            case "Color Analysis":
                result = await onDeviceAI.analyzeColorPalette([])
            case "Fabric Recommendation":
                result = await onDeviceAI.suggestFabric(for: garmentType, season: season)
            default:
                result = "Unknown tool"
            }

            await MainActor.run {
                response = result
                isLoading = false
            }
        }
    }
}

struct ResponseView: View {
    let response: String

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Response")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)

            Text(response)
                .font(.body)
                .padding()
                .background(Color.gray.opacity(0.1))
                .clipShape(RoundedRectangle(cornerRadius: 12))
        }
    }
}

struct AssistantInputView: View {
    @Binding var messageText: String
    let onSend: (String) -> Void
    let onGenerate: () -> Void
    @ObservedObject var onDeviceAI: OnDeviceAIService
    let project: DesignProject

    var body: some View {
        HStack(spacing: 12) {
            Button(action: onGenerate) {
                Image(systemName: "sparkles")
                    .font(.title2)
            }
            .buttonStyle(.bordered)
            .help("Generate from canvas")

            TextField("Ask AtelierAI...", text: $messageText, axis: .vertical)
                .textFieldStyle(.roundedBorder)
                .lineLimit(1...5)

            Button(action: { onSend(messageText) }) {
                Image(systemName: "arrow.up.circle.fill")
                    .font(.title2)
            }
            .buttonStyle(.borderedProminent)
            .disabled(messageText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
        .padding()
        .background(.regularMaterial)
    }
}

struct MessageBubbleView: View {
    let message: AIService.AssistantMessage

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            if message.isUser {
                Spacer(minLength: 50)
            }

            VStack(alignment: message.isUser ? .trailing : .leading, spacing: 8) {
                if !message.isUser {
                    HStack(spacing: 6) {
                        Image(systemName: "sparkles")
                            .font(.caption)
                        Text("AtelierAI")
                            .font(.caption.weight(.semibold))
                    }
                    .foregroundStyle(.secondary)
                }

                Text(message.content)
                    .font(.body)
                    .padding(12)
                    .background(message.isUser ? Color.accentColor : Color.gray.opacity(0.15))
                    .foregroundStyle(message.isUser ? .white : .primary)
                    .clipShape(RoundedRectangle(cornerRadius: 16))

                if let images = message.generatedImages, !images.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(images, id: \.self) { image in
                                Image(uiImage: image)
                                    .resizable()
                                    .aspectRatio(contentMode: .fill)
                                    .frame(width: 120, height: 160)
                                    .clipShape(RoundedRectangle(cornerRadius: 8))
                            }
                        }
                    }
                }

                Text(message.timestamp, style: .time)
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }

            if !message.isUser {
                Spacer(minLength: 50)
            }
        }
    }
}

struct GeneratingIndicatorView: View {
    let task: String
    let progress: Double

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "sparkles")
                .font(.title2)
                .foregroundStyle(.accent)

            VStack(alignment: .leading, spacing: 4) {
                Text("Generating locally...")
                    .font(.subheadline.weight(.medium))
                Text(task.replacingOccurrences(of: "_", with: " ").capitalized)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            ProgressView(value: progress)
                .frame(width: 100)
                .controlSize(.small)

            Spacer()
        }
        .padding()
        .background(Color.gray.opacity(0.1))
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }
}

struct GenerationOptionsView: View {
    @Binding var selectedTask: AIService.GenerationTask
    let onGenerate: (AIService.GenerationTask) -> Void
    @Environment(\.dismiss) var dismiss
    @State private var prompt = ""

    var body: some View {
        NavigationStack {
            Form {
                Section("Generation Task") {
                    Picker("Task", selection: $selectedTask) {
                        ForEach(AIService.GenerationTask.allCases) { task in
                            Label(task.displayName, systemImage: task.icon)
                                .tag(task)
                        }
                    }
                    .pickerStyle(.inline)
                }

                Section("Prompt") {
                    TextField("Describe what you want...", text: $prompt, axis: .vertical)
                        .lineLimit(3...6)
                }

                Section {
                    Button(action: { onGenerate(selectedTask) }) {
                        Label("Generate Locally", systemImage: "wand.and.stars")
                            .frame(maxWidth: .infinity)
                    }
                    .disabled(prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .navigationTitle("Generate with AI")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}

struct ModelManagerView: View {
    @ObservedObject var aiService: AIService
    @Environment(\.dismiss) var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section("Core ML Models") {
                    ForEach(aiService.availableModels) { model in
                        HStack {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(model.task.displayName)
                                    .font(.subheadline.weight(.medium))
                                Text(model.description)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }

                            Spacer()

                            if model.isLoaded {
                                Image(systemName: "checkmark.circle.fill")
                                    .foregroundStyle(.green)
                            } else {
                                Button("Load") {
                                    Task {
                                        try? await aiService.loadModel(for: model.task)
                                    }
                                }
                                .buttonStyle(.bordered)
                                .controlSize(.small)
                            }
                        }
                    }
                }

                Section("Model Optimization") {
                    NavigationLink("Quantization Settings", destination: QuantizationSettingsView())
                    NavigationLink("Storage Management", destination: StorageManagementView())
                    NavigationLink("Fine-tuning Pipeline", destination: FineTuningPipelineView())
                }

                Section("Info") {
                    Text("Models are loaded from the app bundle. Add .mlmodelc files to the Xcode project for each generation task.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Model Manager")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}

struct QuantizationSettingsView: View {
    var body: some View {
        Form {
            Section("Model Quantization") {
                Picker("Precision", selection: .constant(0)) {
                    Text("FP16 (Default)").tag(0)
                    Text("INT8 Quantized").tag(1)
                    Text("INT4 Quantized").tag(2)
                }
                .pickerStyle(.inline)

                Text("Lower precision reduces model size and improves inference speed on Neural Engine, with minimal quality loss for fashion generation tasks.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("Optimization") {
                Toggle("Neural Engine Preferred", isOn: .constant(true))
                Toggle("Auto-compile for Device", isOn: .constant(true))
                Toggle("Memory Efficient Execution", isOn: .constant(true))
            }
        }
        .navigationTitle("Quantization")
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct StorageManagementView: View {
    var body: some View {
        Form {
            Section("Model Storage") {
                HStack {
                    Text("Total Model Size")
                    Spacer()
                    Text("~2.4 GB")
                        .foregroundStyle(.secondary)
                }
                HStack {
                    Text("Available Space")
                    Spacer()
                    Text("Calculating...")
                        .foregroundStyle(.secondary)
                }
            }

            Section("Actions") {
                Button("Clear Model Cache") { }
                Button("Re-download Optimized Models") { }
                Button("Export Models for Backup") { }
            }

            Section("Per-Model Size") {
                ForEach(AIService.GenerationTask.allCases) { task in
                    HStack {
                        Label(task.displayName, systemImage: task.icon)
                        Spacer()
                        Text("~600 MB")
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
        .navigationTitle("Storage")
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct FineTuningPipelineView: View {
    var body: some View {
        Form {
            Section("Fine-tuning Pipeline") {
                Text("Customize models for your design aesthetic using LoRA adapters.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            Section("Training Data") {
                NavigationLink("Curate Training Set", destination: Text("Select sketches/renders from your projects"))
                NavigationLink("Annotation Tools", destination: Text("Label design elements, fabrics, styles"))
                NavigationLink("Data Augmentation", destination: Text("Configure augmentation pipeline"))
            }

            Section("LoRA Configuration") {
                Picker("Rank", selection: .constant(1)) {
                    Text("Rank 4 (Tiny)").tag(0)
                    Text("Rank 8 (Small)").tag(1)
                    Text("Rank 16 (Medium)").tag(2)
                    Text("Rank 32 (Large)").tag(3)
                }

                Picker("Alpha", selection: .constant(1)) {
                    Text("Alpha 8").tag(0)
                    Text("Alpha 16").tag(1)
                    Text("Alpha 32").tag(2)
                }

                Text("Lower rank = smaller adapter, faster training. Rank 8-16 recommended for style adaptation.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("Training") {
                Button("Start Fine-tuning") { }
                    .disabled(true)
                Button("Monitor Training") { }
                    .disabled(true)
                Button("Export Adapter") { }
                    .disabled(true)
            }
        }
        .navigationTitle("Fine-tuning")
        .navigationBarTitleDisplayMode(.inline)
    }
}
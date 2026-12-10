import SwiftUI

struct DesignAssistantView: View {
    @EnvironmentObject var environment: AppEnvironment
    let project: DesignProject
    @StateObject private var assistant = DesignAssistant()
    @State private var messageText = ""
    @State private var showingGenerationOptions = false
    @State private var selectedTask: GenerationTask = .sketchToRender

    enum GenerationTask: String, CaseIterable, Identifiable {
        case sketchToRender = "Sketch to Render"
        case printGeneration = "Generate Print"
        case recolor = "Recolor Design"
        case modelPreview = "Model Preview"

        var id: String { rawValue }
        var icon: String {
            switch self {
            case .sketchToRender: return "wand.and.stars"
            case .printGeneration: return "square.grid.2x2"
            case .recolor: return "paintpalette"
            case .modelPreview: return "figure.stand"
            }
        }
        var apiTask: String {
            switch self {
            case .sketchToRender: return "sketch_to_render"
            case .printGeneration: return "print_generation"
            case .recolor: return "recolor"
            case .modelPreview: return "model_preview"
            }
        }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(spacing: 16) {
                            ForEach(assistant.messages) { message in
                                MessageBubbleView(message: message)
                                    .id(message.id)
                            }

                            if assistant.isGenerating {
                                GeneratingIndicatorView(task: assistant.currentTask)
                                    .id("generating")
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
                    onGenerate: { showingGenerationOptions = true }
                )
            }
            .navigationTitle("AI Assistant")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Menu {
                        ForEach(GenerationTask.allCases) { task in
                            Button(action: {
                                selectedTask = task
                                assistant.generateWithCurrentCanvas(task: task.apiTask, project: project)
                            }) {
                                Label(task.rawValue, systemImage: task.icon)
                            }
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
                        assistant.generateWithCurrentCanvas(task: task.apiTask, project: project)
                        showingGenerationOptions = false
                    }
                )
            }
        }
    }
}

struct MessageBubbleView: View {
    let message: AssistantMessage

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
                            ForEach(images, id: \.self) { url in
                                AsyncImage(url: URL(string: url)) { phase in
                                    switch phase {
                                    case .empty:
                                        RoundedRectangle(cornerRadius: 8)
                                            .fill(Color.gray.opacity(0.2))
                                            .frame(width: 120, height: 160)
                                            .overlay(ProgressView())
                                    case .success(let image):
                                        image
                                            .resizable()
                                            .aspectRatio(contentMode: .fill)
                                            .frame(width: 120, height: 160)
                                            .clipShape(RoundedRectangle(cornerRadius: 8))
                                    case .failure:
                                        RoundedRectangle(cornerRadius: 8)
                                            .fill(Color.red.opacity(0.2))
                                            .frame(width: 120, height: 160)
                                            .overlay(Image(systemName: "exclamationmark.triangle"))
                                    @unknown default:
                                        EmptyView()
                                    }
                                }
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

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "sparkles")
                .font(.title2)
                .foregroundStyle(.accent)

            VStack(alignment: .leading, spacing: 4) {
                Text("Generating...")
                    .font(.subheadline.weight(.medium))
                Text(task.replacingOccurrences(of: "_", with: " ").capitalized)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            ProgressView()
                .controlSize(.small)

            Spacer()
        }
        .padding()
        .background(Color.gray.opacity(0.1))
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }
}

struct AssistantInputView: View {
    @Binding var messageText: String
    let onSend: (String) -> Void
    let onGenerate: () -> Void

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

struct GenerationOptionsView: View {
    @Binding var selectedTask: DesignAssistantView.GenerationTask
    let onGenerate: (DesignAssistantView.GenerationTask) -> Void
    @Environment(\.dismiss) var dismiss
    @State private var prompt = ""

    var body: some View {
        NavigationStack {
            Form {
                Section("Generation Task") {
                    Picker("Task", selection: $selectedTask) {
                        ForEach(DesignAssistantView.GenerationTask.allCases) { task in
                            Label(task.rawValue, systemImage: task.icon)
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
                        Label("Generate", systemImage: "wand.and.stars")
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
import SwiftUI
import AtelierAIUI

struct CoreMLGenerationView: View {
    @StateObject private var service = CoreMLGenerationService.shared
    @State private var prompt: String = ""
    @State private var negativePrompt: String = ""
    @State private var selectedModel: CoreMLGenerationService.ModelType = .stableDiffusionXL
    @State private var width: Int = 1024
    @State private var height: Int = 1024
    @State private var steps: Int = 30
    @State private var guidanceScale: Float = 7.5
    @State private var seed: UInt64? = nil
    @State private var scheduler: CoreMLGenerationService.SchedulerType = .eulerAncestral
    @State private var initImage: UIImage? = nil
    @State private var maskImage: UIImage? = nil
    @State private var strength: Float = 0.8
    @State private var showImagePicker = false
    @State private var showMaskPicker = false
    @State private var generatedImages: [UIImage] = []
    @State private var showError = false
    @State private var errorMessage = ""
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: DesignTokens.Spacing.lg) {
                    // Model Selector
                    modelSelectorSection

                    // Prompt Input
                    promptSection

                    // Negative Prompt
                    negativePromptSection

                    // Image Input (img2img/inpainting)
                    imageInputSection

                    // Parameters
                    parametersSection

                    // Generate Button
                    generateButton

                    // Progress
                    if case .generating(let progress, let step, let total) = service.generationState {
                        progressSection(progress: progress, step: step, total: total)
                    }

                    // Results
                    if !generatedImages.isEmpty {
                        resultsSection
                    }
                }
                .padding(DesignTokens.Spacing.md)
            }
            .navigationTitle("Generate")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    AtelierButton("Close", systemImage: "xmark", style: .ghost, size: .small) {
                        dismiss()
                    }
                }
            }
            .sheet(isPresented: $showImagePicker) {
                ImagePicker(image: $initImage)
            }
            .sheet(isPresented: $showMaskPicker) {
                ImagePicker(image: $maskImage)
            }
            .alert("Error", isPresented: $showError) {
                Button("OK") { }
            } message: {
                Text(errorMessage)
            }
            .onChange(of: service.generationState) { _, newState in
                if case .completed(let images) = newState {
                    generatedImages = images
                } else if case .failed(let error) = newState {
                    errorMessage = error.message
                    showError = true
                }
            }
        }
    }

    // MARK: - Sections

    private var modelSelectorSection: some View {
        AtelierCard {
            VStack(alignment: .leading, spacing: DesignTokens.Spacing.sm) {
                Text("Model")
                    .font(DesignTokens.Typography.labelMedium)
                    .foregroundStyle(AtelierColors.textSecondary)

                Picker("Model", selection: $selectedModel) {
                    ForEach(CoreMLGenerationService.ModelType.allCases) { model in
                        Text(model.displayName)
                            .tag(model)
                    }
                }
                .pickerStyle(.segmented)

                Text(selectedModel == .stableDiffusionXL ? "Best quality/size balance. Supports refiner." :
                     selectedModel == .stableDiffusionXLRefiner ? "Refiner for SDXL. Load after base model." :
                     selectedModel == .fluxSchnell ? "Fastest (4 steps). Lower quality." :
                     "Highest quality. Requires 23GB storage.")
                    .font(DesignTokens.Typography.labelSmall)
                    .foregroundStyle(AtelierColors.textTertiary)
            }
        }
    }

    private var promptSection: some View {
        AtelierCard {
            VStack(alignment: .leading, spacing: DesignTokens.Spacing.xs) {
                Text("Prompt")
                    .font(DesignTokens.Typography.labelMedium)
                    .foregroundStyle(AtelierColors.textSecondary)

                AtelierTextField(
                    "",
                    placeholder: "Describe what you want to generate...",
                    text: $prompt
                )

                // Quick prompt templates
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: DesignTokens.Spacing.xs) {
                        ForEach(promptTemplates, id: \.self) { template in
                            AtelierButton(template, style: .ghost, size: .small) {
                                prompt = template
                            }
                        }
                    }
                }
            }
        }
    }

    private var negativePromptSection: some View {
        AtelierCard {
            VStack(alignment: .leading, spacing: DesignTokens.Spacing.xs) {
                Text("Negative Prompt (Optional)")
                    .font(DesignTokens.Typography.labelMedium)
                    .foregroundStyle(AtelierColors.textSecondary)

                AtelierTextField(
                    "",
                    placeholder: "What to avoid...",
                    text: $negativePrompt
                )
            }
        }
    }

    private var imageInputSection: some View {
        AtelierCard {
            VStack(alignment: .leading, spacing: DesignTokens.Spacing.sm) {
                Text("Input Image (Optional)")
                    .font(DesignTokens.Typography.labelMedium)
                    .foregroundStyle(AtelierColors.textSecondary)

                HStack(spacing: DesignTokens.Spacing.md) {
                    // Init Image
                    VStack(spacing: DesignTokens.Spacing.xs) {
                        ZStack {
                            RoundedRectangle(cornerRadius: DesignTokens.CornerRadius.sm)
                                .fill(AtelierColors.panelBackground)
                                .frame(width: 100, height: 100)
                                .overlay(
                                    RoundedRectangle(cornerRadius: DesignTokens.CornerRadius.sm)
                                        .stroke(AtelierColors.interactiveNormal.opacity(0.3), lineWidth: 1)
                                )

                            if let image = initImage {
                                Image(uiImage: image)
                                    .resizable()
                                    .aspectRatio(contentMode: .fill)
                                    .frame(width: 100, height: 100)
                                    .clipShape(RoundedRectangle(cornerRadius: DesignTokens.CornerRadius.sm))
                            } else {
                                Image(systemName: "plus")
                                    .font(.system(size: 24))
                                    .foregroundStyle(AtelierColors.textTertiary)
                            }
                        }

                        Text("Init Image")
                            .font(DesignTokens.Typography.labelSmall)
                            .foregroundStyle(AtelierColors.textTertiary)

                        AtelierButton(initImage == nil ? "Select" : "Change", style: .ghost, size: .small) {
                            showImagePicker = true
                        }
                    }

                    // Strength slider (only show if init image selected)
                    if initImage != nil {
                        VStack(alignment: .leading, spacing: DesignTokens.Spacing.xs) {
                            Text("Strength: \(Int(strength * 100))%")
                                .font(DesignTokens.Typography.labelSmall)
                            Slider(value: $strength, in: 0.1...1.0, step: 0.05)
                                .frame(width: 120)
                        }
                    }

                    // Mask Image
                    VStack(spacing: DesignTokens.Spacing.xs) {
                        ZStack {
                            RoundedRectangle(cornerRadius: DesignTokens.CornerRadius.sm)
                                .fill(AtelierColors.panelBackground)
                                .frame(width: 100, height: 100)
                                .overlay(
                                    RoundedRectangle(cornerRadius: DesignTokens.CornerRadius.sm)
                                        .stroke(AtelierColors.interactiveNormal.opacity(0.3), lineWidth: 1)
                                )

                            if let image = maskImage {
                                Image(uiImage: image)
                                    .resizable()
                                    .aspectRatio(contentMode: .fill)
                                    .frame(width: 100, height: 100)
                                    .clipShape(RoundedRectangle(cornerRadius: DesignTokens.CornerRadius.sm))
                            } else {
                                Image(systemName: "plus")
                                    .font(.system(size: 24))
                                    .foregroundStyle(AtelierColors.textTertiary)
                            }
                        }

                        Text("Mask (Inpainting)")
                            .font(DesignTokens.Typography.labelSmall)
                            .foregroundStyle(AtelierColors.textTertiary)

                        AtelierButton(maskImage == nil ? "Select" : "Change", style: .ghost, size: .small) {
                            showMaskPicker = true
                        }
                    }
                }
            }
        }
    }

    private var parametersSection: some View {
        AtelierCard {
            VStack(alignment: .leading, spacing: DesignTokens.Spacing.sm) {
                Text("Parameters")
                    .font(DesignTokens.Typography.labelMedium)
                    .foregroundStyle(AtelierColors.textSecondary)

                // Resolution
                HStack {
                    VStack(alignment: .leading, spacing: DesignTokens.Spacing.xxs) {
                        Text("Width")
                            .font(DesignTokens.Typography.labelSmall)
                            .foregroundStyle(AtelierColors.textTertiary)
                        Picker("", selection: $width) {
                            ForEach([512, 768, 1024, 1280], id: \.self) { w in
                                Text("\(w)").tag(w)
                            }
                        }
                        .pickerStyle(.segmented)
                        .frame(width: 200)
                    }

                    VStack(alignment: .leading, spacing: DesignTokens.Spacing.xxs) {
                        Text("Height")
                            .font(DesignTokens.Typography.labelSmall)
                            .foregroundStyle(AtelierColors.textTertiary)
                        Picker("", selection: $height) {
                            ForEach([512, 768, 1024, 1280], id: \.self) { h in
                                Text("\(h)").tag(h)
                            }
                        }
                        .pickerStyle(.segmented)
                        .frame(width: 200)
                    }
                }

                // Steps
                AtelierSlider("Steps", value: Binding(
                    get: { Float(steps) },
                    set: { steps = Int($0) }
                ), in: 1...100, step: 1, unit: "", accessibilityHint: "Number of denoising steps")

                // Guidance Scale
                AtelierSlider("Guidance Scale", value: $guidanceScale, in: 1...20, step: 0.5, unit: "", accessibilityHint: "How closely to follow the prompt")

                // Seed
                HStack {
                    Text("Seed")
                        .font(DesignTokens.Typography.labelMedium)
                    Spacer()
                    TextField("Random", value: $seed, formatter: NumberFormatter())
                        .keyboardType(.numberPad)
                        .font(DesignTokens.Typography.monoSmall)
                        .padding(DesignTokens.Spacing.sm)
                        .background(AtelierColors.panelBackground)
                        .clipShape(RoundedRectangle(cornerRadius: DesignTokens.CornerRadius.sm))
                        .frame(width: 120)
                    AtelierButton("Random", systemImage: "dice", style: .ghost, size: .small) {
                        seed = UInt64.random(in: 0...UInt64.max)
                    }
                }

                // Scheduler
                HStack {
                    Text("Scheduler")
                        .font(DesignTokens.Typography.labelMedium)
                    Spacer()
                    Picker("", selection: $scheduler) {
                        ForEach(CoreMLGenerationService.SchedulerType.allCases, id: \.self) { sched in
                            Text(sched.rawValue).tag(sched)
                        }
                    }
                    .pickerStyle(.menu)
                }
            }
        }
    }

    private var generateButton: some View {
        AtelierButton(
            service.isModelLoaded ? "Generate" : "Load Model & Generate",
            systemImage: "wand.and.stars",
            style: .primary,
            size: .large,
            isEnabled: !prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !service.isGenerating,
            isLoading: service.isGenerating
        ) {
            generate()
        }
    }

    private func progressSection(progress: Float, step: Int, total: Int) -> some View {
        AtelierCard {
            VStack(spacing: DesignTokens.Spacing.sm) {
                ProgressView(value: progress)
                    .progressViewStyle(.linear)
                    .tint(AtelierColors.brandPrimary)

                HStack {
                    Text("Step \(step) of \(total)")
                        .font(DesignTokens.Typography.labelMedium)
                    Spacer()
                    Text("\(Int(progress * 100))%")
                        .font(DesignTokens.Typography.monoMedium)
                        .foregroundStyle(AtelierColors.brandPrimary)
                }

                AtelierButton("Cancel", systemImage: "xmark.circle", style: .destructive, size: .small) {
                    service.cancelGeneration()
                }
            }
        }
    }

    private var resultsSection: some View {
        AtelierCard {
            VStack(alignment: .leading, spacing: DesignTokens.Spacing.sm) {
                Text("Results")
                    .font(DesignTokens.Typography.labelMedium)
                    .foregroundStyle(AtelierColors.textSecondary)

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: DesignTokens.Spacing.md) {
                        ForEach(generatedImages.indices, id: \.self) { index in
                            Image(uiImage: generatedImages[index])
                                .resizable()
                                .aspectRatio(contentMode: .fit)
                                .frame(height: 200)
                                .clipShape(RoundedRectangle(cornerRadius: DesignTokens.CornerRadius.md))
                                .overlay(
                                    RoundedRectangle(cornerRadius: DesignTokens.CornerRadius.md)
                                        .stroke(AtelierColors.interactiveNormal.opacity(0.2), lineWidth: 1)
                                )
                                .contextMenu {
                                    Button {
                                        saveImage(generatedImages[index])
                                    } label: {
                                        Label("Save to Photos", systemImage: "square.and.arrow.down")
                                    }
                                    Button {
                                        copyImage(generatedImages[index])
                                    } label: {
                                        Label("Copy", systemImage: "doc.on.doc")
                                    }
                                }
                        }
                    }
                }

                HStack {
                    AtelierButton("Clear", systemImage: "trash", style: .ghost, size: .small) {
                        generatedImages = []
                    }
                    Spacer()
                    AtelierButton("Save All", systemImage: "square.and.arrow.down", style: .primary, size: .small) {
                        generatedImages.forEach(saveImage)
                    }
                }
            }
        }
    }

    // MARK: - Actions

    private func generate() {
        guard !prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }

        // Load model if needed
        if !service.isModelLoaded || service.currentModel != selectedModel {
            Task {
                do {
                    try await service.loadModel(selectedModel)
                    await runGeneration()
                } catch {
                    errorMessage = error.localizedDescription
                    showError = true
                }
            }
        } else {
            Task { await runGeneration() }
        }
    }

    private func runGeneration() async {
        let request = CoreMLGenerationService.GenerationRequest(
            prompt: prompt,
            negativePrompt: negativePrompt.isEmpty ? nil : negativePrompt,
            modelType: selectedModel,
            width: width,
            height: height,
            steps: steps,
            guidanceScale: guidanceScale,
            seed: seed,
            schedulerType: scheduler,
            image: initImage?.cgImage,
            mask: maskImage?.cgImage,
            strength: strength
        )

        _ = await service.generate(request: request)
    }

    private func saveImage(_ image: UIImage) {
        UIImageWriteToSavedPhotosAlbum(image, nil, nil, nil)
    }

    private func copyImage(_ image: UIImage) {
        UIPasteboard.general.image = image
    }

    private let promptTemplates = [
        "fashion sketch, technical drawing, flat lay",
        "photorealistic dress, silk fabric, studio lighting",
        "seamless floral pattern, tileable, textile design",
        "avant-garde outfit, runway, editorial photography",
        "knitwear texture, close up, detailed stitches",
        "denim jeans, worn texture, product photography"
    ]
}

// MARK: - Image Picker

struct ImagePicker: UIViewControllerRepresentable {
    @Binding var image: UIImage?
    @Environment(\.dismiss) private var dismiss

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.delegate = context.coordinator
        picker.sourceType = .photoLibrary
        return picker
    }

    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let parent: ImagePicker

        init(_ parent: ImagePicker) {
            self.parent = parent
        }

        func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            if let image = info[.originalImage] as? UIImage {
                parent.image = image
            }
            parent.dismiss()
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            parent.dismiss()
        }
    }
}

// MARK: - Preview

#Preview {
    CoreMLGenerationView()
}
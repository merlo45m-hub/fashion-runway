import Foundation
import SwiftUI
import Combine
import PencilKit
import CoreML
import Vision

@MainActor
final class AIService: ObservableObject {
    @Published var messages: [AssistantMessage] = []
    @Published var isGenerating = false
    @Published var currentTask: String = ""
    @Published var generationProgress: Double = 0
    @Published var error: String?
    @Published var availableModels: [CoreMLModelInfo] = []

    private var cancellables = Set<AnyCancellable>()
    private var generationModels: [GenerationTask: MLModel] = [:]

    struct AssistantMessage: Identifiable {
        let id = UUID()
        let content: String
        let isUser: Bool
        let timestamp: Date
        var generatedImages: [UIImage]?
    }

    enum GenerationTask: String, CaseIterable, Identifiable {
        case sketchToRender = "sketch_to_render"
        case printGeneration = "print_generation"
        case recolor = "recolor"
        case modelPreview = "model_preview"

        var id: String { rawValue }

        var displayName: String {
            switch self {
            case .sketchToRender: return "Sketch to Render"
            case .printGeneration: return "Generate Print"
            case .recolor: return "Recolor Design"
            case .modelPreview: return "Model Preview"
            }
        }

        var icon: String {
            switch self {
            case .sketchToRender: return "wand.and.stars"
            case .printGeneration: return "square.grid.2x2"
            case .recolor: return "paintpalette"
            case .modelPreview: return "figure.stand"
            }
        }

        var modelFilename: String {
            switch self {
            case .sketchToRender: return "StableDiffusion_SketchToRender"
            case .printGeneration: return "StableDiffusion_PrintGeneration"
            case .recolor: return "StableDiffusion_Recolor"
            case .modelPreview: return "StableDiffusion_ModelPreview"
            }
        }

        var defaultPrompt: String {
            switch self {
            case .sketchToRender: return "photorealistic fashion render, professional photography, studio lighting, high detail, 8k"
            case .printGeneration: return "seamless fabric pattern, tileable, repeatable, fashion textile design"
            case .recolor: return "color variation, maintain original structure and details"
            case .modelPreview: return "on-model preview, runway photography, editorial quality"
            }
        }
    }

    struct CoreMLModelInfo: Identifiable {
        let id = UUID()
        let name: String
        let task: GenerationTask
        let isLoaded: Bool
        let description: String
    }

    init() {
        scanForModels()
    }

    func sendMessage(_ text: String, project: DesignProject) {
        let userMessage = AssistantMessage(
            content: text,
            isUser: true,
            timestamp: Date()
        )
        messages.append(userMessage)

        Task {
            await processDesignQuery(text, project: project)
        }
    }

    func generateWithCurrentCanvas(task: String, project: DesignProject) {
        guard let genTask = GenerationTask(rawValue: task) else { return }

        currentTask = task
        isGenerating = true
        generationProgress = 0
        error = nil

        guard let canvasImage = getCanvasImage(from: project) else {
            handleError("No canvas content to generate from")
            return
        }

        Task {
            await generateImageLocally(task: genTask, prompt: buildPrompt(for: genTask, project: project), inputImage: canvasImage)
        }
    }

    private func processDesignQuery(_ query: String, project: DesignProject) async {
        let response = await generateDesignSuggestion(for: query, project: project)

        let aiMessage = AssistantMessage(
            content: response,
            isUser: false,
            timestamp: Date()
        )
        messages.append(aiMessage)
    }

    private func generateDesignSuggestion(for query: String, project: DesignProject) async -> String {
        return "I understand you're asking about \"\(query)\". As your design assistant, I can help with fabric suggestions, silhouette advice, color coordination, and technical specifications. What specific aspect would you like guidance on?"
    }

    private func buildPrompt(for task: GenerationTask, project: DesignProject) -> String {
        var prompt = task.defaultPrompt

        if let croquisID = project.selectedCroquisID,
           let croquis = project.layers.first(where: { $0.id == croquisID }) {
            prompt += ", on \(croquis.name) silhouette"
        }

        return prompt
    }

    private func getCanvasImage(from project: DesignProject) -> UIImage? {
        var combinedImage: UIImage?
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: project.canvasWidth, height: project.canvasHeight))

        combinedImage = renderer.image { context in
            for layer in project.layers where layer.isVisible {
                if let drawing = try? PKDrawing(data: layer.drawingData),
                   !drawing.bounds.isEmpty {
                    let image = drawing.image(from: drawing.bounds, scale: 1.0)
                    image.draw(in: CGRect(origin: .zero, size: CGSize(width: project.canvasWidth, height: project.canvasHeight)),
                              blendMode: layer.blendMode.cgBlendMode,
                              alpha: layer.opacity)
                }
            }
        }

        return combinedImage
    }

    private func scanForModels() {
        let bundle = Bundle.main
        var foundModels: [CoreMLModelInfo] = []

        for task in GenerationTask.allCases {
            let modelName = task.modelFilename
            let modelURL = bundle.url(forResource: modelName, withExtension: "mlmodelc") ??
                          bundle.url(forResource: modelName, withExtension: "mlmodel")

            let isLoaded = generationModels[task] != nil
            let exists = modelURL != nil

            foundModels.append(CoreMLModelInfo(
                name: modelName,
                task: task,
                isLoaded: isLoaded && exists,
                description: exists ? "Ready for local generation" : "Add \(modelName).mlmodelc to app bundle"
            ))
        }

        availableModels = foundModels
    }

    func loadModel(for task: GenerationTask) async throws {
        let modelName = task.modelFilename
        let bundle = Bundle.main

        guard let modelURL = bundle.url(forResource: modelName, withExtension: "mlmodelc") ??
                        bundle.url(forResource: modelName, withExtension: "mlmodel") else {
            throw AIError.modelNotFound("Model \(modelName) not found in app bundle. Add Core ML model for \(task.displayName).")
        }

        let config = MLModelConfiguration()
        config.computeUnits = .all

        do {
            let model = try MLModel(contentsOf: modelURL, configuration: config)
            generationModels[task] = model
            scanForModels()
        } catch {
            throw AIError.modelLoadFailed("Failed to load \(modelName): \(error.localizedDescription)")
        }
    }

    private func generateImageLocally(task: GenerationTask, prompt: String, inputImage: UIImage) async {
        do {
            try await ensureModelLoaded(for: task)

            guard let model = generationModels[task] else {
                handleError("Model not loaded for \(task.displayName)")
                return
            }

            let resultImages = try await runGeneration(model: model, task: task, prompt: prompt, inputImage: inputImage)

            let aiMessage = AssistantMessage(
                content: "Here's your generated \(task.displayName.lowercased()):",
                isUser: false,
                timestamp: Date(),
                generatedImages: resultImages
            )
            messages.append(aiMessage)

        } catch {
            handleError(error.localizedDescription)
        }

        isGenerating = false
        generationProgress = 1.0
    }

    private func ensureModelLoaded(for task: GenerationTask) async throws {
        if generationModels[task] == nil {
            try await loadModel(for: task)
        }
    }

    private func runGeneration(model: MLModel, task: GenerationTask, prompt: String, inputImage: UIImage) async throws -> [UIImage] {
        generationProgress = 0.1

        guard let inputBuffer = preprocessImage(inputImage, for: task) else {
            throw AIError.preprocessingFailed("Failed to preprocess input image")
        }

        generationProgress = 0.3

        let input = try createModelInput(prompt: prompt, imageBuffer: inputBuffer, for: task)
        generationProgress = 0.5

        let output = try await model.prediction(from: input)
        generationProgress = 0.8

        let resultImages = try postprocessOutput(output, for: task)
        generationProgress = 1.0

        return resultImages
    }

    private func preprocessImage(_ image: UIImage, for task: GenerationTask) -> CVPixelBuffer? {
        let targetSize: CGSize
        switch task {
        case .sketchToRender, .modelPreview: targetSize = CGSize(width: 512, height: 512)
        case .printGeneration: targetSize = CGSize(width: 512, height: 512)
        case .recolor: targetSize = CGSize(width: 512, height: 512)
        }

        let renderer = UIGraphicsImageRenderer(size: targetSize)
        let resizedImage = renderer.image { _ in
            image.draw(in: CGRect(origin: .zero, size: targetSize))
        }

        guard let cgImage = resizedImage.cgImage else { return nil }

        let attrs = [
            kCVPixelBufferCGImageCompatibilityKey: kCFBooleanTrue,
            kCVPixelBufferCGBitmapContextCompatibilityKey: kCFBooleanTrue
        ] as CFDictionary

        var pixelBuffer: CVPixelBuffer?
        let status = CVPixelBufferCreate(
            kCFAllocatorDefault,
            Int(targetSize.width),
            Int(targetSize.height),
            kCVPixelFormatType_32ARGB,
            attrs,
            &pixelBuffer
        )

        guard status == kCVReturnSuccess, let buffer = pixelBuffer else { return nil }

        CVPixelBufferLockBaseAddress(buffer, [])
        let context = CGContext(
            data: CVPixelBufferGetBaseAddress(buffer),
            width: Int(targetSize.width),
            height: Int(targetSize.height),
            bitsPerComponent: 8,
            bytesPerRow: CVPixelBufferGetBytesPerRow(buffer),
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.noneSkipFirst.rawValue
        )

        context?.draw(cgImage, in: CGRect(origin: .zero, size: targetSize))
        CVPixelBufferUnlockBaseAddress(buffer, [])

        return buffer
    }

    private func createModelInput(prompt: String, imageBuffer: CVPixelBuffer, for task: GenerationTask) throws -> MLFeatureProvider {
        let promptEmbedding = embedPrompt(prompt)

        let inputFeatures: [String: MLFeatureValue] = [
            "image": MLFeatureValue(pixelBuffer: imageBuffer),
            "prompt": MLFeatureValue(string: prompt),
            "prompt_embedding": MLFeatureValue(multiArray: try MLMultiArray(promptEmbedding))
        ]

        return try MLDictionaryFeatureProvider(dictionary: inputFeatures)
    }

    private func embedPrompt(_ prompt: String) -> [Float] {
        let words = prompt.lowercased().split(separator: " ")
        var embedding = Array(repeating: Float(0), count: 768)

        for (i, word) in words.enumerated() where i < 768 {
            embedding[i] = Float(word.hashValue % 1000) / 1000.0
        }

        return embedding
    }

    private func postprocessOutput(_ output: MLFeatureProvider, for task: GenerationTask) throws -> [UIImage] {
        guard let multiArray = output.featureValue(for: "output")?.multiArrayValue ??
                       output.featureValue(for: "generated_image")?.multiArrayValue ??
                       output.featureValue(for: "image")?.multiArrayValue else {
            throw AIError.postprocessingFailed("No output image from model")
        }

        let channels = multiArray.shape[0].intValue
        let height = multiArray.shape[1].intValue
        let width = multiArray.shape[2].intValue

        guard channels == 3 || channels == 4 else {
            throw AIError.postprocessingFailed("Unexpected channel count: \(channels)")
        }

        var pixelData = [UInt8](repeating: 0, count: width * height * 4)
        let ptr = UnsafeMutablePointer<Float32>(OpaquePointer(multiArray.dataPointer))

        for y in 0..<height {
            for x in 0..<width {
                let baseIdx = (y * width + x) * 4
                let r = UInt8(max(0, min(255, Int(ptr[(0 * height + y) * width + x] * 255))))
                let g = UInt8(max(0, min(255, Int(ptr[(1 * height + y) * width + x] * 255))))
                let b = UInt8(max(0, min(255, Int(ptr[(2 * height + y) * width + x] * 255))))
                let a = channels == 4 ? UInt8(max(0, min(255, Int(ptr[(3 * height + y) * width + x] * 255)))) : 255

                pixelData[baseIdx] = r
                pixelData[baseIdx + 1] = g
                pixelData[baseIdx + 2] = b
                pixelData[baseIdx + 3] = a
            }
        }

        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let bitmapInfo = CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue)
        guard let provider = CGDataProvider(data: Data(pixelData) as CFData),
              let cgImage = CGImage(
                width: width,
                height: height,
                bitsPerComponent: 8,
                bitsPerPixel: 32,
                bytesPerRow: width * 4,
                space: colorSpace,
                bitmapInfo: bitmapInfo,
                provider: provider,
                decode: nil,
                shouldInterpolate: true,
                intent: .defaultIntent
              ) else {
            throw AIError.postprocessingFailed("Failed to create CGImage from output")
        }

        return [UIImage(cgImage: cgImage)]
    }

    private func handleError(_ message: String) {
        error = message
        let aiMessage = AssistantMessage(
            content: "Sorry, I encountered an error: \(message)",
            isUser: false,
            timestamp: Date()
        )
        messages.append(aiMessage)
    }
}

enum AIError: LocalizedError {
    case modelNotFound(String)
    case modelLoadFailed(String)
    case preprocessingFailed(String)
    case postprocessingFailed(String)
    case generationFailed(String)
    case cancelled
    case timeout
    case noCanvasContent

    var errorDescription: String? {
        switch self {
        case .modelNotFound(let msg): return "Model not found: \(msg)"
        case .modelLoadFailed(let msg): return "Model load failed: \(msg)"
        case .preprocessingFailed(let msg): return "Preprocessing failed: \(msg)"
        case .postprocessingFailed(let msg): return "Postprocessing failed: \(msg)"
        case .generationFailed(let msg): return "Generation failed: \(msg)"
        case .cancelled: return "Generation was cancelled"
        case .timeout: return "Generation timed out"
        case .noCanvasContent: return "No canvas content available"
        }
    }
}

extension LayerBlendMode {
    var cgBlendMode: CGBlendMode {
        switch self {
        case .normal: return .normal
        case .multiply: return .multiply
        case .screen: return .screen
        case .overlay: return .overlay
        case .softLight: return .softLight
        case .hardLight: return .hardLight
        case .colorDodge: return .colorDodge
        case .colorBurn: return .colorBurn
        case .darken: return .darken
        case .lighten: return .lighten
        case .difference: return .difference
        case .exclusion: return .exclusion
        case .hue: return .hue
        case .saturation: return .saturation
        case .color: return .color
        case .luminosity: return .luminosity
        }
    }
}
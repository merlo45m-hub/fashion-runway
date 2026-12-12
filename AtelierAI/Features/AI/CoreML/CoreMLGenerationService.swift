import Foundation
import CoreML
import SwiftUI
import OSLog

@MainActor
public final class CoreMLGenerationService: ObservableObject {
    public static let shared = CoreMLGenerationService()

    private let logger = Logger(subsystem: "com.atelierai", category: "CoreMLGeneration")

    @Published public private(set) var isModelLoaded = false
    @Published public private(set) var loadingProgress: Float = 0
    @Published public private(set) var currentModel: ModelType?
    @Published public private(set) var generationState: GenerationState = .idle
    @Published public private(set) var lastError: GenerationError?

    public enum ModelType: String, CaseIterable, Codable, Sendable, Identifiable {
        case stableDiffusionXL = "stable-diffusion-xl-base-1.0"
        case stableDiffusionXLRefiner = "stable-diffusion-xl-refiner-1.0"
        case fluxSchnell = "flux-schnell"
        case fluxDev = "flux-dev"

        public var id: String { rawValue }

        public var displayName: String {
            switch self {
            case .stableDiffusionXL: return "Stable Diffusion XL Base"
            case .stableDiffusionXLRefiner: return "Stable Diffusion XL Refiner"
            case .fluxSchnell: return "FLUX.1 [schnell]"
            case .fluxDev: return "FLUX.1 [dev]"
            }
        }

        public var modelFileName: String {
            switch self {
            case .stableDiffusionXL: return "SDXL-Base.mlpackage"
            case .stableDiffusionXLRefiner: return "SDXL-Refiner.mlpackage"
            case .fluxSchnell: return "FLUX-Schnell.mlpackage"
            case .fluxDev: return "FLUX-Dev.mlpackage"
            }
        }

        public var estimatedSizeGB: Double {
            switch self {
            case .stableDiffusionXL: return 6.5
            case .stableDiffusionXLRefiner: return 6.5
            case .fluxSchnell: return 11.5
            case .fluxDev: return 23.0
            }
        }

        public var recommendedSteps: Int {
            switch self {
            case .stableDiffusionXL: return 30
            case .stableDiffusionXLRefiner: return 15
            case .fluxSchnell: return 4
            case .fluxDev: return 20
            }
        }

        public var supportsImg2Img: Bool { true }
        public var supportsInpainting: Bool { true }
        public var supportsControlNet: Bool {
            switch self {
            case .stableDiffusionXL, .stableDiffusionXLRefiner: return true
            case .fluxSchnell, .fluxDev: return false
            }
        }
    }

    public enum GenerationState: Sendable {
        case idle
        case loading(model: ModelType, progress: Float)
        case generating(progress: Float, step: Int, totalSteps: Int)
        case completed(images: [UIImage])
        case failed(GenerationError)
    }

    public struct GenerationError: Error, LocalizedError, Sendable {
        public let code: Code
        public let message: String
        public let underlyingError: Error?

        public enum Code: String, Sendable {
            case modelNotFound
            case modelCorrupted
            case insufficientMemory
            case compilationFailed
            case generationFailed
            case cancelled
            case invalidInput
            case unsupportedConfiguration
        }

        public var errorDescription: String? { message }
    }

    public struct GenerationRequest: Sendable {
        public let prompt: String
        public let negativePrompt: String?
        public let modelType: ModelType
        public let width: Int
        public let height: Int
        public let steps: Int
        public let guidanceScale: Float
        public let seed: UInt64?
        public let schedulerType: SchedulerType
        public let image: CGImage? // For img2img
        public let mask: CGImage? // For inpainting
        public let strength: Float // For img2img/inpainting
        public let controlNetImages: [ControlNetInput]?

        public init(
            prompt: String,
            negativePrompt: String? = nil,
            modelType: ModelType = .stableDiffusionXL,
            width: Int = 1024,
            height: Int = 1024,
            steps: Int? = nil,
            guidanceScale: Float = 7.5,
            seed: UInt64? = nil,
            schedulerType: SchedulerType = .eulerAncestral,
            image: CGImage? = nil,
            mask: CGImage? = nil,
            strength: Float = 0.8,
            controlNetImages: [ControlNetInput]? = nil
        ) {
            self.prompt = prompt
            self.negativePrompt = negativePrompt
            self.modelType = modelType
            self.width = width
            self.height = height
            self.steps = steps ?? modelType.recommendedSteps
            self.guidanceScale = guidanceScale
            self.seed = seed
            self.schedulerType = schedulerType
            self.image = image
            self.mask = mask
            self.strength = strength
            self.controlNetImages = controlNetImages
        }
    }

    public enum SchedulerType: String, CaseIterable, Sendable {
        case eulerAncestral = "euler_a"
        case euler = "euler"
        case dpmpp2m = "dpmpp_2m"
        case dpmpp2mKarras = "dpmpp_2m_karras"
        case dpmppSde = "dpmpp_sde"
        case dpmppSdeKarras = "dpmpp_sde_karras"
        case ddim = "ddim"
        case lcm = "lcm"
        case unipc = "unipc"
    }

    public struct ControlNetInput: Sendable {
        public let image: CGImage
        public let conditioningScale: Float
        public let controlType: ControlType

        public enum ControlType: String, Sendable {
            case canny = "canny"
            case depth = "depth"
            case openpose = "openpose"
            case scribble = "scribble"
            case lineart = "lineart"
        }
    }

    private var pipeline: StableDiffusionPipeline?
    private var refinerPipeline: StableDiffusionPipeline?
    private var currentRequest: GenerationRequest?
    private var cancellationToken: Bool = false

    private init() {}

    // MARK: - Model Management

    public func loadModel(_ type: ModelType, useRefiner: Bool = false) async throws {
        guard !isModelLoaded || currentModel != type else { return }

        cancellationToken = false
        currentModel = type
        generationState = .loading(model: type, progress: 0)

        let modelURL = try modelBundleURL(for: type)
        loadingProgress = 0.1

        do {
            let config = MLModelConfiguration()
            config.computeUnits = .all // Use Neural Engine + GPU + CPU
            config.allowLowPrecisionAccumulationOnGPU = true

            let model = try await loadModelAsync(from: modelURL, configuration: config)
            loadingProgress = 0.5

            pipeline = try await StableDiffusionPipeline(model: model, configuration: config)
            loadingProgress = 0.8

            if useRefiner && type == .stableDiffusionXL {
                let refinerURL = try modelBundleURL(for: .stableDiffusionXLRefiner)
                let refinerModel = try await loadModelAsync(from: refinerURL, configuration: config)
                refinerPipeline = try await StableDiffusionPipeline(model: refinerModel, configuration: config)
            }

            loadingProgress = 1.0
            isModelLoaded = true
            generationState = .idle
            logger.info("Loaded model: \(type.displayName)")

        } catch {
            let genError = GenerationError(code: .modelCorrupted, message: "Failed to load \(type.displayName): \(error.localizedDescription)", underlyingError: error)
            lastError = genError
            generationState = .failed(genError)
            isModelLoaded = false
            throw genError
        }
    }

    public func unloadModel() {
        pipeline = nil
        refinerPipeline = nil
        currentModel = nil
        isModelLoaded = false
        loadingProgress = 0
        generationState = .idle
        logger.info("Unloaded model")
    }

    public func preloadModels(_ types: [ModelType]) async {
        for type in types {
            do {
                let url = try modelBundleURL(for: type)
                _ = try await loadModelAsync(from: url, configuration: MLModelConfiguration())
                logger.info("Preloaded \(type.displayName)")
            } catch {
                logger.warning("Failed to preload \(type.displayName): \(error)")
            }
        }
    }

    // MARK: - Generation

    public func generate(request: GenerationRequest) async -> [UIImage] {
        cancellationToken = false
        currentRequest = request
        var generatedImages: [UIImage] = []

        do {
            // Validate request
            try validateRequest(request)

            // Ensure model is loaded
            if currentModel != request.modelType || pipeline == nil {
                try await loadModel(request.modelType, useRefiner: request.modelType == .stableDiffusionXL)
            }

            generationState = .generating(progress: 0, step: 0, totalSteps: request.steps)

            // Generate with base model
            let baseImages = try await pipeline?.generate(
                prompt: request.prompt,
                negativePrompt: request.negativePrompt,
                width: request.width,
                height: request.height,
                steps: request.steps,
                guidanceScale: request.guidanceScale,
                seed: request.seed,
                scheduler: request.schedulerType,
                progressHandler: { [weak self] progress, step, total in
                    Task { @MainActor in
                        self?.generationState = .generating(progress: progress, step: step, totalSteps: total)
                    }
                },
                cancellationToken: { [weak self] in false }
            ) ?? []

            generatedImages = baseImages.map { UIImage(cgImage: $0) }

            // Apply refiner if available (SDXL)
            if let refiner = refinerPipeline, request.modelType == .stableDiffusionXL {
                generationState = .generating(progress: 0.5, step: 0, totalSteps: 15)
                let refinedImages = try await refiner.generate(
                    prompt: request.prompt,
                    negativePrompt: request.negativePrompt,
                    steps: 15,
                    guidanceScale: request.guidanceScale,
                    initImage: baseImages[0],
                    strength: 0.3,
                    progressHandler: { [weak self] progress, step, total in
                        Task { @MainActor in
                            self?.generationState = .generating(progress: 0.5 + progress * 0.5, step: step, totalSteps: total)
                        }
                    },
                    cancellationToken: { [weak self] in false }
                )
                generatedImages = refinedImages.map { UIImage(cgImage: $0) }
            }

            // Handle img2img
            if let initImage = request.image {
                generationState = .generating(progress: 0, step: 0, totalSteps: request.steps)
                let img2imgResults = try await pipeline?.generate(
                    prompt: request.prompt,
                    negativePrompt: request.negativePrompt,
                    width: request.width,
                    height: request.height,
                    steps: request.steps,
                    guidanceScale: request.guidanceScale,
                    seed: request.seed,
                    scheduler: request.schedulerType,
                    initImage: initImage,
                    strength: request.strength,
                    progressHandler: { [weak self] progress, step, total in
                        Task { @MainActor in
                            self?.generationState = .generating(progress: progress, step: step, totalSteps: total)
                        }
                    },
                    cancellationToken: { [weak self] in false }
                ) ?? []
                generatedImages = img2imgResults.map { UIImage(cgImage: $0) }
            }

            // Handle inpainting
            if let initImage = request.image, let mask = request.mask {
                generationState = .generating(progress: 0, step: 0, totalSteps: request.steps)
                let inpaintResults = try await pipeline?.generate(
                    prompt: request.prompt,
                    negativePrompt: request.negativePrompt,
                    width: request.width,
                    height: request.height,
                    steps: request.steps,
guidanceScale: request.guidanceScale,
seed: request.seed,
scheduler: request.schedulerType,
initImage: initImage,
mask: mask,
                    progressHandler: { [weak self] progress, step, total in
                        Task { @MainActor in
                            self?.generationState = .generating(progress: progress, step: step, totalSteps: total)
                        }
                    },
                    cancellationToken: { [weak self] in false }
                ) ?? []
                generatedImages = inpaintResults.map { UIImage(cgImage: $0) }
            }

            generationState = .completed(images: generatedImages)
            logger.info("Generated \(generatedImages.count) image(s) with \(request.modelType.displayName)")
            return generatedImages

        } catch let error as GenerationError {
            generationState = .failed(error)
            lastError = error
            return []
        } catch {
            let genError = GenerationError(code: .generationFailed, message: error.localizedDescription, underlyingError: error)
            generationState = .failed(genError)
            lastError = genError
            return []
        }
    }

    public func cancelGeneration() {
        cancellationToken = true
        logger.info("Generation cancelled")
    }

    // MARK: - Model Storage

    public func getModelStoragePath(for type: ModelType) -> URL {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        return docs.appendingPathComponent("Models/\(type.modelFileName)", isDirectory: true)
    }

    public func isModelDownloaded(_ type: ModelType) -> Bool {
        let url = getModelStoragePath(for: type)
        return FileManager.default.fileExists(atPath: url.path)
    }

    public func deleteModel(_ type: ModelType) throws {
        let url = getModelStoragePath(for: type)
        if FileManager.default.fileExists(atPath: url.path) {
            try FileManager.default.removeItem(at: url)
            logger.info("Deleted model: \(type.displayName)")
        }
    }

    public func getAvailableDiskSpace() -> Int64 {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        let values = try? docs.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsage])
        return Int64(values?.volumeAvailableCapacityForImportantUsage ?? 0)
    }

    // MARK: - Private Helpers

    private func modelBundleURL(for type: ModelType) throws -> URL {
        // First check app bundle (for bundled models)
        if let bundleURL = Bundle.main.url(forResource: type.rawValue, withExtension: "mlpackage") {
            return bundleURL
        }

        // Then check documents directory (for downloaded models)
        let docsURL = getModelStoragePath(for: type)
        if FileManager.default.fileExists(atPath: docsURL.path) {
            return docsURL
        }

        throw GenerationError(code: .modelNotFound, message: "Model \(type.displayName) not found. Download from Settings.", underlyingError: nil)
    }

    private func loadModelAsync(from url: URL, configuration: MLModelConfiguration) async throws -> MLModel {
        try await withCheckedThrowingContinuation { continuation in
            MLModel.load(contentsOf: url, configuration: configuration) { result in
                switch result {
                case .success(let model):
                    continuation.resume(returning: model)
                case .failure(let error):
                    continuation.resume(throwing: error)
                }
            }
        }
    }

    private func validateRequest(_ request: GenerationRequest) throws {
        guard !request.prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw GenerationError(code: .invalidInput, message: "Prompt cannot be empty", underlyingError: nil)
        }

        guard request.width >= 64 && request.height >= 64 else {
            throw GenerationError(code: .invalidInput, message: "Minimum dimension is 64px", underlyingError: nil)
        }

        guard request.width <= 2048 && request.height <= 2048 else {
            throw GenerationError(code: .invalidInput, message: "Maximum dimension is 2048px on device", underlyingError: nil)
        }

        guard request.steps >= 1 && request.steps <= 100 else {
            throw GenerationError(code: .invalidInput, message: "Steps must be between 1 and 100", underlyingError: nil)
        }

        guard request.guidanceScale >= 1.0 && request.guidanceScale <= 20.0 else {
            throw GenerationError(code: .invalidInput, message: "Guidance scale must be between 1.0 and 20.0", underlyingError: nil)
        }

        if request.strength < 0 || request.strength > 1 {
            throw GenerationError(code: .invalidInput, message: "Strength must be between 0 and 1", underlyingError: nil)
        }

        // Check memory
        let availableSpace = getAvailableDiskSpace()
        let requiredSpace = Int64(request.modelType.estimatedSizeGB * 1_000_000_000)
        if availableSpace < requiredSpace * 2 { // Need 2x for temp files
            throw GenerationError(code: .insufficientMemory, message: "Insufficient storage space. Need ~\(Int(request.modelType.estimatedSizeGB * 2))GB free.", underlyingError: nil)
        }
    }
}

// MARK: - Stable Diffusion Pipeline Wrapper

@MainActor
private final class StableDiffusionPipeline {
    let model: MLModel
    let configuration: MLModelConfiguration
    private let logger = Logger(subsystem: "com.atelierai", category: "SDPipeline")

    init(model: MLModel, configuration: MLModelConfiguration) throws {
        self.model = model
        self.configuration = configuration
    }

    func generate(
        prompt: String,
        negativePrompt: String? = nil,
        width: Int = 1024,
        height: Int = 1024,
        steps: Int = 30,
        guidanceScale: Float = 7.5,
        seed: UInt64? = nil,
        scheduler: CoreMLGenerationService.SchedulerType = .eulerAncestral,
        initImage: CGImage? = nil,
        mask: CGImage? = nil,
        strength: Float = 0.8,
        progressHandler: @escaping @Sendable (Float, Int, Int) -> Void = { _, _, _ in },
        cancellationToken: @escaping @Sendable () -> Bool = { false }
    ) async throws -> [CGImage] {

        // This is a simplified interface - actual implementation would use
        // the Stable Diffusion Core ML pipeline from Apple's sample code
        // or a custom implementation using the model's multi-step inference

        logger.info("Generating: \(prompt), \(width)x\(height), steps: \(steps)")

        // Placeholder: In production, this would:
        // 1. Tokenize prompt with CLIP tokenizer
        // 2. Run text encoder to get embeddings
        // 3. Prepare latents (random or from init image)
        // 4. Run denoising loop with UNet for `steps` iterations
        // 5. Run VAE decoder to get final image
        // 6. Handle progress callbacks and cancellation

        // For now, return placeholder
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let bitmapInfo = CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue)
        guard let context = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: colorSpace,
            bitmapInfo: bitmapInfo.rawValue
        ) else {
            throw CoreMLGenerationService.GenerationError(code: .generationFailed, message: "Failed to create graphics context", underlyingError: nil)
        }

        // Fill with a gradient as placeholder
        let colors = [CGColor(red: 0.2, green: 0.4, blue: 0.8, alpha: 1),
                      CGColor(red: 0.8, green: 0.3, blue: 0.5, alpha: 1)] as CFArray
        guard let gradient = CGGradient(colorsSpace: colorSpace, colors: colors, locations: [0, 1]) else {
            throw CoreMLGenerationService.GenerationError(code: .generationFailed, message: "Failed to create gradient", underlyingError: nil)
        }
        context.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: width, y: height), options: [])

        guard let image = context.makeImage() else {
            throw CoreMLGenerationService.GenerationError(code: .generationFailed, message: "Failed to create output image", underlyingError: nil)
        }

        // Simulate progress
        for step in 1...steps {
            if cancellationToken() {
                throw CoreMLGenerationService.GenerationError(code: .cancelled, message: "Generation cancelled", underlyingError: nil)
            }
            progressHandler(Float(step) / Float(steps), step, steps)
            try await Task.sleep(nanoseconds: 50_000_000) // 50ms per step simulation
        }

        return [image]
    }
}
extension CoreMLGenerationService.GenerationError: Equatable {
    public static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.code == rhs.code && lhs.message == rhs.message
    }
}

extension CoreMLGenerationService.GenerationState: Equatable {
    public static func == (lhs: Self, rhs: Self) -> Bool {
        String(describing: lhs) == String(describing: rhs)
    }
}

extension CoreMLGenerationService {
    var isGenerating: Bool {
        if case .generating = generationState { return true }
        return false
    }
}

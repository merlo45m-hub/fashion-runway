import Foundation
import CoreML
import os.log

// MARK: - Secure Model Loader

/// Wrapper around MLModel that verifies integrity before loading
@MainActor
final class SecureModelLoader: ObservableObject {
    static let shared = SecureModelLoader()

    @Published var loadedModels: [String: MLModel] = [:]
    @Published var loadingStates: [String: LoadingState] = [:]
    @Published var lastError: String?

    private let verifier = ModelVerifier.shared
    private let logger = Logger(subsystem: "com.atelierai", category: "ModelLoader")

    enum LoadingState: Equatable {
        case notLoaded
        case loading
        case loaded
        case failed(String)
    }

    private init() {}

    // MARK: - Public API

    /// Load a model with integrity verification
    func loadModel(
        named name: String,
        configuration: MLModelConfiguration = defaultConfiguration()
    ) async throws -> MLModel {
        // Check if already loaded
        if let existing = loadedModels[name] {
            return existing
        }

        // Check loading state
        if loadingStates[name] == .loading {
            // Wait for existing load to complete
            while loadingStates[name] == .loading {
                try await Task.sleep(nanoseconds: 100_000_000) // 100ms
            }
            if let loaded = loadedModels[name] {
                return loaded
            }
        }

        loadingStates[name] = .loading
        defer { loadingStates[name] = .notLoaded }

        // Verify model first
        let verification = await verifier.verifyModel(name)
        switch verification {
        case .success:
            logger.info("Model verification passed: \(name)")
        case .failure(_, let error):
            let msg = "Model verification failed for \(name): \(error.localizedDescription)"
            logger.error("\(msg)")
            loadingStates[name] = .failed(msg)
            throw error
        }

        // Load model
        do {
            guard let modelURL = Bundle.main.url(forResource: modelFilename(for: name), withExtension: nil) else {
                throw ModelSigningError.bundleNotFound(name)
            }

            let model = try MLModel(contentsOf: modelURL, configuration: configuration)
            loadedModels[name] = model
            loadingStates[name] = .loaded

            logger.info("Model loaded successfully: \(name)")
            return model
        } catch {
            let msg = "Failed to load model \(name): \(error.localizedDescription)"
            logger.error("\(msg)")
            loadingStates[name] = .failed(msg)
            throw error
        }
    }

    /// Load multiple models concurrently
    func loadModels(_ names: [String]) async throws -> [String: MLModel] {
        try await withThrowingTaskGroup(of: (String, MLModel).self) { group in
            for name in names {
                group.addTask {
                    let model = try await self.loadModel(named: name)
                    return (name, model)
                }
            }

            var results: [String: MLModel] = [:]
            for try await (name, model) in group {
                results[name] = model
            }
            return results
        }
    }

    /// Preload all generation models
    func preloadGenerationModels() async {
        let modelNames = AIService.GenerationTask.allCases.map { $0.displayName }
        do {
            _ = try await loadModels(modelNames)
        } catch {
            lastError = error.localizedDescription
        }
    }

    /// Unload a model to free memory
    func unloadModel(_ name: String) {
        loadedModels.removeValue(forKey: name)
        loadingStates[name] = .notLoaded
    }

    /// Unload all models
    func unloadAllModels() {
        loadedModels.removeAll()
        loadingStates.removeAll()
    }

    // MARK: - Helpers

    private func modelFilename(for name: String) -> String {
        // Map display names to filenames
        switch name {
        case "Sketch to Render": return "StableDiffusion_SketchToRender"
        case "Generate Print": return "StableDiffusion_PrintGeneration"
        case "Recolor Design": return "StableDiffusion_Recolor"
        case "Model Preview": return "StableDiffusion_ModelPreview"
        default: return name.replacingOccurrences(of: " ", with: "_")
        }
    }

    nonisolated private static func defaultConfiguration() -> MLModelConfiguration {
        let config = MLModelConfiguration()
        config.computeUnits = .all
        config.allowLowPrecisionAccumulationOnGPU = true
        return config
    }
}

// MARK: - Logger

private let logger = OSLog(subsystem: "com.atelierai", category: "ModelLoader")

extension OSLog {
    func info(_ message: String) {
        os_log("%{public}@", log: self, type: .info, message)
    }

    func error(_ message: String) {
        os_log("%{public}@", log: self, type: .error, message)
    }

    func debug(_ message: String) {
        os_log("%{public}@", log: self, type: .debug, message)
    }
}
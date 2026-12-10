import Foundation
import SwiftUI
import Combine

@MainActor
final class AIService: ObservableObject {
    @Published var messages: [AssistantMessage] = []
    @Published var isGenerating = false
    @Published var currentTask: String = ""
    @Published var generationProgress: Double = 0
    @Published var error: String?

    private let baseURL = URL(string: "https://YOUR_GATEWAY_DOMAIN/api/v1")!
    private var cancellables = Set<AnyCancellable>()

    struct AssistantMessage: Identifiable {
        let id = UUID()
        let content: String
        let isUser: Bool
        let timestamp: Date
        var generatedImages: [String]?
    }

    func sendMessage(_ text: String, project: DesignProject) {
        let userMessage = AssistantMessage(
            content: text,
            isUser: true,
            timestamp: Date()
        )
        messages.append(userMessage)

        // Process with on-device AI for design suggestions
        Task {
            await processDesignQuery(text, project: project)
        }
    }

    func generateWithCurrentCanvas(task: String, project: DesignProject) {
        currentTask = task
        isGenerating = true
        generationProgress = 0
        error = nil

        // Get current canvas image
        guard let canvasImage = getCanvasImage(from: project) else {
            handleError("No canvas content to generate from")
            return
        }

        // Upload image and start generation job
        Task {
            await startGenerationJob(
                task: task,
                prompt: buildPrompt(for: task, project: project),
                image: canvasImage
            )
        }
    }

    private func processDesignQuery(_ query: String, project: DesignProject) async {
        // On-device AI processing for design assistance
        // This would use Foundation Models or Core ML

        let response = await generateDesignSuggestion(for: query, project: project)

        let aiMessage = AssistantMessage(
            content: response,
            isUser: false,
            timestamp: Date()
        )
        messages.append(aiMessage)
    }

    private func generateDesignSuggestion(for query: String, project: DesignProject) async -> String {
        // Placeholder for on-device AI
        // In production, use Foundation Models framework
        return "I understand you're asking about \"\(query)\". As your design assistant, I can help with fabric suggestions, silhouette advice, color coordination, and technical specifications. What specific aspect would you like guidance on?"
    }

    private func buildPrompt(for task: String, project: DesignProject) -> String {
        var prompt = "Fashion design "

        switch task {
        case "sketch_to_render":
            prompt += "rendering from sketch, photorealistic, professional fashion photography, studio lighting, high detail, 8k"
        case "print_generation":
            prompt += "seamless fabric pattern, tileable, repeatable, fashion textile design"
        case "recolor":
            prompt += "color variation, maintain original structure and details"
        case "model_preview":
            prompt += "on-model preview, runway photography, editorial quality"
        default:
            prompt += "professional fashion design"
        }

        if let croquisID = project.selectedCroquisID,
           let croquis = project.layers.first(where: { $0.id == croquisID }) {
            prompt += ", on \(croquis.name) silhouette"
        }

        return prompt
    }

    private func getCanvasImage(from project: DesignProject) -> UIImage? {
        // Combine visible layers into a single image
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

    private func startGenerationJob(task: String, prompt: String, image: UIImage) async {
        do {
            // Upload image to storage
            let imageURL = try await uploadImage(image)

            // Create generation job
            let job = try await createGenerationJob(
                task: task,
                prompt: prompt,
                imageURL: imageURL
            )

            // Poll for completion
            let resultURLs = try await pollJobCompletion(jobID: job.job_id)

            // Add result to messages
            let aiMessage = AssistantMessage(
                content: "Here's your generated \(task.replacingOccurrences(of: "_", with: " ")):",
                isUser: false,
                timestamp: Date(),
                generatedImages: resultURLs
            )
            messages.append(aiMessage)

        } catch {
            handleError(error.localizedDescription)
        }

        isGenerating = false
        generationProgress = 1.0
    }

    private func uploadImage(_ image: UIImage) async throws -> String {
        // Upload to Supabase Storage or S3
        // Placeholder implementation
        return "https://storage.example.com/temp/image.png"
    }

    private func createGenerationJob(task: String, prompt: String, imageURL: String) async throws -> GenerationJobResponse {
        let request = GenerationRequest(
            task: task,
            prompt: prompt,
            image_url: imageURL,
            model: "default"
        )

        var urlRequest = URLRequest(url: baseURL.appendingPathComponent("generation/"))
        urlRequest.httpMethod = "POST"
        urlRequest.setValue("application/json", forHTTPHeaderField: "Content-Type")
        urlRequest.httpBody = try JSONEncoder().encode(request)

        let (data, response) = try await URLSession.shared.data(for: urlRequest)

        guard let httpResponse = response as? HTTPURLResponse,
              (200...299).contains(httpResponse.statusCode) else {
            throw AIError.serverError
        }

        return try JSONDecoder().decode(GenerationJobResponse.self, from: data)
    }

    private func pollJobCompletion(jobID: UUID) async throws -> [String] {
        let maxAttempts = 60
        var attempt = 0

        while attempt < maxAttempts {
            try await Task.sleep(nanoseconds: 2_000_000_000) // 2 seconds
            attempt += 1

            let job = try await getJobStatus(jobID: jobID)
            generationProgress = Double(attempt) / Double(maxAttempts)

            switch job.status {
            case "completed":
                return job.result_urls
            case "failed":
                throw AIError.generationFailed(job.error ?? "Unknown error")
            case "cancelled":
                throw AIError.cancelled
            default:
                continue
            }
        }

        throw AIError.timeout
    }

    private func getJobStatus(jobID: UUID) async throws -> JobStatusResponse {
        var urlRequest = URLRequest(url: baseURL.appendingPathComponent("jobs/\(jobID)"))
        urlRequest.httpMethod = "GET"

        let (data, response) = try await URLSession.shared.data(for: urlRequest)

        guard let httpResponse = response as? HTTPURLResponse,
              (200...299).contains(httpResponse.statusCode) else {
            throw AIError.serverError
        }

        return try JSONDecoder().decode(JobStatusResponse.self, from: data)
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

struct GenerationRequest: Encodable {
    let task: String
    let prompt: String
    let image_url: String
    let model: String
}

struct GenerationJobResponse: Decodable {
    let job_id: UUID
    let status: String
}

struct JobStatusResponse: Decodable {
    let job_id: UUID
    let status: String
    let result_urls: [String]
    let error: String?
}

enum AIError: LocalizedError {
    case serverError
    case generationFailed(String)
    case cancelled
    case timeout
    case noCanvasContent

    var errorDescription: String? {
        switch self {
        case .serverError: return "Server error occurred"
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
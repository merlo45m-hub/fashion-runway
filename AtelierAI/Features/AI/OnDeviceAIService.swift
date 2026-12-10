import Foundation
import FoundationModels
import SwiftUI

@MainActor
@available(iOS 18.0, macOS 15.0, *)
final class OnDeviceAIService: ObservableObject {
    @Published var isAvailable = false
    @Published var isProcessing = false
    @Published var lastError: String?

    private var session: LanguageModelSession?
    private let model = SystemLanguageModel.default

    init() {
        checkAvailability()
    }

    private func checkAvailability() {
        Task {
            let availability = await model.availability
            await MainActor.run {
                switch availability {
                case .available:
                    self.isAvailable = true
                    self.initializeSession()
                case .unavailable(let reason):
                    self.isAvailable = false
                    self.lastError = "Foundation Models unavailable: \(reason)"
                }
            }
        }
    }

    private func initializeSession() {
        let instructions = """
        You are AtelierAI, a professional fashion design assistant.
        You help designers with:
        - Fabric recommendations and properties
        - Silhouette and fit advice
        - Color theory and coordination
        - Technical specifications for production
        - Pattern making guidance
        - Sustainable design practices
        
        Keep responses concise, practical, and industry-relevant.
        """
        session = LanguageModelSession(instructions: instructions)
    }

    func generateDesignSuggestion(for query: String, context: DesignContext) async -> String {
        guard isAvailable, let session = session else {
            return "On-device AI is not available. Please check your device compatibility (iOS 18+ required)."
        }

        isProcessing = true
        lastError = nil
        defer { isProcessing = false }

        let prompt = buildPrompt(query: query, context: context)

        do {
            let response = try await session.respond(to: prompt)
            return response.content
        } catch {
            lastError = error.localizedDescription
            return "I encountered an error generating a suggestion. Please try again."
        }
    }

    func generateTechnicalSpecs(for project: DesignProject) async -> String {
        guard isAvailable, let session = session else {
            return "On-device AI is not available."
        }

        isProcessing = true
        lastError = nil
        defer { isProcessing = false }

        let prompt = """
        Generate technical specifications for this fashion design:
        - Name: \(project.name)
        - Canvas: \(Int(project.canvasWidth))x\(Int(project.canvasHeight))
        - Layers: \(project.layers.count)
        - Selected Croquis: \(project.selectedCroquisID?.uuidString ?? "None")
        
        Provide:
        1. Measurements chart (standard sizes)
        2. Fabric requirements (yardage estimates)
        3. Construction notes
        4. Trim and notions list
        """

        do {
            let response = try await session.respond(to: prompt)
            return response.content
        } catch {
            lastError = error.localizedDescription
            return "Failed to generate technical specs."
        }
    }

    func analyzeColorPalette(_ colors: [FabricColor]) async -> String {
        guard isAvailable, let session = session else {
            return "On-device AI is not available."
        }

        isProcessing = true
        lastError = nil
        defer { isProcessing = false }

        let colorDescriptions = colors.map { "RGB(\(Int($0.red*255)), \(Int($0.green*255)), \(Int($0.blue*255)))" }.joined(separator: ", ")

        let prompt = """
        Analyze this fashion color palette: \(colorDescriptions)
        
        Provide:
        1. Color harmony assessment
        2. Seasonal suitability
        3. Complementary color suggestions
        4. Accessibility contrast notes
        """

        do {
            let response = try await session.respond(to: prompt)
            return response.content
        } catch {
            lastError = error.localizedDescription
            return "Failed to analyze color palette."
        }
    }

    func suggestFabric(for garmentType: String, season: String) async -> String {
        guard isAvailable, let session = session else {
            return "On-device AI is not available."
        }

        isProcessing = true
        lastError = nil
        defer { isProcessing = false }

        let prompt = """
        Recommend fabrics for a \(garmentType) for \(season) season.
        Consider:
        - Weight and drape
        - Breathability
        - Sustainability
        - Cost-effectiveness
        - Care requirements
        Provide 3-5 specific fabric recommendations with rationale.
        """

        do {
            let response = try await session.respond(to: prompt)
            return response.content
        } catch {
            lastError = error.localizedDescription
            return "Failed to suggest fabrics."
        }
    }

    private func buildPrompt(query: String, context: DesignContext) -> String {
        var prompt = "Design query: \(query)\n\nContext:\n"

        if let croquis = context.selectedCroquis {
            prompt += "- Croquis: \(croquis.name) (\(croquis.category.rawValue), \(croquis.gender.rawValue))\n"
        }

        if !context.selectedFabrics.isEmpty {
            prompt += "- Fabrics: \(context.selectedFabrics.map { $0.name }.joined(separator: ", "))\n"
        }

        prompt += "- Project: \(context.projectName)\n"
        prompt += "- Canvas layers: \(context.layerCount)\n"

        return prompt
    }
}

@available(iOS 18.0, macOS 15.0, *)
struct DesignContext {
    let projectName: String
    let selectedCroquis: Croquis?
    let selectedFabrics: [FabricSwatch]
    let layerCount: Int
}

@available(iOS 18.0, macOS 15.0, *)
extension OnDeviceAIService {
    static func isSupported() -> Bool {
        if #available(iOS 18.0, macOS 15.0, *) {
            return true
        }
        return false
    }
}
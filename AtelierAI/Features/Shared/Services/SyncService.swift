import Foundation
import SwiftUI
import Supabase

@MainActor
final class SyncService: ObservableObject {
    @Published var isSyncing = false
    @Published var lastSyncDate: Date?
    @Published var syncError: String?

    private let supabase: SupabaseClient
    private var authStateListener: AnyCancellable?

    init() {
        let supabaseURL = URL(string: "https://YOUR_PROJECT.supabase.co")!
        let supabaseKey = "YOUR_ANON_KEY"
        self.supabase = SupabaseClient(supabaseURL: supabaseURL, supabaseKey: supabaseKey)
    }

    func signIn(email: String, password: String) async throws {
        let session = try await supabase.auth.signIn(email: email, password: password)
        print("Signed in: \(session.user.id)")
    }

    func signUp(email: String, password: String) async throws {
        let session = try await supabase.auth.signUp(email: email, password: password)
        print("Signed up: \(session.user.id)")
    }

    func signOut() async throws {
        try await supabase.auth.signOut()
    }

    func syncProject(_ project: DesignProject) async throws {
        isSyncing = true
        syncError = nil

        do {
            try await upsertProject(project)

            for layer in project.layers {
                try await upsertLayer(layer, projectID: project.id)
            }

            lastSyncDate = Date()
        } catch {
            syncError = error.localizedDescription
            throw error
        }

        isSyncing = false
    }

    func fetchProjects() async throws -> [DesignProject] {
        let response: [ProjectDTO] = try await supabase
            .from("design_projects")
            .select()
            .order("updated_at", ascending: false)
            .execute()
            .value

        var projects: [DesignProject] = []

        for dto in response {
            let layers = try await fetchLayers(projectID: dto.id)
            var project = DesignProject(name: dto.name)
            project.id = dto.id
            project.description = dto.description ?? ""
            project.canvasWidth = dto.canvas_width
            project.canvasHeight = dto.canvas_height
            project.layers = layers
            project.createdAt = dto.created_at
            project.updatedAt = dto.updated_at
            projects.append(project)
        }

        return projects
    }

    func fetchProject(id: UUID) async throws -> DesignProject {
        let dto: ProjectDTO = try await supabase
            .from("design_projects")
            .select()
            .eq("id", value: id)
            .single()
            .execute()
            .value

        let layers = try await fetchLayers(projectID: dto.id)

        var project = DesignProject(name: dto.name)
        project.id = dto.id
        project.description = dto.description ?? ""
        project.canvasWidth = dto.canvas_width
        project.canvasHeight = dto.canvas_height
        project.layers = layers
        project.createdAt = dto.created_at
        project.updatedAt = dto.updated_at

        return project
    }

    func deleteProject(id: UUID) async throws {
        try await supabase
            .from("design_projects")
            .delete()
            .eq("id", value: id)
            .execute()
    }

    private func upsertProject(_ project: DesignProject) async throws {
        let dto = ProjectDTO(
            id: project.id,
            user_id: try currentUserID(),
            name: project.name,
            description: project.description,
            canvas_width: Int(project.canvasWidth),
            canvas_height: Int(project.canvasHeight),
            thumbnail_url: nil,
            created_at: project.createdAt,
            updated_at: project.updatedAt
        )

        try await supabase
            .from("design_projects")
            .upsert(dto)
            .execute()
    }

    private func upsertLayer(_ layer: CanvasLayer, projectID: UUID) async throws {
        let dto = LayerDTO(
            id: layer.id,
            project_id: projectID,
            name: layer.name,
            layer_order: 0,
            is_visible: layer.isVisible,
            opacity: layer.opacity,
            drawing_data: layer.drawingData,
            blend_mode: layer.blendMode.rawValue,
            created_at: Date(),
            updated_at: Date()
        )

        try await supabase
            .from("design_layers")
            .upsert(dto)
            .execute()
    }

    private func fetchLayers(projectID: UUID) async throws -> [CanvasLayer] {
        let dtos: [LayerDTO] = try await supabase
            .from("design_layers")
            .select()
            .eq("project_id", value: projectID)
            .order("layer_order", ascending: true)
            .execute()
            .value

        return dtos.map { dto in
            var layer = CanvasLayer(name: dto.name)
            layer.id = dto.id
            layer.isVisible = dto.is_visible
            layer.opacity = dto.opacity
            layer.drawingData = dto.drawing_data
            layer.blendMode = LayerBlendMode(rawValue: dto.blend_mode) ?? .normal
            return layer
        }
    }

    private func currentUserID() throws -> UUID {
        guard let user = supabase.auth.currentUser else {
            throw SyncError.notAuthenticated
        }
        return UUID(uuidString: user.id.uuidString) ?? UUID()
    }
}

struct ProjectDTO: Codable {
    let id: UUID
    let user_id: UUID
    let name: String
    let description: String?
    let canvas_width: Int
    let canvas_height: Int
    let thumbnail_url: String?
    let created_at: Date
    let updated_at: Date
}

struct LayerDTO: Codable {
    let id: UUID
    let project_id: UUID
    let name: String
    let layer_order: Int
    let is_visible: Bool
    let opacity: Double
    let drawing_data: Data
    let blend_mode: String
    let created_at: Date
    let updated_at: Date
}

enum SyncError: LocalizedError {
    case notAuthenticated
    case networkError
    case serverError(String)

    var errorDescription: String? {
        switch self {
        case .notAuthenticated: return "User not authenticated"
        case .networkError: return "Network error occurred"
        case .serverError(let msg): return "Server error: \(msg)"
        }
    }
}
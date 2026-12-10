import Foundation
import SwiftUI
import Combine
import PencilKit

@MainActor
final class AppEnvironment: ObservableObject {
    @Published var currentProject: DesignProject?
    @Published var recentProjects: [DesignProject] = []
    @Published var isSignedIn = false
    @Published var userCredits = 0

    let canvasStore = CanvasStore()
    let croquisLibrary = CroquisLibrary()
    let fabricLibrary = FabricLibrary()
    let aiService = AIService()
    let syncService = SyncService()

    init() {
        loadRecentProjects()
    }

    func createNewProject(name: String) -> DesignProject {
        let project = DesignProject(name: name)
        currentProject = project
        recentProjects.insert(project, at: 0)
        saveRecentProjects()
        return project
    }

    func openProject(_ project: DesignProject) {
        currentProject = project
        if !recentProjects.contains(where: { $0.id == project.id }) {
            recentProjects.insert(project, at: 0)
            saveRecentProjects()
        }
    }

    func saveCurrentProject() {
        guard let project = currentProject else { return }
        project.updatedAt = Date()
        canvasStore.generateThumbnail(from: PKCanvasView())
        saveRecentProjects()
    }

    private func loadRecentProjects() {
        if let data = UserDefaults.standard.data(forKey: "recentProjects"),
           let projects = try? JSONDecoder().decode([DesignProject].self, from: data) {
            recentProjects = projects
        }
    }

    private func saveRecentProjects() {
        if let data = try? JSONEncoder().encode(recentProjects) {
            UserDefaults.standard.set(data, forKey: "recentProjects")
        }
    }
}
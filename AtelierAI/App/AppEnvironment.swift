import Foundation
import SwiftUI
import Combine
import PencilKit
import SwiftData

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
    let localPersistence = LocalPersistence.shared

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
        do {
            try localPersistence.saveProject(project)
        } catch {
            print("Failed to save project: \(error)")
        }
        saveRecentProjects()
    }

    func loadAllProjects() -> [DesignProject] {
        do {
            return try localPersistence.loadAllProjects()
        } catch {
            print("Failed to load projects: \(error)")
            return []
        }
    }

    func deleteProject(_ project: DesignProject) {
        do {
            try localPersistence.deleteProject(id: project.id)
            recentProjects.removeAll { $0.id == project.id }
            if currentProject?.id == project.id {
                currentProject = recentProjects.first
            }
            saveRecentProjects()
        } catch {
            print("Failed to delete project: \(error)")
        }
    }

    private func loadRecentProjects() {
        if let data = UserDefaults.standard.data(forKey: "recentProjects"),
           let projects = try? JSONDecoder().decode([DesignProject].self, from: data) {
            recentProjects = projects
        } else {
            recentProjects = loadAllProjects()
        }
    }

    private func saveRecentProjects() {
        if let data = try? JSONEncoder().encode(recentProjects) {
            UserDefaults.standard.set(data, forKey: "recentProjects")
        }
    }
}
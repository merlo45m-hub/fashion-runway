import Foundation
import SwiftData
import Combine
import UIKit

@MainActor
final class WorkspaceManager: ObservableObject {
    static let shared = WorkspaceManager()

    @Published var currentWorkspace: TeamWorkspace?
    @Published var userWorkspaces: [TeamWorkspace] = []
    @Published var invitations: [WorkspaceInvitation] = []
    @Published var currentUserID: UUID = UUID()
    @Published var currentUserName: String = UIDevice.current.name
    @Published var currentUserEmail: String = ""

    private var modelContainer: ModelContainer?
    private var cancellables = Set<AnyCancellable>()

    private init() {}

    func configure(with container: ModelContainer) {
        self.modelContainer = container
        loadUserWorkspaces()
    }

    func createWorkspace(name: String, description: String = "") throws -> TeamWorkspace {
        guard let container = modelContainer else { throw WorkspaceError.notConfigured }
        let context = ModelContext(container)

        let workspace = TeamWorkspace(
            name: name,
            description: description,
            ownerID: currentUserID
        )

        let ownerMember = WorkspaceMember(
            userID: currentUserID,
            userName: currentUserName,
            userEmail: currentUserEmail,
            role: .owner
        )
        workspace.members.append(ownerMember)

        context.insert(workspace)
        try context.save()

        userWorkspaces.insert(workspace, at: 0)
        currentWorkspace = workspace

        return workspace
    }

    func joinWorkspace(inviteCode: String) throws -> TeamWorkspace {
        guard let container = modelContainer else { throw WorkspaceError.notConfigured }
        let context = ModelContext(container)

        let descriptor = FetchDescriptor<TeamWorkspace>(
            predicate: #Predicate { $0.inviteCode == inviteCode }
        )
        guard let workspace = try context.fetch(descriptor).first else {
            throw WorkspaceError.invalidInviteCode
        }

        if workspace.member(for: currentUserID) != nil {
            throw WorkspaceError.alreadyMember
        }

        let member = WorkspaceMember(
            userID: currentUserID,
            userName: currentUserName,
            userEmail: currentUserEmail,
            role: .viewer
        )
        workspace.members.append(member)
        workspace.updatedAt = Date()

        try context.save()
        loadUserWorkspaces()

        return workspace
    }

    func leaveWorkspace(_ workspace: TeamWorkspace) throws {
        guard let container = modelContainer else { throw WorkspaceError.notConfigured }
        let context = ModelContext(container)

        if workspace.ownerID == currentUserID {
            throw WorkspaceError.cannotLeaveAsOwner
        }

        if let member = workspace.member(for: currentUserID) {
            context.delete(member)
            workspace.updatedAt = Date()
            try context.save()
        }

        userWorkspaces.removeAll { $0.id == workspace.id }
        if currentWorkspace?.id == workspace.id {
            currentWorkspace = userWorkspaces.first
        }
    }

    func updateMemberRole(_ workspace: TeamWorkspace, memberID: UUID, newRole: WorkspaceRole) throws {
        guard let container = modelContainer else { throw WorkspaceError.notConfigured }
        let context = ModelContext(container)

        guard workspace.hasPermission(currentUserID, .canManageMembers) else {
            throw WorkspaceError.insufficientPermissions
        }

        if let member = workspace.members.first(where: { $0.id == memberID }) {
            if member.role == .owner && newRole != .owner {
                throw WorkspaceError.cannotDemoteOwner
            }
            member.role = newRole
            workspace.updatedAt = Date()
            try context.save()
        }
    }

    func removeMember(_ workspace: TeamWorkspace, memberID: UUID) throws {
        guard let container = modelContainer else { throw WorkspaceError.notConfigured }
        let context = ModelContext(container)

        guard workspace.hasPermission(currentUserID, .canManageMembers) else {
            throw WorkspaceError.insufficientPermissions
        }

        if let member = workspace.members.first(where: { $0.id == memberID }) {
            if member.role == .owner {
                throw WorkspaceError.cannotRemoveOwner
            }
            context.delete(member)
            workspace.updatedAt = Date()
            try context.save()
        }
    }

    func generateInviteCode(for workspace: TeamWorkspace, role: WorkspaceRole = .viewer) -> String {
        let code = String((0..<8).map { _ in "ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789".randomElement()! })
        workspace.inviteCode = code
        workspace.updatedAt = Date()

        if let container = modelContainer {
            let context = ModelContext(container)
            try? context.save()
        }

        return code
    }

    func addProjectToWorkspace(_ workspace: TeamWorkspace, project: DesignProject) throws {
        guard let container = modelContainer else { throw WorkspaceError.notConfigured }
        let context = ModelContext(container)

        guard workspace.hasPermission(currentUserID, .canManageProjects) else {
            throw WorkspaceError.insufficientPermissions
        }

        if !workspace.projects.contains(where: { $0.projectID == project.id }) {
            let workspaceProject = WorkspaceProject(
                projectID: project.id,
                projectName: project.name,
                addedBy: currentUserID
            )
            workspace.projects.append(workspaceProject)
            workspace.updatedAt = Date()
            try context.save()
        }
    }

    func removeProjectFromWorkspace(_ workspace: TeamWorkspace, projectID: UUID) throws {
        guard let container = modelContainer else { throw WorkspaceError.notConfigured }
        let context = ModelContext(container)

        guard workspace.hasPermission(currentUserID, .canManageProjects) else {
            throw WorkspaceError.insufficientPermissions
        }

        if let project = workspace.projects.first(where: { $0.projectID == projectID }) {
            context.delete(project)
            workspace.updatedAt = Date()
            try context.save()
        }
    }

    func createVersionSnapshot(for project: DesignProject, message: String, snapshotData: Data) throws -> VersionSnapshot {
        guard let workspace = currentWorkspace else { throw WorkspaceError.noActiveWorkspace }
        guard let container = modelContainer else { throw WorkspaceError.notConfigured }
        let context = ModelContext(container)

        guard workspace.hasPermission(currentUserID, .canEditProjects) else {
            throw WorkspaceError.insufficientPermissions
        }

        if let workspaceProject = workspace.projects.first(where: { $0.projectID == project.id }) {
            let version = workspaceProject.version + 1
            workspaceProject.version = version
            workspaceProject.lastSyncedAt = Date()

            let snapshot = VersionSnapshot(
                id: UUID(),
                projectID: project.id,
                workspaceID: workspace.id,
                version: version,
                authorID: currentUserID,
                authorName: currentUserName,
                message: message,
                timestamp: Date(),
                changesSummary: "v\(version): \(message)",
                snapshotData: snapshotData
            )

            workspace.updatedAt = Date()
            try context.save()

            return snapshot
        }

        throw WorkspaceError.projectNotInWorkspace
    }

    func getVersionHistory(for project: DesignProject) -> [VersionSnapshot] {
        // In a real implementation, this would fetch from persistent storage
        // For now, return empty array
        return []
    }

    private func loadUserWorkspaces() {
        guard let container = modelContainer else { return }
        let context = ModelContext(container)

        let descriptor = FetchDescriptor<TeamWorkspace>(
            predicate: #Predicate { workspace in
                workspace.members.contains { $0.userID == currentUserID && $0.isActive }
            },
            sortBy: [SortDescriptor(\.updatedAt, order: .reverse)]
        )

        do {
            userWorkspaces = try context.fetch(descriptor)
            if currentWorkspace == nil {
                currentWorkspace = userWorkspaces.first
            }
        } catch {
            print("Failed to load workspaces: \(error)")
        }
    }

    func acceptInvitation(_ invitation: WorkspaceInvitation) throws {
        guard let container = modelContainer else { throw WorkspaceError.notConfigured }
        let context = ModelContext(container)

        let descriptor = FetchDescriptor<TeamWorkspace>(
            predicate: #Predicate { $0.id == invitation.workspaceID }
        )
        guard let workspace = try context.fetch(descriptor).first else {
            throw WorkspaceError.workspaceNotFound
        }

        let member = WorkspaceMember(
            userID: currentUserID,
            userName: currentUserName,
            userEmail: currentUserEmail,
            role: invitation.role
        )
        workspace.members.append(member)
        workspace.updatedAt = Date()

        try context.save()
        loadUserWorkspaces()
    }
}

enum WorkspaceError: LocalizedError {
    case notConfigured
    case invalidInviteCode
    case alreadyMember
    case cannotLeaveAsOwner
    case insufficientPermissions
    case cannotDemoteOwner
    case cannotRemoveOwner
    case noActiveWorkspace
    case projectNotInWorkspace
    case workspaceNotFound

    var errorDescription: String? {
        switch self {
        case .notConfigured: return "Workspace manager not configured"
        case .invalidInviteCode: return "Invalid invite code"
        case .alreadyMember: return "Already a member of this workspace"
        case .cannotLeaveAsOwner: return "Owner cannot leave workspace. Transfer ownership first."
        case .insufficientPermissions: return "Insufficient permissions"
        case .cannotDemoteOwner: return "Cannot demote workspace owner"
        case .cannotRemoveOwner: return "Cannot remove workspace owner"
        case .noActiveWorkspace: return "No active workspace selected"
        case .projectNotInWorkspace: return "Project not in workspace"
        case .workspaceNotFound: return "Workspace not found"
        }
    }
}
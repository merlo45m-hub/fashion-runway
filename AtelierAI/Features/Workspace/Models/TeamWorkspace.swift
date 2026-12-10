import Foundation
import SwiftData
import SwiftUI

enum WorkspaceRole: String, Codable, CaseIterable, Comparable {
    case owner = "owner"
    case admin = "admin"
    case editor = "editor"
    case viewer = "viewer"

    var displayName: String {
        rawValue.capitalized
    }

    var permissions: WorkspacePermissions {
        switch self {
        case .owner:
            return WorkspacePermissions.all
        case .admin:
            return WorkspacePermissions(
                canManageMembers: true,
                canManageProjects: true,
                canEditProjects: true,
                canViewProjects: true,
                canManageSettings: true,
                canDeleteWorkspace: false,
                canTransferOwnership: false
            )
        case .editor:
            return WorkspacePermissions(
                canManageMembers: false,
                canManageProjects: true,
                canEditProjects: true,
                canViewProjects: true,
                canManageSettings: false,
                canDeleteWorkspace: false,
                canTransferOwnership: false
            )
        case .viewer:
            return WorkspacePermissions(
                canManageMembers: false,
                canManageProjects: false,
                canEditProjects: false,
                canViewProjects: true,
                canManageSettings: false,
                canDeleteWorkspace: false,
                canTransferOwnership: false
            )
        }
    }

    static func < (lhs: WorkspaceRole, rhs: WorkspaceRole) -> Bool {
        let order: [WorkspaceRole] = [.owner, .admin, .editor, .viewer]
        guard let lhsIndex = order.firstIndex(of: lhs),
              let rhsIndex = order.firstIndex(of: rhs) else { return false }
        return lhsIndex < rhsIndex
    }
}

struct WorkspacePermissions: OptionSet {
    let rawValue: Int

    static let canManageMembers = WorkspacePermissions(rawValue: 1 << 0)
    static let canManageProjects = WorkspacePermissions(rawValue: 1 << 1)
    static let canEditProjects = WorkspacePermissions(rawValue: 1 << 2)
    static let canViewProjects = WorkspacePermissions(rawValue: 1 << 3)
    static let canManageSettings = WorkspacePermissions(rawValue: 1 << 4)
    static let canDeleteWorkspace = WorkspacePermissions(rawValue: 1 << 5)
    static let canTransferOwnership = WorkspacePermissions(rawValue: 1 << 6)

    static let all: WorkspacePermissions = [.canManageMembers, .canManageProjects, .canEditProjects, .canViewProjects, .canManageSettings, .canDeleteWorkspace, .canTransferOwnership]
    static let none: WorkspacePermissions = []
}

@Model
final class TeamWorkspace {
    @Attribute(.unique) var id: UUID
    var name: String
    var workspaceDescription: String
    var ownerID: UUID
    var createdAt: Date
    var updatedAt: Date
    var thumbnailData: Data?
    var isPublic: Bool
    var inviteCode: String?

    @Relationship(deleteRule: .cascade, inverse: \WorkspaceMember.workspace)
    var members: [WorkspaceMember] = []

    @Relationship(deleteRule: .cascade, inverse: \WorkspaceProject.workspace)
    var projects: [WorkspaceProject] = []

    init(
        id: UUID = UUID(),
        name: String,
        description: String = "",
        ownerID: UUID,
        createdAt: Date = Date(),
        updatedAt: Date = Date(),
        thumbnailData: Data? = nil,
        isPublic: Bool = false,
        inviteCode: String? = nil
    ) {
        self.id = id
        self.name = name
        self.workspaceDescription = description
        self.ownerID = ownerID
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.thumbnailData = thumbnailData
        self.isPublic = isPublic
        self.inviteCode = inviteCode
    }

    func member(for userID: UUID) -> WorkspaceMember? {
        members.first { $0.userID == userID }
    }

    func role(for userID: UUID) -> WorkspaceRole? {
        member(for: userID)?.role
    }

    func hasPermission(_ userID: UUID, _ permission: WorkspacePermissions) -> Bool {
        role(for: userID)?.permissions.contains(permission) ?? false
    }
}

@Model
final class WorkspaceMember {
    @Attribute(.unique) var id: UUID
    var userID: UUID
    var userName: String
    var userEmail: String
    var roleRaw: String
    var joinedAt: Date
    var invitedBy: UUID?
    var isActive: Bool

    var workspace: TeamWorkspace?

    init(
        id: UUID = UUID(),
        userID: UUID,
        userName: String,
        userEmail: String,
        role: WorkspaceRole,
        joinedAt: Date = Date(),
        invitedBy: UUID? = nil,
        isActive: Bool = true
    ) {
        self.id = id
        self.userID = userID
        self.userName = userName
        self.userEmail = userEmail
        self.roleRaw = role.rawValue
        self.joinedAt = joinedAt
        self.invitedBy = invitedBy
        self.isActive = isActive
    }

    var role: WorkspaceRole {
        get { WorkspaceRole(rawValue: roleRaw) ?? .viewer }
        set { roleRaw = newValue.rawValue }
    }
}

@Model
final class WorkspaceProject {
    @Attribute(.unique) var id: UUID
    var projectID: UUID
    var projectName: String
    var addedAt: Date
    var addedBy: UUID
    var lastSyncedAt: Date?
    var version: Int

    var workspace: TeamWorkspace?

    init(
        id: UUID = UUID(),
        projectID: UUID,
        projectName: String,
        addedAt: Date = Date(),
        addedBy: UUID,
        lastSyncedAt: Date? = nil,
        version: Int = 1
    ) {
        self.id = id
        self.projectID = projectID
        self.projectName = projectName
        self.addedAt = addedAt
        self.addedBy = addedBy
        self.lastSyncedAt = lastSyncedAt
        self.version = version
    }
}

struct WorkspaceInvitation: Codable, Identifiable {
    let id: UUID
    let workspaceID: UUID
    let workspaceName: String
    let invitedBy: UUID
    let invitedByName: String
    let role: WorkspaceRole
    let inviteCode: String
    let expiresAt: Date
    var status: InvitationStatus

    enum InvitationStatus: String, Codable {
        case pending = "pending"
        case accepted = "accepted"
        case declined = "declined"
        case expired = "expired"
    }
}

struct VersionSnapshot: Codable, Identifiable {
    let id: UUID
    let projectID: UUID
    let workspaceID: UUID
    let version: Int
    let authorID: UUID
    let authorName: String
    let message: String
    let timestamp: Date
    let changesSummary: String
    let snapshotData: Data
}
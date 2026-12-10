import SwiftUI

struct WorkspaceView: View {
    @EnvironmentObject var environment: AppEnvironment
    @StateObject private var workspaceManager = WorkspaceManager.shared
    @State private var showingCreateWorkspace = false
    @State private var showingJoinWorkspace = false
    @State private var showingWorkspaceDetail: TeamWorkspace?
    @State private var newWorkspaceName = ""
    @State private var newWorkspaceDescription = ""
    @State private var joinInviteCode = ""

    var body: some View {
        NavigationStack {
            List {
                if workspaceManager.userWorkspaces.isEmpty {
                    ContentUnavailableView(
                        "No Workspaces",
                        systemImage: "person.3.sequence",
                        description: Text("Create or join a workspace to collaborate with your team")
                    )
                } else {
                    ForEach(workspaceManager.userWorkspaces) { workspace in
                        WorkspaceRow(workspace: workspace, isCurrent: workspace.id == workspaceManager.currentWorkspace?.id)
                            .contentShape(Rectangle())
                            .onTapGesture {
                                showingWorkspaceDetail = workspace
                            }
                            .swipeActions(edge: .trailing) {
                                if workspace.role(for: workspaceManager.currentUserID) == .owner {
                                    Button("Delete", role: .destructive) {
                                        deleteWorkspace(workspace)
                                    }
                                }
                            }
                    }
                }
            }
            .navigationTitle("Workspaces")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Menu {
                        Button("Create Workspace") { showingCreateWorkspace = true }
                        Button("Join Workspace") { showingJoinWorkspace = true }
                    } label: {
                        Label("Add", systemImage: "plus")
                    }
                }
            }
            .sheet(isPresented: $showingCreateWorkspace) {
                CreateWorkspaceSheet(
                    name: $newWorkspaceName,
                    description: $newWorkspaceDescription,
                    onCreate: { name, desc in
                        try? workspaceManager.createWorkspace(name: name, description: desc)
                        newWorkspaceName = ""
                        newWorkspaceDescription = ""
                    }
                )
            }
            .sheet(isPresented: $showingJoinWorkspace) {
                JoinWorkspaceSheet(
                    inviteCode: $joinInviteCode,
                    onJoin: { code in
                        try? workspaceManager.joinWorkspace(inviteCode: code)
                        joinInviteCode = ""
                    }
                )
            }
            .sheet(item: $showingWorkspaceDetail) { workspace in
                WorkspaceDetailView(workspace: workspace)
            }
            .onAppear {
                workspaceManager.configure(with: environment.localPersistence.container)
            }
        }
    }

    private func deleteWorkspace(_ workspace: TeamWorkspace) {
        guard let container = workspaceManager.modelContainer else { return }
        let context = ModelContext(container)
        context.delete(workspace)
        try? context.save()
        workspaceManager.loadUserWorkspaces()
    }
}

struct WorkspaceRow: View {
    let workspace: TeamWorkspace
    let isCurrent: Bool
    @StateObject private var workspaceManager = WorkspaceManager.shared

    var body: some View {
        HStack {
            if let thumbnailData = workspace.thumbnailData,
               let uiImage = UIImage(data: thumbnailData) {
                Image(uiImage: uiImage)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .frame(width: 50, height: 50)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
            } else {
                RoundedRectangle(cornerRadius: 8)
                    .fill(Color.accentColor.opacity(0.2))
                    .frame(width: 50, height: 50)
                    .overlay {
                        Image(systemName: "person.3.sequence.fill")
                            .font(.title2)
                            .foregroundStyle(Color.accentColor)
                    }
            }

            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(workspace.name)
                        .font(.headline)
                    if isCurrent {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundStyle(.green)
                            .font(.caption)
                    }
                    Spacer()
                    RoleBadge(role: workspace.role(for: workspaceManager.currentUserID) ?? .viewer)
                }

                Text(workspace.workspaceDescription.isEmpty ? "No description" : workspace.workspaceDescription)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)

                HStack {
                    Label("\(workspace.members.filter { $0.isActive }.count) members", systemImage: "person.fill")
                    Spacer()
                    Label("\(workspace.projects.count) projects", systemImage: "folder.fill")
                }
                .font(.caption2)
                .foregroundStyle(.tertiary)
            }
        }
        .padding(.vertical, 4)
    }
}

struct RoleBadge: View {
    let role: WorkspaceRole

    var body: some View {
        Text(role.displayName)
            .font(.caption2)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(roleColor.opacity(0.2))
            .foregroundStyle(roleColor)
            .clipShape(Capsule())
    }

    var roleColor: Color {
        switch role {
        case .owner: return .purple
        case .admin: return .orange
        case .editor: return .blue
        case .viewer: return .gray
        }
    }
}

struct CreateWorkspaceSheet: View {
    @Binding var name: String
    @Binding var description: String
    let onCreate: (String, String) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section("Workspace Details") {
                    TextField("Workspace Name", text: $name)
                    TextField("Description (optional)", text: $description, axis: .vertical)
                        .lineLimit(3...6)
                }

                Section {
                    Text("You will be the owner of this workspace and can invite team members.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Create Workspace")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Create") {
                        onCreate(name, description)
                        dismiss()
                    }
                    .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
        .presentationDetents([.medium])
    }
}

struct JoinWorkspaceSheet: View {
    @Binding var inviteCode: String
    let onJoin: (String) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section("Invite Code") {
                    TextField("Enter 8-character code", text: $inviteCode)
                        .textInputAutocapitalization(.characters)
                        .autocorrectionDisabled()
                }

                Section {
                    Text("Ask a workspace member for an invite code to join their team.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Join Workspace")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Join") {
                        onJoin(inviteCode.trimmingCharacters(in: .whitespaces).uppercased())
                        dismiss()
                    }
                    .disabled(inviteCode.trimmingCharacters(in: .whitespaces).count != 8)
                }
            }
        }
        .presentationDetents([.medium])
    }
}

struct WorkspaceDetailView: View {
    let workspace: TeamWorkspace
    @EnvironmentObject var environment: AppEnvironment
    @StateObject private var workspaceManager = WorkspaceManager.shared
    @Environment(\.dismiss) private var dismiss
    @State private var showingInviteCode = false
    @State private var showingAddProject = false
    @State private var showingMemberDetail: WorkspaceMember?

    var currentUserRole: WorkspaceRole {
        workspace.role(for: workspaceManager.currentUserID) ?? .viewer
    }

    var canManage: Bool {
        currentUserRole.permissions.contains(.canManageMembers)
    }

    var body: some View {
        NavigationStack {
            List {
                Section("Workspace Info") {
                    HStack {
                        if let thumbnailData = workspace.thumbnailData,
                           let uiImage = UIImage(data: thumbnailData) {
                            Image(uiImage: uiImage)
                                .resizable()
                                .aspectRatio(contentMode: .fill)
                                .frame(width: 60, height: 60)
                                .clipShape(RoundedRectangle(cornerRadius: 10))
                        } else {
                            RoundedRectangle(cornerRadius: 10)
                                .fill(Color.accentColor.opacity(0.2))
                                .frame(width: 60, height: 60)
                                .overlay {
                                    Image(systemName: "person.3.sequence.fill")
                                        .font(.title)
                                        .foregroundStyle(Color.accentColor)
                                }
                        }

                        VStack(alignment: .leading, spacing: 4) {
                            Text(workspace.name)
                                .font(.title2.bold())
                            Text(workspace.workspaceDescription.isEmpty ? "No description" : workspace.workspaceDescription)
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                            RoleBadge(role: currentUserRole)
                        }
                    }
                    .padding(.vertical, 4)
                }

                Section("Members") {
                    ForEach(workspace.members.filter { $0.isActive }) { member in
                        MemberRow(
                            member: member,
                            isCurrentUser: member.userID == workspaceManager.currentUserID,
                            canManage: canManage,
                            onTap: { showingMemberDetail = member },
                            onRoleChange: { newRole in
                                try? workspaceManager.updateMemberRole(workspace, memberID: member.id, newRole: newRole)
                            }
                        )
                    }
                }

                Section {
                    if canManage {
                        Button("Generate Invite Code") {
                            let code = workspaceManager.generateInviteCode(for: workspace)
                            showingInviteCode = true
                        }
                    }
                }

                Section("Projects") {
                    if workspace.projects.isEmpty {
                        Text("No projects in this workspace")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(workspace.projects) { project in
                            ProjectRow(project: project)
                        }
                    }

                    if canManage {
                        Button("Add Project") {
                            showingAddProject = true
                        }
                    }
                }
            }
            .navigationTitle("Workspace")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .sheet(isPresented: $showingInviteCode) {
                InviteCodeSheet(code: workspace.inviteCode ?? "")
            }
            .sheet(isPresented: $showingAddProject) {
                AddProjectToWorkspaceSheet(workspace: workspace)
            }
            .sheet(item: $showingMemberDetail) { member in
                MemberDetailSheet(member: member, workspace: workspace, canManage: canManage)
            }
        }
    }
}

struct MemberRow: View {
    let member: WorkspaceMember
    let isCurrentUser: Bool
    let canManage: Bool
    let onTap: () -> Void
    let onRoleChange: (WorkspaceRole) -> Void

    var body: some View {
        Button(action: onTap) {
            HStack {
                Circle()
                    .fill(Color.accentColor.opacity(0.3))
                    .frame(width: 36, height: 36)
                    .overlay {
                        Text(String(member.userName.prefix(1)).uppercased())
                            .font(.headline)
                            .foregroundStyle(Color.accentColor)
                    }

                VStack(alignment: .leading, spacing: 2) {
                    HStack {
                        Text(member.userName)
                            .font(.subheadline)
                        if isCurrentUser {
                            Text("(You)")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    Text(member.userEmail)
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                }

                Spacer()

                RoleBadge(role: member.role)

                if canManage && !isCurrentUser {
                    Menu {
                        ForEach(WorkspaceRole.allCases.filter { $0 != .owner }) { role in
                            Button(role.displayName) {
                                onRoleChange(role)
                            }
                        }
                    } label: {
                        Image(systemName: "chevron.down")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
        .buttonStyle(.plain)
    }
}

struct ProjectRow: View {
    let project: WorkspaceProject

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(project.projectName)
                    .font(.subheadline)
                Text("v\(project.version) • Added \(project.addedAt.formatted(.relative(presentation: .named)))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            if let lastSynced = project.lastSyncedAt {
                Text("Synced \(lastSynced.formatted(.relative(presentation: .named)))")
                    .font(.caption)
                    .foregroundStyle(.green)
            }
        }
    }
}

struct InviteCodeSheet: View {
    let code: String
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            VStack(spacing: 24) {
                Image(systemName: "qrcode")
                    .font(.system(size: 80))
                    .foregroundStyle(Color.accentColor)

                Text("Invite Code")
                    .font(.title.bold())

                Text(code)
                    .font(.system(size: 48, weight: .bold, design: .monospaced))
                    .padding()
                    .background(Color(.systemGray6))
                    .clipShape(RoundedRectangle(cornerRadius: 12))

                Text("Share this code with team members to invite them to the workspace")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal)

                Button("Copy Code") {
                    UIPasteboard.general.string = code
                }
                .buttonStyle(.borderedProminent)

                Spacer()
            }
            .padding()
            .navigationTitle("Invite Code")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium])
    }
}

struct AddProjectToWorkspaceSheet: View {
    let workspace: TeamWorkspace
    @EnvironmentObject var environment: AppEnvironment
    @StateObject private var workspaceManager = WorkspaceManager.shared
    @Environment(\.dismiss) private var dismiss
    @State private var selectedProject: DesignProject?

    var availableProjects: [DesignProject] {
        environment.localPersistence.loadAllProjects()
            .filter { project in
                !workspace.projects.contains { $0.projectID == project.id }
            }
    }

    var body: some View {
        NavigationStack {
            List {
                if availableProjects.isEmpty {
                    ContentUnavailableView(
                        "No Projects Available",
                        systemImage: "folder.badge.plus",
                        description: Text("All your projects are already in this workspace")
                    )
                } else {
                    ForEach(availableProjects) { project in
                        Button {
                            selectedProject = project
                        } label: {
                            HStack {
                                if let thumbnail = project.thumbnailData,
                                   let uiImage = UIImage(data: thumbnail) {
                                    Image(uiImage: uiImage)
                                        .resizable()
                                        .aspectRatio(contentMode: .fill)
                                        .frame(width: 50, height: 50)
                                        .clipShape(RoundedRectangle(cornerRadius: 8))
                                } else {
                                    RoundedRectangle(cornerRadius: 8)
                                        .fill(Color.accentColor.opacity(0.2))
                                        .frame(width: 50, height: 50)
                                }
                                Text(project.name)
                                Spacer()
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .navigationTitle("Add Project")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
            .onChange(of: selectedProject) { _, project in
                if let project = project {
                    try? workspaceManager.addProjectToWorkspace(workspace, project: project)
                    selectedProject = nil
                    dismiss()
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}

struct MemberDetailSheet: View {
    let member: WorkspaceMember
    let workspace: TeamWorkspace
    let canManage: Bool
    @EnvironmentObject var environment: AppEnvironment
    @StateObject private var workspaceManager = WorkspaceManager.shared
    @Environment(\.dismiss) private var dismiss
    @State private var showingRemoveConfirmation = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    HStack {
                        Circle()
                            .fill(Color.accentColor.opacity(0.3))
                            .frame(width: 60, height: 60)
                            .overlay {
                                Text(String(member.userName.prefix(1)).uppercased())
                                    .font(.title)
                                    .foregroundStyle(Color.accentColor)
                            }
                        VStack(alignment: .leading) {
                            Text(member.userName)
                                .font(.title2.bold())
                            Text(member.userEmail)
                                .foregroundStyle(.secondary)
                        }
                    }
                }

                Section("Role") {
                    RoleBadge(role: member.role)
                }

                Section("Activity") {
                    Label("Joined \(member.joinedAt.formatted(.dateTime.month().day().year()))", systemImage: "calendar")
                    if let invitedBy = member.invitedBy {
                        Label("Invited by \(invitedBy.uuidString.prefix(8))", systemImage: "person.badge.plus")
                    }
                }

                if canManage && member.userID != workspaceManager.currentUserID {
                    Section {
                        Button("Remove from Workspace", role: .destructive) {
                            showingRemoveConfirmation = true
                        }
                    }
                }
            }
            .navigationTitle("Member")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .alert("Remove Member", isPresented: $showingRemoveConfirmation) {
                Button("Remove", role: .destructive) {
                    try? workspaceManager.removeMember(workspace, memberID: member.id)
                    dismiss()
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("Are you sure you want to remove \(member.userName) from this workspace?")
            }
        }
        .presentationDetents([.medium])
    }
}
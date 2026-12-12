import SwiftUI

struct WorkspaceView: View {
    @EnvironmentObject var environment: AppEnvironment
    @State private var showingNewProject = false
    @State private var newProjectName = ""

    var body: some View {
        NavigationSplitView {
            SidebarView(
                recentProjects: environment.recentProjects,
                onNewProject: { showingNewProject = true },
                onOpenProject: { project in environment.openProject(project) }
            )
            .navigationSplitViewColumnWidth(min: 280, ideal: 320, max: 400)
        } detail: {
            if let project = environment.currentProject {
                DetailView(project: project)
                    .environmentObject(environment)
            } else {
                WelcomeView(onNewProject: { showingNewProject = true })
            }
        }
        .sheet(isPresented: $showingNewProject) {
            NewProjectView(
                name: $newProjectName,
                onCreate: { name in
                    environment.createNewProject(name: name)
                    newProjectName = ""
                    showingNewProject = false
                },
                onCancel: { showingNewProject = false }
            )
        }
    }
}

struct SidebarView: View {
    let recentProjects: [DesignProject]
    let onNewProject: () -> Void
    let onOpenProject: (DesignProject) -> Void

    var body: some View {
        List {
            Section {
                Button(action: onNewProject) {
                    Label("New Design", systemImage: "plus.circle.fill")
                        .font(.headline)
                        .foregroundStyle(Color.accentColor)
                }
                .accessibilityLabel("Create new design project")
                .accessibilityHint("Opens a dialog to name and create a new fashion design project")
                .accessibilityAddTraits(.isButton)
            }

            if !recentProjects.isEmpty {
                Section("Recent Projects") {
                    ForEach(recentProjects) { project in
                        ProjectRowView(project: project)
                            .contentShape(Rectangle())
                            .onTapGesture { onOpenProject(project) }
                            .contextMenu {
                                Button("Duplicate") { /* TODO */ }
                                Button("Delete", role: .destructive) { /* TODO */ }
                            }
                    }
                }
            }
        }
        .listStyle(.sidebar)
        .navigationTitle("AtelierAI")
    }
}

struct ProjectRowView: View {
    let project: DesignProject

    var body: some View {
        HStack(spacing: 12) {
            if let thumbnailData = project.thumbnailData,
               let uiImage = UIImage(data: thumbnailData) {
                Image(uiImage: uiImage)
                    .resizable()
                    .aspectRatio(1, contentMode: .fill)
                    .frame(width: 50, height: 50)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
            } else {
                RoundedRectangle(cornerRadius: 8)
                    .fill(Color.gray.opacity(0.2))
                    .frame(width: 50, height: 50)
                    .overlay {
                        Image(systemName: "pencil.tip.crop.circle")
                            .foregroundStyle(.secondary)
                    }
            }

            VStack(alignment: .leading, spacing: 4) {
                Text(project.name)
                    .font(.headline)
                    .lineLimit(1)
                Text(project.updatedAt, style: .relative)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 4)
    }
}

struct WelcomeView: View {
    let onNewProject: () -> Void

    var body: some View {
        VStack(spacing: 24) {
            Image(systemName: "pencil.tip.crop.circle.badge.plus")
                .font(.system(size: 80))
                .foregroundStyle(Color.accentColor)
                .accessibilityHidden(true)

            VStack(spacing: 8) {
                Text("Welcome to AtelierAI")
                    .font(.largeTitle.bold())
                    .accessibilityAddTraits(.isHeader)
                Text("Your professional fashion design studio")
                    .font(.title3)
                    .foregroundStyle(.secondary)
            }

            Button(action: onNewProject) {
                Label("Create New Design", systemImage: "plus")
                    .font(.headline)
                    .frame(maxWidth: 280)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .accessibilityLabel("Create new design project")
            .accessibilityHint("Opens a dialog to name and create a new fashion design project")

            VStack(spacing: 16) {
                FeatureRow(icon: "pencil.tip", title: "Sketch", description: "Natural drawing with Apple Pencil")
                FeatureRow(icon: "figure.stand", title: "Croquis", description: "Professional fashion templates")
                FeatureRow(icon: "square.grid.2x2", title: "Fabrics", description: "Realistic fabric simulation")
                FeatureRow(icon: "sparkles", title: "AI Assistant", description: "Sketch-to-render & more")
            }
            .padding(.top, 16)
        }
        .padding(40)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(UIColor.systemBackground))
    }
}

struct FeatureRow: View {
    let icon: String
    let title: String
    let description: String

    var body: some View {
        HStack(spacing: 16) {
            Image(systemName: icon)
                .font(.title2)
                .foregroundStyle(Color.accentColor)
                .frame(width: 32)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline)
                Text(description).font(.subheadline).foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(title). \(description)")
    }
}

struct NewProjectView: View {
    @Binding var name: String
    let onCreate: (String) -> Void
    let onCancel: () -> Void

    var body: some View {
        NavigationStack {
            Form {
                Section("Project Details") {
                    TextField("Design Name", text: $name)
                        .accessibilityLabel("Design project name")
                        .accessibilityHint("Enter a name for your new fashion design project")
                }

                Section {
                    Text("A new design project with a blank canvas, default croquis, and fabric library.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .accessibilityLabel("Creates a project with blank canvas, default croquis templates, and fabric library")
                }
            }
            .navigationTitle("New Design")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", action: onCancel)
                        .accessibilityLabel("Cancel creating new project")
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Create", action: { onCreate(name) })
                        .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                        .accessibilityLabel("Create project")
                        .accessibilityHint("Creates the new design project with the entered name")
                }
            }
        }
        .presentationDetents([.medium])
    }
}
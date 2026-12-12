import SwiftUI

struct DetailView: View {
    @EnvironmentObject var environment: AppEnvironment
    let project: DesignProject
    @State private var selectedTab: Tab = .studio

    enum Tab: String, CaseIterable, Identifiable {
        case studio = "Studio"
        case models = "Models"
        case fabrics = "Fabrics"
        case mannequins = "3D Mannequin"
        case store = "Store"
        case workspace = "Workspace"
        case sync = "Sync"
        case settings = "Settings"
        case ai = "AI Assistant"

        var id: String { rawValue }

        var icon: String {
            switch self {
            case .studio: return "pencil.tip.crop.circle"
            case .models: return "figure.stand"
            case .fabrics: return "square.grid.2x2"
            case .mannequins: return "cube.fill"
            case .store: return "bag.fill"
            case .workspace: return "person.3.sequence"
            case .sync: return "arrow.triangle.2.circlepath"
            case .settings: return "gearshape.fill"
            case .ai: return "sparkles"
            }
        }
    }

    var body: some View {
        TabView(selection: $selectedTab) {
            MetalCanvasView(project: project)
                .tabItem { Label(Tab.studio.rawValue, systemImage: Tab.studio.icon) }
                .tag(Tab.studio)

            CroquisLibraryView(project: project)
                .tabItem { Label(Tab.models.rawValue, systemImage: Tab.models.icon) }
                .tag(Tab.models)

            FabricLibraryView(project: project)
                .tabItem { Label(Tab.fabrics.rawValue, systemImage: Tab.fabrics.icon) }
                .tag(Tab.fabrics)

            MannequinView()
                .tabItem { Label(Tab.mannequins.rawValue, systemImage: Tab.mannequins.icon) }
                .tag(Tab.mannequins)

            StoreView()
                .tabItem { Label(Tab.store.rawValue, systemImage: Tab.store.icon) }
                .tag(Tab.store)

            WorkspaceView()
                .tabItem { Label(Tab.workspace.rawValue, systemImage: Tab.workspace.icon) }
                .tag(Tab.workspace)

            SyncConflictView()
                .tabItem { Label(Tab.sync.rawValue, systemImage: Tab.sync.icon) }
                .tag(Tab.sync)
                .badge(environment.syncEngine.hasConflicts ? environment.syncEngine.conflictCount : 0)

            TelemetrySettingsView()
                .tabItem { Label(Tab.settings.rawValue, systemImage: Tab.settings.icon) }
                .tag(Tab.settings)

            DesignAssistantView(project: project)
                .tabItem { Label(Tab.ai.rawValue, systemImage: Tab.ai.icon) }
                .tag(Tab.ai)
        }
        .navigationTitle(project.name)
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                Button(action: { /* Save */ }) {
                    Label("Save", systemImage: "square.and.arrow.down")
                }
                .keyboardShortcut("s", modifiers: .command)

                Button(action: { /* Export */ }) {
                    Label("Export", systemImage: "square.and.arrow.up")
                }

                Button(action: { /* AI Generate */ }) {
                    Label("Generate", systemImage: "sparkles")
                }
            }
        }
    }
}
import SwiftUI

@main
struct AtelierAIApp: App {
    @StateObject private var environment = AppEnvironment()

    var body: some Scene {
        WindowGroup {
            WorkspaceView()
                .environmentObject(environment)
                .preferredColorScheme(.dark)
        }
    }
}
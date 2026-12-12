import SwiftUI
import AtelierAIUI

struct SyncConflictView: View {
    @EnvironmentObject var environment: AppEnvironment
    @State private var viewModel = ConflictResolutionViewModel()
    @State private var showSettings = false

    var body: some View {
        NavigationStack {
            Group {
                if environment.syncEngine.syncState == .disconnected {
                    disconnectedView
                } else if environment.syncEngine.syncState == .connecting {
                    ProgressView("Connecting...")
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    conflictContent
                }
            }
            .navigationTitle("Sync")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    syncStatusIndicator
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Menu {
                        Button("Check for Conflicts") {
                            Task { await viewModel.loadConflicts(for: getDocument()) }
                        }
                        Button("Auto-Resolve All") {
                            Task { await autoResolveAll() }
                        }
                        Divider()
                        Button("Sync Settings") {
                            showSettings = true
                        }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                    }
                }
            }
            .sheet(isPresented: $showSettings) {
                SyncSettingsView()
            }
            .task {
                if environment.syncEngine.hasConflicts {
                    await viewModel.loadConflicts(for: getDocument())
                }
            }
        }
    }

    private var disconnectedView: some View {
        VStack(spacing: DesignTokens.Spacing.lg) {
            Image(systemName: "wifi.slash")
                .font(.system(size: 64))
                .foregroundStyle(AtelierColors.textTertiary)

            VStack(spacing: DesignTokens.Spacing.sm) {
                Text("Sync Disconnected")
                    .font(DesignTokens.Typography.headlineMedium)
                Text("Enable sync in Settings to collaborate with team members and resolve conflicts across devices.")
                    .font(DesignTokens.Typography.bodyMedium)
                    .foregroundStyle(AtelierColors.textSecondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, DesignTokens.Spacing.xl)
            }

            AtelierButton("Open Sync Settings", systemImage: "gearshape", style: .primary, size: .large) {
                showSettings = true
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding()
    }

    private var conflictContent: some View {
        VStack(spacing: 0) {
            // Sync Status Bar
            SyncStatusBar()

            // Conflict List
            if viewModel.isLoading {
                ProgressView("Loading conflicts...")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if viewModel.conflicts.isEmpty && viewModel.resolutions.isEmpty {
                EmptyConflictsView(onRefresh: {
                    Task { await viewModel.loadConflicts(for: getDocument()) }
                })
            } else {
                List {
                    if !viewModel.conflicts.isEmpty {
                        Section {
                            ForEach(viewModel.conflicts) { conflict in
                                ConflictRowView(
                                    conflict: conflict,
                                    onResolve: { strategy, customValue in
                                        viewModel.resolveConflict(conflict, strategy: strategy, customValue: customValue)
                                    }
                                )
                            }
                        } header: {
                            HStack {
                                Text("Unresolved Conflicts (\(viewModel.conflicts.count))")
                                Spacer()
                                if viewModel.conflicts.count > 1 {
                                    AtelierButton("Auto-Resolve All", systemImage: "wand.and.stars", style: .ghost, size: .small) {
                                        Task { await autoResolveAll() }
                                    }
                                }
                            }
                        }
                    }

                    if !viewModel.resolutions.isEmpty {
                        Section {
                            ForEach(viewModel.resolutions) { resolution in
                                ResolutionRowView(resolution: resolution)
                            }
                        } header: {
                            HStack {
                                Text("Resolved (\(viewModel.resolutions.count))")
                                Spacer()
                                AtelierButton("Apply All", style: .primary, size: .small) {
                                    Task { await applyResolutions() }
                                }
                            }
                        }
                    }
                }
                .listStyle(.insetGrouped)
            }
        }
    }

    private var syncStatusIndicator: some View {
        HStack(spacing: DesignTokens.Spacing.xs) {
            Circle()
                .fill(statusColor)
                .frame(width: 8, height: 8)
            Text(statusText)
                .font(DesignTokens.Typography.labelSmall)
                .foregroundStyle(AtelierColors.textSecondary)
        }
    }

    private var statusColor: Color {
        switch environment.syncEngine.syncState {
        case .connected: return AtelierColors.success
        case .connecting: return AtelierColors.warning
        case .syncing: return AtelierColors.brandPrimary
        case .disconnected: return AtelierColors.textTertiary
        case .error: return AtelierColors.error
        }
    }

    private var statusText: String {
        switch environment.syncEngine.syncState {
        case .connected: return "Connected"
        case .connecting: return "Connecting..."
        case .syncing: return "Syncing..."
        case .disconnected: return "Disconnected"
        case .error(let msg): return "Error: \(msg)"
        }
    }

    private func getDocument() -> Document {
        // In a real app, this would access the document from SyncEngine
        // For now, return a placeholder
        return try! Document()
    }

    private func autoResolveAll() async {
        do {
            let resolutions = try await ConflictResolutionServiceImpl.shared.autoResolve(conflicts: viewModel.conflicts)
            for resolution in resolutions {
                viewModel.resolutions.append(resolution)
            }
            viewModel.conflicts.removeAll()
        } catch {
            viewModel.error = error.localizedDescription
        }
    }

    private func applyResolutions() async {
        do {
            try await viewModel.applyAllResolutions()
            viewModel.resolutions.removeAll()
            await environment.syncEngine.checkForConflicts()
        } catch {
            viewModel.error = error.localizedDescription
        }
    }
}

// MARK: - Sync Status Bar

struct SyncStatusBar: View {
    @EnvironmentObject var environment: AppEnvironment

    var body: some View {
        HStack(spacing: DesignTokens.Spacing.md) {
            // Peer count
            VStack(alignment: .leading, spacing: 2) {
                Text("\(environment.syncEngine.peers.count)")
                    .font(DesignTokens.Typography.titleMedium.monospacedDigit())
                    .foregroundStyle(AtelierColors.textPrimary)
                Text("Peers")
                    .font(DesignTokens.Typography.labelSmall)
                    .foregroundStyle(AtelierColors.textTertiary)
            }
            .frame(maxWidth: .infinity)

            Divider().frame(height: 40)

            // Last synced
            VStack(alignment: .leading, spacing: 2) {
                Text(environment.syncEngine.lastSyncedAt?.formatted(.relative(presentation: .named)) ?? "Never")
                    .font(DesignTokens.Typography.bodyMedium.monospacedDigit())
                    .foregroundStyle(AtelierColors.textPrimary)
                Text("Last Sync")
                    .font(DesignTokens.Typography.labelSmall)
                    .foregroundStyle(AtelierColors.textTertiary)
            }
            .frame(maxWidth: .infinity)

            Divider().frame(height: 40)

            // Conflicts
            VStack(alignment: .trailing, spacing: 2) {
                Text("\(environment.syncEngine.conflictCount)")
                    .font(DesignTokens.Typography.titleMedium.monospacedDigit())
                    .foregroundStyle(environment.syncEngine.hasConflicts ? AtelierColors.error : AtelierColors.success)
                Text("Conflicts")
                    .font(DesignTokens.Typography.labelSmall)
                    .foregroundStyle(AtelierColors.textTertiary)
            }
            .frame(maxWidth: .infinity)
        }
        .padding(.horizontal, DesignTokens.Spacing.md)
        .padding(.vertical, DesignTokens.Spacing.sm)
        .background(AtelierColors.panelBackground)
        .overlay(
            Rectangle()
                .fill(AtelierColors.interactiveNormal.opacity(0.2))
                .frame(height: 0.5),
            alignment: .bottom
        )
    }
}

// MARK: - Empty Conflicts View

struct EmptyConflictsView: View {
    let onRefresh: () -> Void

    var body: some View {
        VStack(spacing: DesignTokens.Spacing.lg) {
            Image(systemName: "checkmark.shield")
                .font(.system(size: 64))
                .foregroundStyle(AtelierColors.success)

            VStack(spacing: DesignTokens.Spacing.sm) {
                Text("No Conflicts")
                    .font(DesignTokens.Typography.headlineMedium)
                Text("All documents are in sync across your devices.")
                    .font(DesignTokens.Typography.bodyMedium)
                    .foregroundStyle(AtelierColors.textSecondary)
                    .multilineTextAlignment(.center)
            }

            AtelierButton("Refresh", systemImage: "arrow.clockwise", style: .primary, size: .medium, action: onRefresh)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding()
    }
}

// MARK: - Sync Settings View

struct SyncSettingsView: View {
    @EnvironmentObject var environment: AppEnvironment
    @Environment(\.dismiss) private var dismiss
    @AppStorage("sync_lan_enabled") private var lanEnabled = true
    @AppStorage("sync_bluetooth_enabled") private var bluetoothEnabled = true
    @AppStorage("sync_cloudkit_enabled") private var cloudKitEnabled = false
    @AppStorage("sync_auto_resolve") private var autoResolve = false
    @AppStorage("sync_periodic_interval") private var periodicInterval = 30

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Toggle("Enable Sync", isOn: Binding(
                        get: { environment.syncEngine.syncState != .disconnected },
                        set: { newValue in
                            if newValue {
                                // Start sync would be triggered
                            } else {
                                environment.syncEngine.stopSync()
                            }
                        }
                    ))
                } header: {
                    Text("Sync Status")
                }

                Section {
                    Toggle("Local Network (Bonjour)", isOn: $lanEnabled)
                    Toggle("Bluetooth (Peer-to-Peer)", isOn: $bluetoothEnabled)
                    Toggle("iCloud (CloudKit)", isOn: $cloudKitEnabled)
                } header: {
                    Text("Transports")
                } footer: {
                    Text("Local Network and Bluetooth work peer-to-peer without internet. iCloud requires iCloud Drive enabled.")
                }

                Section {
                    Toggle("Auto-Resolve Conflicts", isOn: $autoResolve)
                    Picker("Sync Interval", selection: $periodicInterval) {
                        Text("15 seconds").tag(15)
                        Text("30 seconds").tag(30)
                        Text("1 minute").tag(60)
                        Text("5 minutes").tag(300)
                    }
                } header: {
                    Text("Behavior")
                } footer: {
                    Text("Auto-resolve uses heuristics to resolve simple conflicts. Complex conflicts will still require manual review.")
                }

                Section {
                    Button("Clear All Sync Data") {
                        // Clear sync data
                    }
                    .foregroundStyle(AtelierColors.error)
                } header: {
                    Text("Advanced")
                }
            }
            .navigationTitle("Sync Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    AtelierButton("Done", style: .secondary, size: .small) {
                        dismiss()
                    }
                }
            }
        }
    }
}

// MARK: - Preview

#Preview {
    SyncConflictView()
        .environmentObject(AppEnvironment())
}
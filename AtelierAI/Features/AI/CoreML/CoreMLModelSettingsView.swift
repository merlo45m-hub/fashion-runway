import SwiftUI
import AtelierAIUI

struct CoreMLModelSettingsView: View {
    @StateObject private var generationService = CoreMLGenerationService.shared
    @StateObject private var downloader = CoreMLModelDownloader.shared
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                // Current Model Section
                Section {
                    if generationService.isModelLoaded, let currentModel = generationService.currentModel {
                        HStack {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("Loaded Model")
                                    .font(DesignTokens.Typography.labelSmall)
                                    .foregroundStyle(AtelierColors.textTertiary)
                                Text(currentModel.displayName)
                                    .font(DesignTokens.Typography.bodyMedium)
                                    .foregroundStyle(AtelierColors.textPrimary)
                            }
                            Spacer()
                            AtelierBadge("Loaded", systemImage: "checkmark.circle.fill", style: .success)
                            AtelierButton("Unload", systemImage: "xmark.circle", style: .ghost, size: .small) {
                                generationService.unloadModel()
                            }
                        }
                        .padding(.vertical, DesignTokens.Spacing.xs)
                    } else {
                        Text("No model loaded")
                            .font(DesignTokens.Typography.bodyMedium)
                            .foregroundStyle(AtelierColors.textTertiary)
                            .frame(maxWidth: .infinity, alignment: .center)
                            .padding(.vertical, DesignTokens.Spacing.lg)
                    }
                } header: {
                    Text("Current Model")
                }

                // Available Models Section
                Section {
                    ForEach(CoreMLGenerationService.ModelType.allCases) { modelType in
                        ModelRowView(
                            modelType: modelType,
                            generationService: generationService,
                            downloader: downloader
                        )
                    }
                } header: {
                    Text("Available Models")
                } footer: {
                    VStack(alignment: .leading, spacing: DesignTokens.Spacing.xs) {
                        Text("Models run entirely on-device using Core ML and the Neural Engine. No data leaves your device.")
                            .font(DesignTokens.Typography.labelSmall)
                            .foregroundStyle(AtelierColors.textTertiary)
                        Text("Larger models (FLUX) require more storage and RAM. SDXL Base + Refiner provides best quality/size balance.")
                            .font(DesignTokens.Typography.labelSmall)
                            .foregroundStyle(AtelierColors.textTertiary)
                    }
                    .padding(.top, DesignTokens.Spacing.xs)
                }

                // Storage Info Section
                Section {
                    StorageInfoView()
                } header: {
                    Text("Storage")
                }

                // Advanced Settings
                Section {
                    Toggle("Auto-load last used model", isOn: .constant(true))
                    Toggle("Use Neural Engine (recommended)", isOn: .constant(true))
                    Toggle("Low memory mode", isOn: .constant(false))
                } header: {
                    Text("Advanced")
                } footer: {
                    Text("Low memory mode reduces quality but allows generation on devices with less RAM.")
                        .font(DesignTokens.Typography.labelSmall)
                        .foregroundStyle(AtelierColors.textTertiary)
                }
            }
            .navigationTitle("AI Models")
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

// MARK: - Model Row View

private struct ModelRowView: View {
    let modelType: CoreMLGenerationService.ModelType
    @ObservedObject var generationService: CoreMLGenerationService
    @ObservedObject var downloader: CoreMLModelDownloader

    private var isLoaded: Bool {
        generationService.currentModel == modelType && generationService.isModelLoaded
    }

    private var isDownloaded: Bool {
        generationService.isModelDownloaded(modelType)
    }

    private var downloadState: CoreMLModelDownloader.DownloadState? {
        downloader.getDownloadState(modelType)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.sm) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: DesignTokens.Spacing.xs) {
                        Text(modelType.displayName)
                            .font(DesignTokens.Typography.bodyMedium)
                        if modelType.supportsControlNet {
                            AtelierBadge("ControlNet", style: .info)
                        }
                    }
                    Text("~\(String(format: "%.1f", modelType.estimatedSizeGB)) GB • \(modelType.recommendedSteps) steps")
                        .font(DesignTokens.Typography.labelSmall)
                        .foregroundStyle(AtelierColors.textTertiary)
                }
                Spacer()
                statusBadge
            }

            if let state = downloadState, state.status == .downloading {
                ProgressView(value: state.progress)
                    .progressViewStyle(.linear)
                    .tint(AtelierColors.brandPrimary)
                HStack {
                    Text("\(Int(state.progress * 100))%")
                        .font(DesignTokens.Typography.monoSmall)
                    Spacer()
                    Text(formatBytes(state.bytesDownloaded) + " / " + formatBytes(state.totalBytes))
                        .font(DesignTokens.Typography.monoSmall)
                        .foregroundStyle(AtelierColors.textTertiary)
                    AtelierButton("Pause", systemImage: "pause", style: .ghost, size: .small) {
                        downloader.pauseDownload(modelType)
                    }
                }
            } else if let state = downloadState, state.status == .paused {
                HStack {
                    Text("Paused")
                        .font(DesignTokens.Typography.labelSmall)
                        .foregroundStyle(AtelierColors.warning)
                    Spacer()
                    AtelierButton("Resume", systemImage: "play", style: .primary, size: .small) {
                        Task { try? await downloader.resumeDownload(modelType) }
                    }
                    AtelierButton("Cancel", systemImage: "xmark", style: .ghost, size: .small) {
                        downloader.cancelDownload(modelType)
                    }
                }
            } else if isLoaded {
                HStack {
                    AtelierButton("Unload", systemImage: "xmark.circle", style: .ghost, size: .small) {
                        generationService.unloadModel()
                    }
                    Spacer()
                    AtelierButton("Generate", systemImage: "wand.and.stars", style: .primary, size: .small) {
                        // Navigate to generation view
                    }
                }
            } else if isDownloaded {
                HStack {
                    AtelierButton("Load", systemImage: "arrow.down.circle", style: .primary, size: .small) {
                        Task { try? await generationService.loadModel(modelType) }
                    }
                    AtelierButton("Delete", systemImage: "trash", style: .destructive, size: .small) {
                        try? downloader.deleteModel(modelType)
                    }
                    Spacer()
                }
            } else {
                AtelierButton("Download (\(String(format: "%.1f", modelType.estimatedSizeGB))GB)", systemImage: "arrow.down.circle", style: .primary, size: .small) {
                    Task {
                        do {
                            try await downloader.downloadModel(modelType)
                        } catch {
                            // Error handled by downloader state
                        }
                    }
                }
                .disabled(downloadState?.status == .downloading)
            }
        }
        .padding(.vertical, DesignTokens.Spacing.xs)
    }

    @ViewBuilder
    private var statusBadge: some View {
        if isLoaded {
            AtelierBadge("Loaded", systemImage: "checkmark.circle.fill", style: .success)
        } else if isDownloaded {
            AtelierBadge("Downloaded", systemImage: "icloud.and.arrow.down", style: .info)
        } else if let state = downloadState, state.status == .downloading {
            AtelierBadge("Downloading", systemImage: "arrow.down.circle", style: .primary)
        } else if let state = downloadState, state.status == .paused {
            AtelierBadge("Paused", systemImage: "pause.circle", style: .warning)
        } else {
            AtelierBadge("Not downloaded", style: .neutral)
        }
    }

    private func formatBytes(_ bytes: Int64) -> String {
        let formatter = ByteCountFormatter()
        formatter.allowedUnits = [.useGB, .useMB]
        formatter.countStyle = .file
        return formatter.string(fromByteCount: bytes)
    }
}

// MARK: - Storage Info View

private struct StorageInfoView: View {
    @StateObject private var generationService = CoreMLGenerationService.shared

    var body: some View {
        let availableSpace = generationService.getAvailableDiskSpace()
        let usedByModels = calculateModelsSize()

        VStack(spacing: DesignTokens.Spacing.sm) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Available Space")
                        .font(DesignTokens.Typography.labelSmall)
                        .foregroundStyle(AtelierColors.textTertiary)
                    Text(formatBytes(availableSpace))
                        .font(DesignTokens.Typography.bodyMedium)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Text("Used by Models")
                        .font(DesignTokens.Typography.labelSmall)
                        .foregroundStyle(AtelierColors.textTertiary)
                    Text(formatBytes(usedByModels))
                        .font(DesignTokens.Typography.bodyMedium)
                }
            }

            // Storage bar
            GeometryReader { geo in
                let total = availableSpace + usedByModels
                let usedRatio = total > 0 ? CGFloat(usedByModels) / CGFloat(total) : 0

                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 4)
                        .fill(AtelierColors.interactiveNormal.opacity(0.2))
                    RoundedRectangle(cornerRadius: 4)
                        .fill(AtelierColors.brandPrimary)
                        .frame(width: geo.size.width * usedRatio)
                }
            }
            .frame(height: 8)
        }
        .padding(.vertical, DesignTokens.Spacing.xs)
    }

    private func calculateModelsSize() -> Int64 {
        var total: Int64 = 0
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        let modelsDir = docs.appendingPathComponent("Models", isDirectory: true)

        if let enumerator = FileManager.default.enumerator(at: modelsDir, includingPropertiesForKeys: [.fileSizeKey]) {
            for case let fileURL as URL in enumerator {
                if let size = try? fileURL.resourceValues(forKeys: [.fileSizeKey]).fileSize {
                    total += Int64(size)
                }
            }
        }
        return total
    }

    private func formatBytes(_ bytes: Int64) -> String {
        let formatter = ByteCountFormatter()
        formatter.allowedUnits = [.useGB, .useMB]
        formatter.countStyle = .file
        return formatter.string(fromByteCount: bytes)
    }
}

// MARK: - Preview

#Preview {
    CoreMLModelSettingsView()
}
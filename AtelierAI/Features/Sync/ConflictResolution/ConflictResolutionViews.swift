import SwiftUI
import AtelierAIUI

// MARK: - Conflict List View

struct ConflictListView: View {
    @State var viewModel: ConflictResolutionViewModel
    let onResolve: () async -> Void

    var body: some View {
        NavigationStack {
            Group {
                if viewModel.isLoading {
                    ProgressView("Analyzing conflicts...")
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if viewModel.conflicts.isEmpty && viewModel.resolutions.isEmpty {
                    emptyState
                } else {
                    conflictList
                }
            }
            .navigationTitle("Sync Conflicts")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    if !viewModel.resolutions.isEmpty {
                        AtelierButton("Apply All", style: .primary, size: .small) {
                            Task { await onResolve() }
                        }
                    }
                }
                ToolbarItem(placement: .navigationBarLeading) {
                    AtelierButton("Refresh", systemImage: "arrow.clockwise", style: .ghost, size: .small) {
                        // Reload would happen here
                    }
                }
            }
        }
    }

    private var emptyState: some View {
        VStack(spacing: DesignTokens.Spacing.lg) {
            Image(systemName: "checkmark.shield")
                .font(.system(size: 64))
                .foregroundStyle(AtelierColors.success)
            Text("No Conflicts")
                .font(DesignTokens.Typography.headlineMedium)
            Text("All documents are in sync across your devices.")
                .font(DesignTokens.Typography.bodyMedium)
                .foregroundStyle(AtelierColors.textSecondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding()
    }

    private var conflictList: some View {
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
                    Text("Resolved (\(viewModel.resolutions.count))")
                }
            }
        }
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
}

// MARK: - Conflict Row View

struct ConflictRowView: View {
    let conflict: ConflictInfo
    let onResolve: (ResolutionStrategy, AnyCodable?) -> Void

    @State private var showDetail = false
    @State private var selectedStrategy: ResolutionStrategy = .keepLocal
    @State private var customValue: String = ""

    var body: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.sm) {
            HStack {
                Image(systemName: conflict.conflictType.icon)
                    .foregroundStyle(conflictColor)
                    .font(.title3)

                VStack(alignment: .leading, spacing: 2) {
                    Text(conflict.conflictType.displayName)
                        .font(DesignTokens.Typography.labelMedium)
                    Text("Property: \(conflict.property)")
                        .font(DesignTokens.Typography.labelSmall)
                        .foregroundStyle(AtelierColors.textTertiary)
                }

                Spacer()

                AtelierBadge(
                    conflict.conflictType.rawValue.capitalized,
                    style: conflictBadgeStyle
                )
            }

            // Value comparison
            HStack(spacing: DesignTokens.Spacing.md) {
                // Local value
                VStack(alignment: .leading, spacing: DesignTokens.Spacing.xxs) {
                    HStack {
                        Image(systemName: "iphone")
                            .font(.caption)
                        Text("Local")
                            .font(DesignTokens.Typography.labelSmall)
                            .foregroundStyle(AtelierColors.textSecondary)
                    }
                    ValueDisplayView(value: conflict.localValue)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(DesignTokens.Spacing.sm)
                .background(AtelierColors.brandPrimary.opacity(0.1))
                .clipShape(RoundedRectangle(cornerRadius: DesignTokens.CornerRadius.sm))

                // Remote value
                VStack(alignment: .leading, spacing: DesignTokens.Spacing.xxs) {
                    HStack {
                        Image(systemName: "person.2")
                            .font(.caption)
                        Text("Remote")
                            .font(DesignTokens.Typography.labelSmall)
                            .foregroundStyle(AtelierColors.textSecondary)
                    }
                    ValueDisplayView(value: conflict.remoteValue)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(DesignTokens.Spacing.sm)
                .background(AtelierColors.info.opacity(0.1))
                .clipShape(RoundedRectangle(cornerRadius: DesignTokens.CornerRadius.sm))
            }

            // Resolution actions
            resolutionActions
        }
        .padding(.vertical, DesignTokens.Spacing.xs)
        .onTapGesture {
            showDetail = true
        }
        .sheet(isPresented: $showDetail) {
            ConflictDetailView(
                conflict: conflict,
                onResolve: { strategy, value in
                    onResolve(strategy, value)
                    showDetail = false
                }
            )
        }
    }

    private var conflictColor: Color {
        switch conflict.conflictType {
        case .value: return AtelierColors.error
        case .insert: return AtelierColors.success
        case .delete: return AtelierColors.warning
        case .mapKey: return AtelierColors.info
        case .listOrder: return AtelierColors.brandPrimary
        }
    }

    private var conflictBadgeStyle: AtelierBadge.Style {
        switch conflict.conflictType {
        case .value: return .error
        case .insert: return .success
        case .delete: return .warning
        case .mapKey: return .info
        case .listOrder: return .primary
        }
    }

    private var resolutionActions: some View {
        HStack(spacing: DesignTokens.Spacing.xs) {
            ForEach(ConflictResolutionServiceImpl.shared.getAvailableStrategies(for: conflict)) { strategy in
                AtelierButton(strategy.displayName, systemImage: strategy.icon, style: selectedStrategy == strategy ? .primary : .secondary, size: .small) {
                    selectedStrategy = strategy
                }
            }

            if ConflictResolutionServiceImpl.shared.getAvailableStrategies(for: conflict).contains(.manual) {
                AtelierButton("Edit", systemImage: "pencil", style: .ghost, size: .small) {
                    showDetail = true
                }
            }
        }
    }
}

// MARK: - Conflict Detail View

struct ConflictDetailView: View {
    let conflict: ConflictInfo
    let onResolve: (ResolutionStrategy, AnyCodable?) -> Void

    @State private var selectedStrategy: ResolutionStrategy = .keepLocal
    @State private var customValue: String = ""
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: DesignTokens.Spacing.lg) {
                    // Header
                    HStack {
                        Image(systemName: conflict.conflictType.icon)
                            .font(.largeTitle)
                            .foregroundStyle(conflictColor)
                        VStack(alignment: .leading) {
                            Text(conflict.conflictType.displayName)
                                .font(DesignTokens.Typography.headlineSmall)
                            Text(conflict.property)
                                .font(DesignTokens.Typography.bodyMedium)
                                .foregroundStyle(AtelierColors.textSecondary)
                        }
                        Spacer()
                    }
                    .padding(.bottom, DesignTokens.Spacing.md)

                    // Values comparison
                    VStack(alignment: .leading, spacing: DesignTokens.Spacing.md) {
                        Text("Values")
                            .font(DesignTokens.Typography.labelMedium)
                            .foregroundStyle(AtelierColors.textSecondary)

                        ComparisonView(
                            label: "Local (This Device)",
                            value: conflict.localValue,
                            color: AtelierColors.brandPrimary,
                            icon: "iphone"
                        )

                        ComparisonView(
                            label: "Remote (Other Device)",
                            value: conflict.remoteValue,
                            color: AtelierColors.info,
                            icon: "person.2"
                        )
                    }

                    // Resolution Strategy
                    VStack(alignment: .leading, spacing: DesignTokens.Spacing.sm) {
                        Text("Resolution Strategy")
                            .font(DesignTokens.Typography.labelMedium)
                            .foregroundStyle(AtelierColors.textSecondary)

                        ForEach(ConflictResolutionServiceImpl.shared.getAvailableStrategies(for: conflict)) { strategy in
                            StrategyRow(
                                strategy: strategy,
                                isSelected: selectedStrategy == strategy
                            ) {
                                selectedStrategy = strategy
                            }
                        }
                    }

                    // Custom value input (for manual strategy)
                    if selectedStrategy == .manual {
                        AtelierCard {
                            VStack(alignment: .leading, spacing: DesignTokens.Spacing.sm) {
                                Text("Custom Value")
                                    .font(DesignTokens.Typography.labelMedium)
                                    .foregroundStyle(AtelierColors.textSecondary)

                                AtelierTextField(
                                    "",
                                    placeholder: "Enter JSON value...",
                                    text: $customValue
                                )

                                Text("Enter a valid JSON value (string, number, boolean, array, or object)")
                                    .font(DesignTokens.Typography.labelSmall)
                                    .foregroundStyle(AtelierColors.textTertiary)
                            }
                        }
                    }

                    // Resolve button
                    AtelierButton("Resolve Conflict", systemImage: "checkmark.circle", style: .primary, size: .large) {
                        let value = selectedStrategy == .manual && !customValue.isEmpty ?
                            parseCustomValue(customValue) : nil
                        onResolve(selectedStrategy, value)
                    }
                }
                .padding(DesignTokens.Spacing.md)
            }
            .navigationTitle("Resolve Conflict")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    AtelierButton("Cancel", style: .ghost, size: .small) {
                        dismiss()
                    }
                }
            }
        }
    }

    private var conflictColor: Color {
        switch conflict.conflictType {
        case .value: return AtelierColors.error
        case .insert: return AtelierColors.success
        case .delete: return AtelierColors.warning
        case .mapKey: return AtelierColors.info
        case .listOrder: return AtelierColors.brandPrimary
        }
    }

    private func parseCustomValue(_ string: String) -> AnyCodable? {
        guard let data = string.data(using: .utf8),
              let json = try? JSONSerialization.jsonObject(with: data) else {
            return nil
        }
        return AnyCodable(json)
    }
}

// MARK: - Comparison View

private struct ComparisonView: View {
    let label: String
    let value: AnyCodable
    let color: Color
    let icon: String

    var body: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.xs) {
            HStack {
                Image(systemName: icon)
                    .font(.caption)
                Text(label)
                    .font(DesignTokens.Typography.labelSmall)
                    .foregroundStyle(AtelierColors.textSecondary)
            }

            ValueDisplayView(value: value)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(DesignTokens.Spacing.sm)
        .background(color.opacity(0.1))
        .clipShape(RoundedRectangle(cornerRadius: DesignTokens.CornerRadius.sm))
        .overlay(
            RoundedRectangle(cornerRadius: DesignTokens.CornerRadius.sm)
                .stroke(color.opacity(0.3), lineWidth: 1)
        )
    }
}

// MARK: - Value Display View

struct ValueDisplayView: View {
    let value: AnyCodable

    var body: some View {
        Text(formatValue(value.value))
            .font(DesignTokens.Typography.monoSmall)
            .foregroundStyle(AtelierColors.textPrimary)
            .textSelection(.enabled)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func formatValue(_ value: Any) -> String {
        if let string = value as? String {
            return string
        } else if let number = value as? NSNumber {
            return number.stringValue
        } else if let array = value as? [Any] {
            return "[\(array.count) items]"
        } else if let dict = value as? [String: Any] {
            return "{\(dict.count) keys}"
        } else if value is NSNull {
            return "null"
        } else {
            return String(describing: value)
        }
    }
}

// MARK: - Strategy Row

private struct StrategyRow: View {
    let strategy: ResolutionStrategy
    let isSelected: Bool
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: DesignTokens.Spacing.sm) {
                Image(systemName: strategy.icon)
                    .font(.system(size: 20))
                    .foregroundStyle(isSelected ? AtelierColors.textOnPrimary : AtelierColors.textSecondary)
                    .frame(width: 32)

                VStack(alignment: .leading, spacing: 2) {
                    Text(strategy.displayName)
                        .font(DesignTokens.Typography.labelMedium)
                        .foregroundStyle(isSelected ? AtelierColors.textOnPrimary : AtelierColors.textPrimary)
                    Text(strategy.description)
                        .font(DesignTokens.Typography.labelSmall)
                        .foregroundStyle(isSelected ? AtelierColors.textOnPrimary.opacity(0.8) : AtelierColors.textTertiary)
                }

                Spacer()

                if isSelected {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(AtelierColors.textOnPrimary)
                }
            }
            .padding(DesignTokens.Spacing.md)
            .background(isSelected ? AtelierColors.brandPrimary : AtelierColors.panelBackground)
            .clipShape(RoundedRectangle(cornerRadius: DesignTokens.CornerRadius.md))
            .overlay(
                RoundedRectangle(cornerRadius: DesignTokens.CornerRadius.md)
                    .stroke(isSelected ? Color.clear : AtelierColors.interactiveNormal.opacity(0.2), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Resolution Row View

struct ResolutionRowView: View {
    let resolution: ConflictResolution

    var body: some View {
        HStack(spacing: DesignTokens.Spacing.sm) {
            Image(systemName: resolution.strategy.icon)
                .foregroundStyle(strategyColor)
                .font(.title3)

            VStack(alignment: .leading, spacing: 2) {
                Text("Resolved: \(resolution.strategy.displayName)")
                    .font(DesignTokens.Typography.labelMedium)
                if let value = resolution.resolvedValue {
                    Text("Value: \(formatValue(value.value))")
                        .font(DesignTokens.Typography.monoSmall)
                        .foregroundStyle(AtelierColors.textTertiary)
                        .lineLimit(1)
                }
            }

            Spacer()

            AtelierBadge("Resolved", systemImage: "checkmark.circle.fill", style: .success)
        }
        .padding(.vertical, DesignTokens.Spacing.xs)
    }

    private var strategyColor: Color {
        switch resolution.strategy {
        case .keepLocal: return AtelierColors.brandPrimary
        case .keepRemote: return AtelierColors.info
        case .merge: return AtelierColors.success
        case .manual: return AtelierColors.warning
        }
    }

    private func formatValue(_ value: Any) -> String {
        if let string = value as? String {
            return string
        } else if let number = value as? NSNumber {
            return number.stringValue
        } else if let array = value as? [Any] {
            return "[\(array.count) items]"
        } else if let dict = value as? [String: Any] {
            return "{\(dict.count) keys}"
        } else if value is NSNull {
            return "null"
        } else {
            return String(describing: value)
        }
    }
}

// MARK: - Sync Conflict Overview

struct SyncConflictOverviewView: View {
    let conflicts: [SyncConflict]
    let onSelect: (SyncConflict) -> Void

    var body: some View {
        NavigationStack {
            List {
                ForEach(conflicts) { conflict in
                    SyncConflictRow(conflict: conflict)
                        .onTapGesture {
                            onSelect(conflict)
                        }
                }
            }
            .navigationTitle("Sync Conflicts")
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}

struct SyncConflictRow: View {
    let conflict: SyncConflict

    var body: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.sm) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(conflict.documentName)
                        .font(DesignTokens.Typography.bodyMedium)
                    Text("\(conflict.conflictCount) conflict\(conflict.conflictCount == 1 ? "" : "s")")
                        .font(DesignTokens.Typography.labelSmall)
                        .foregroundStyle(AtelierColors.textTertiary)
                }

                Spacer()

                VStack(alignment: .trailing, spacing: 2) {
                    AtelierBadge(
                        conflict.severity.rawValue.capitalized,
                        style: severityBadgeStyle
                    )
                    Text(conflict.lastConflictDate, style: .relative)
                        .font(DesignTokens.Typography.monoSmall)
                        .foregroundStyle(AtelierColors.textTertiary)
                }
            }

            // Conflicting peers
            if !conflict.conflictingPeers.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: DesignTokens.Spacing.xs) {
                        ForEach(conflict.conflictingPeers) { peer in
                            PeerBadge(peer: peer)
                        }
                    }
                }
            }
        }
        .padding(.vertical, DesignTokens.Spacing.xs)
    }

    private var severityBadgeStyle: AtelierBadge.Style {
        switch conflict.severity {
        case .low: return .success
        case .medium: return .warning
        case .high: return .error
        }
    }
}

struct PeerBadge: View {
    let peer: PeerInfo

    var body: some View {
        HStack(spacing: DesignTokens.Spacing.xxs) {
            Circle()
                .fill(peer.isOnline ? AtelierColors.success : AtelierColors.textTertiary)
                .frame(width: 8, height: 8)
            Text(peer.name)
                .font(DesignTokens.Typography.labelSmall)
            Text(peer.deviceName)
                .font(DesignTokens.Typography.labelSmall)
                .foregroundStyle(AtelierColors.textTertiary)
        }
        .padding(.horizontal, DesignTokens.Spacing.sm)
        .padding(.vertical, DesignTokens.Spacing.xxs)
        .background(AtelierColors.panelBackground)
        .clipShape(Capsule())
    }
}

// MARK: - Preview

#Preview("Conflict List") {
    ConflictListView(viewModel: ConflictResolutionViewModel()) {
        // onResolve
    }
}

#Preview("Conflict Detail") {
    ConflictDetailView(
        conflict: ConflictInfo(
            objectId: ObjId("123"),
            property: "strokes",
            conflictType: .value,
            localValue: AnyCodable(["stroke1", "stroke2"]),
            remoteValue: AnyCodable(["stroke3", "stroke4"]),
            localActor: ActorId("local"),
            remoteActor: ActorId("remote")
        ),
        onResolve: { _, _ in }
    )
}
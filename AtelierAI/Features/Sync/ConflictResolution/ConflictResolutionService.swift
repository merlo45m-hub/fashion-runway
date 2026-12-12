import Foundation
import Automerge
import OSLog

@MainActor
public final class ConflictResolutionServiceImpl: ConflictResolutionService {
    public static let shared = ConflictResolutionServiceImpl()

    private let logger = Logger(subsystem: "com.atelierai", category: "ConflictResolution")

    private init() {}

    // MARK: - Conflict Detection

    public func detectConflicts(in document: Document) async throws -> [ConflictInfo] {
        var conflicts: [ConflictInfo] = []

        // Get all conflicts from the document
        let docConflicts = document.getConflicts()

        for conflict in docConflicts {
            let conflictInfo = try convertAutomergeConflict(conflict)
            conflicts.append(conflictInfo)
        }

        logger.info("Detected \(conflicts.count) conflicts in document")
        return conflicts
    }

    public func getConflictSummary(for documentId: String) async throws -> DocumentConflictSummary {
        // This would typically load the document and analyze conflicts
        // For now, return a placeholder
        return DocumentConflictSummary(
            documentId: documentId,
            totalConflicts: 0,
            conflictsByType: [:],
            localActor: ActorId("local"),
            remoteActors: [],
            lastSyncDate: Date(),
            canAutoResolve: true
        )
    }

    // MARK: - Auto Resolution

    public func autoResolve(conflicts: [ConflictInfo]) async throws -> [ConflictResolution] {
        var resolutions: [ConflictResolution] = []

        for conflict in conflicts {
            let strategy = determineAutoStrategy(for: conflict)
            let resolvedValue = try computeResolvedValue(conflict: conflict, strategy: strategy)

            let resolution = ConflictResolution(
                conflictId: conflict.id,
                strategy: strategy,
                resolvedValue: resolvedValue,
                metadata: ["autoResolved": "true", "strategy": strategy.rawValue]
            )
            resolutions.append(resolution)
        }

        logger.info("Auto-resolved \(resolutions.count) conflicts")
        return resolutions
    }

    // MARK: - Apply Resolution

    public func applyResolution(_ resolution: ConflictResolution, to document: inout Document) async throws {
        // Apply the resolution to the document
        // This would use Automerge's conflict resolution APIs
        logger.info("Applying resolution for conflict \(resolution.conflictId) with strategy \(resolution.strategy)")

        // In a real implementation, this would:
        // 1. Find the conflicting object/property in the document
        // 2. Apply the resolved value using document.put() or similar
        // 3. Mark the conflict as resolved
    }

    // MARK: - Available Strategies

    public func getAvailableStrategies(for conflict: ConflictInfo) -> [ResolutionStrategy] {
        var strategies: [ResolutionStrategy] = [.keepLocal, .keepRemote]

        switch conflict.conflictType {
        case .value:
            strategies.append(.merge)
            strategies.append(.manual)
        case .insert, .delete:
            strategies.append(.merge) // For list insertions/deletions
        case .mapKey:
            strategies.append(.manual)
        case .listOrder:
            strategies.append(.merge) // Can merge ordering
        }

        return strategies
    }

    // MARK: - Private Helpers

    private func convertAutomergeConflict(_ conflict: Automerge.Conflict) throws -> ConflictInfo {
        // Convert Automerge's internal conflict representation to our ConflictInfo
        // This is simplified - actual implementation would inspect the conflict details
        return ConflictInfo(
            objectId: conflict.obj,
            property: conflict.prop.description,
            conflictType: mapConflictType(conflict),
            localValue: AnyCodable(conflict.localValue?.description ?? ""),
            remoteValue: AnyCodable(conflict.remoteValue?.description ?? ""),
            localActor: conflict.localActor,
            remoteActor: conflict.remoteActor
        )
    }

    private func mapConflictType(_ conflict: Automerge.Conflict) -> ConflictType {
        // Determine conflict type from Automerge conflict
        // Simplified mapping
        return .value
    }

    private func determineAutoStrategy(for conflict: ConflictInfo) -> ResolutionStrategy {
        // Simple heuristic: prefer local for value conflicts, merge for list conflicts
        switch conflict.conflictType {
        case .value:
            return .keepLocal
        case .insert, .delete, .listOrder:
            return .merge
        case .mapKey:
            return .keepLocal
        }
    }

    private func computeResolvedValue(conflict: ConflictInfo, strategy: ResolutionStrategy) throws -> AnyCodable? {
        switch strategy {
        case .keepLocal:
            return conflict.localValue
        case .keepRemote:
            return conflict.remoteValue
        case .merge:
            return try mergeValues(local: conflict.localValue, remote: conflict.remoteValue)
        case .manual:
            return nil // Requires user input
        }
    }

    private func mergeValues(local: AnyCodable, remote: AnyCodable) throws -> AnyCodable {
        // Attempt to merge two values
        // This is a simplified implementation
        switch (local.value, remote.value) {
        case (let l as String, let r as String):
            return AnyCodable(l + " | " + r)
        case (let l as [Any], let r as [Any]):
            return AnyCodable(l + r)
        case (let l as [String: Any], let r as [String: Any]):
            var merged = l
            for (key, value) in r {
                merged[key] = value
            }
            return AnyCodable(merged)
        default:
            // Can't auto-merge, fallback to local
            return local
        }
    }
}

// MARK: - Conflict Resolution View Model

@MainActor
@Observable
public final class ConflictResolutionViewModel {
    public var conflicts: [ConflictInfo] = []
    public var selectedConflict: ConflictInfo?
    public var resolutions: [ConflictResolution] = []
    public var isLoading = false
    public var error: String?
    public var showResolutionSheet = false

    private let service = ConflictResolutionServiceImpl.shared
    private var currentDocument: Document?

    public func loadConflicts(for document: Document) async {
        isLoading = true
        error = nil
        currentDocument = document

        do {
            conflicts = try await service.detectConflicts(in: document)
            // Try auto-resolve
            resolutions = try await service.autoResolve(conflicts: conflicts)
        } catch {
            self.error = error.localizedDescription
            logger.error("Failed to load conflicts: \(error)")
        }

        isLoading = false
    }

    public func resolveConflict(_ conflict: ConflictInfo, strategy: ResolutionStrategy, customValue: AnyCodable? = nil) {
        let resolvedValue = customValue ?? (strategy == .keepLocal ? conflict.localValue :
                                              strategy == .keepRemote ? conflict.remoteValue : nil)

        let resolution = ConflictResolution(
            conflictId: conflict.id,
            strategy: strategy,
            resolvedValue: resolvedValue
        )

        resolutions.removeAll { $0.conflictId == conflict.id }
        resolutions.append(resolution)

        // Remove from conflicts list
        conflicts.removeAll { $0.id == conflict.id }
    }

    public func applyAllResolutions() async throws {
        guard var document = currentDocument else { return }

        for resolution in resolutions {
            try await service.applyResolution(resolution, to: &document)
        }

        // Save the resolved document
        // This would typically go through the SyncEngine
        logger.info("Applied \(resolutions.count) resolutions")
    }

    public func getAvailableStrategies(for conflict: ConflictInfo) -> [ResolutionStrategy] {
        service.getAvailableStrategies(for: conflict)
    }
}

private let logger = Logger(subsystem: "com.atelierai", category: "ConflictResolutionVM")
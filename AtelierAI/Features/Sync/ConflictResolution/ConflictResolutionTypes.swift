import Foundation
import Automerge
import SwiftUI

// MARK: - Conflict Types

public struct ConflictInfo: Identifiable, Sendable {
    public let id: UUID
    public let objectId: ObjId
    public let property: String
    public let conflictType: ConflictType
    public let localValue: AnyCodable
    public let remoteValue: AnyCodable
    public let localActor: ActorId
    public let remoteActor: ActorId
    public let timestamp: Date

    public init(
        objectId: ObjId,
        property: String,
        conflictType: ConflictType,
        localValue: AnyCodable,
        remoteValue: AnyCodable,
        localActor: ActorId,
        remoteActor: ActorId
    ) {
        self.id = UUID()
        self.objectId = objectId
        self.property = property
        self.conflictType = conflictType
        self.localValue = localValue
        self.remoteValue = remoteValue
        self.localActor = localActor
        self.remoteActor = remoteActor
        self.timestamp = Date()
    }
}

public enum ConflictType: String, CaseIterable, Sendable {
    case value = "value"
    case insert = "insert"
    case delete = "delete"
    case mapKey = "mapKey"
    case listOrder = "listOrder"

    public var displayName: String {
        switch self {
        case .value: return "Value Conflict"
        case .insert: return "Insert Conflict"
        case .delete: return "Delete Conflict"
        case .mapKey: return "Map Key Conflict"
        case .listOrder: return "List Order Conflict"
        }
    }

    public var icon: String {
        switch self {
        case .value: return "equal.circle"
        case .insert: return "plus.circle"
        case .delete: return "minus.circle"
        case .mapKey: return "key.fill"
        case .listOrder: return "list.bullet"
        }
    }
}

// MARK: - Resolution Strategies

public enum ResolutionStrategy: String, CaseIterable, Sendable, Identifiable {
    case keepLocal = "keepLocal"
    case keepRemote = "keepRemote"
    case merge = "merge"
    case manual = "manual"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .keepLocal: return "Keep Local"
        case .keepRemote: return "Keep Remote"
        case .merge: return "Merge Both"
        case .manual: return "Manual Edit"
        }
    }

    public var description: String {
        switch self {
        case .keepLocal: return "Use your local version, discard remote changes"
        case .keepRemote: return "Use remote version, discard your changes"
        case .merge: return "Attempt automatic merge of both versions"
        case .manual: return "Manually edit the resolved value"
        }
    }

    public var icon: String {
        switch self {
        case .keepLocal: return "iphone"
        case .keepRemote: return "person.2"
        case .merge: return "arrow.triangle.merge"
        case .manual: return "pencil"
        }
    }
}

// MARK: - Conflict Resolution Result

public struct ConflictResolution: Sendable {
    public let conflictId: UUID
    public let strategy: ResolutionStrategy
    public let resolvedValue: AnyCodable?
    public let metadata: [String: String]

    public init(
        conflictId: UUID,
        strategy: ResolutionStrategy,
        resolvedValue: AnyCodable? = nil,
        metadata: [String: String] = [:]
    ) {
        self.conflictId = conflictId
        self.strategy = strategy
        self.resolvedValue = resolvedValue
        self.metadata = metadata
    }
}

// MARK: - Document Conflict Summary

public struct DocumentConflictSummary: Sendable {
    public let documentId: String
    public let totalConflicts: Int
    public let conflictsByType: [ConflictType: Int]
    public let localActor: ActorId
    public let remoteActors: [ActorId]
    public let lastSyncDate: Date?
    public let canAutoResolve: Bool

    public init(
        documentId: String,
        totalConflicts: Int,
        conflictsByType: [ConflictType: Int],
        localActor: ActorId,
        remoteActors: [ActorId],
        lastSyncDate: Date?,
        canAutoResolve: Bool
    ) {
        self.documentId = documentId
        self.totalConflicts = totalConflicts
        self.conflictsByType = conflictsByType
        self.localActor = localActor
        self.remoteActors = remoteActors
        self.lastSyncDate = lastSyncDate
        self.canAutoResolve = canAutoResolve
    }
}

// MARK: - AnyCodable for flexible value storage

public struct AnyCodable: Codable, Sendable {
    public let value: Any

    public init(_ value: Any) {
        self.value = value
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if container.decodeNil() {
            self.value = NSNull()
        } else if let bool = try? container.decode(Bool.self) {
            self.value = bool
        } else if let int = try? container.decode(Int.self) {
            self.value = int
        } else if let double = try? container.decode(Double.self) {
            self.value = double
        } else if let string = try? container.decode(String.self) {
            self.value = string
        } else if let array = try? container.decode([AnyCodable].self) {
            self.value = array.map { $0.value }
        } else if let dict = try? container.decode([String: AnyCodable].self) {
            self.value = dict.mapValues { $0.value }
        } else {
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Cannot decode value")
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch value {
        case is NSNull:
            try container.encodeNil()
        case let bool as Bool:
            try container.encode(bool)
        case let int as Int:
            try container.encode(int)
        case let double as Double:
            try container.encode(double)
        case let string as String:
            try container.encode(string)
        case let array as [Any]:
            try container.encode(array.map { AnyCodable($0) })
        case let dict as [String: Any]:
            try container.encode(dict.mapValues { AnyCodable($0) })
        default:
            throw EncodingError.invalidValue(value, EncodingError.Context(codingPath: encoder.codingPath, debugDescription: "Cannot encode value"))
        }
    }
}

// MARK: - Conflict Resolution Service Protocol

@MainActor
public protocol ConflictResolutionService: AnyObject, Sendable {
    func detectConflicts(in document: Document) async throws -> [ConflictInfo]
    func getConflictSummary(for documentId: String) async throws -> DocumentConflictSummary
    func autoResolve(conflicts: [ConflictInfo]) async throws -> [ConflictResolution]
    func applyResolution(_ resolution: ConflictResolution, to document: inout Document) async throws
    func getAvailableStrategies(for conflict: ConflictInfo) -> [ResolutionStrategy]
}

// MARK: - Sync Conflict (for UI display)

public struct SyncConflict: Identifiable, Sendable {
    public let id: UUID
    public let documentId: String
    public let documentName: String
    public let conflictCount: Int
    public let conflictingPeers: [PeerInfo]
    public let lastConflictDate: Date
    public let severity: Severity

    public init(
        documentId: String,
        documentName: String,
        conflictCount: Int,
        conflictingPeers: [PeerInfo],
        lastConflictDate: Date,
        severity: Severity
    ) {
        self.id = UUID()
        self.documentId = documentId
        self.documentName = documentName
        self.conflictCount = conflictCount
        self.conflictingPeers = conflictingPeers
        self.lastConflictDate = lastConflictDate
        self.severity = severity
    }

    public enum Severity: String, Sendable {
        case low = "low"
        case medium = "medium"
        case high = "high"

        public var color: Color {
            switch self {
            case .low: return .green
            case .medium: return .orange
            case .high: return .red
            }
        }
    }
}

public struct PeerInfo: Identifiable, Sendable {
    public let id: String
    public let name: String
    public let deviceName: String
    public let lastSeen: Date
    public let isOnline: Bool

    public init(id: String, name: String, deviceName: String, lastSeen: Date, isOnline: Bool) {
        self.id = id
        self.name = name
        self.deviceName = deviceName
        self.lastSeen = lastSeen
        self.isOnline = isOnline
    }
}
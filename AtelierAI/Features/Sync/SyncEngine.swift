import Foundation
import Automerge
import OrderedCollections
import SwiftData
import Combine

@MainActor
final class SyncEngine: ObservableObject {
    static let shared = SyncEngine()

    @Published var peers: [SyncPeer] = []
    @Published var syncState: SyncState = .disconnected
    @Published var documentID: DocumentID?
    @Published var lastSyncedAt: Date?
    @Published var hasConflicts = false
    @Published var conflictCount = 0

    private var document: Document?
    private var transports: [SyncTransport] = []
    private var modelContainer: ModelContainer?
    private var cancellables = Set<AnyCancellable>()
    private let conflictService = ConflictResolutionServiceImpl.shared

    private init() {}

    func configure(with container: ModelContainer) {
        self.modelContainer = container
        setupTransports()
    }

    private func setupTransports() {
        let lanTransport = LANTransport()
        lanTransport.delegate = self
        transports.append(lanTransport)

        let btTransport = BluetoothTransport()
        btTransport.delegate = self
        transports.append(btTransport)

        if CloudKitSync.isAvailable {
            let cloudKitTransport = CloudKitSync()
            cloudKitTransport.delegate = self
            transports.append(cloudKitTransport)
        }
    }

    func startSync(for project: DesignProject) async throws {
        syncState = .connecting

        let docID = try await createOrLoadDocument(for: project)
        self.documentID = docID

        for transport in transports {
            try await transport.start(engine: self, documentID: docID)
        }

        syncState = .connected
        startPeriodicSync()
    }

    func stopSync() {
        for transport in transports {
            transport.stop()
        }
        syncState = .disconnected
        document = nil
        documentID = nil
        peers = []
    }

    private func createOrLoadDocument(for project: DesignProject) async throws -> DocumentID {
        let key = "sync_doc_\(project.id.uuidString)"
        let defaults = UserDefaults.standard

        if let data = defaults.data(forKey: key),
           let docID = try? JSONDecoder().decode(DocumentID.self, from: data) {
            document = try Document.load(docID)
            return docID
        }

        let newDoc = try Document()
        try applyProjectToDocument(newDoc, project)
        let docID = newDoc.id

        let data = try JSONEncoder().encode(docID)
        defaults.set(data, forKey: key)

        document = newDoc
        return docID
    }

    private func applyProjectToDocument(_ doc: Document, _ project: DesignProject) throws {
        try doc.put(key: "project", value: project.toSyncRepresentation())
    }

    func updateProject(_ project: DesignProject) throws {
        guard let doc = document else { return }
        try doc.put(key: "project", value: project.toSyncRepresentation())
        broadcastChanges()
    }

    func updateCanvasLayers(_ layers: [CanvasLayer]) throws {
        guard let doc = document else { return }
        try doc.put(key: "layers", value: layers.map { $0.toSyncRepresentation() })
        broadcastChanges()
    }

    func addAnnotation(_ annotation: CanvasAnnotation) throws {
        guard let doc = document else { return }
        var annotations: [CanvasAnnotation] = (try? doc.get(key: "annotations")) ?? []
        annotations.append(annotation)
        try doc.put(key: "annotations", value: annotations.map { $0.toSyncRepresentation() })
        broadcastChanges()
    }

    func updateAnnotation(_ annotation: CanvasAnnotation) throws {
        guard let doc = document else { return }
        var annotations: [CanvasAnnotation] = (try? doc.get(key: "annotations")) ?? []
        if let idx = annotations.firstIndex(where: { $0.id == annotation.id }) {
            annotations[idx] = annotation
            try doc.put(key: "annotations", value: annotations.map { $0.toSyncRepresentation() })
            broadcastChanges()
        }
    }

    func deleteAnnotation(id: UUID) throws {
        guard let doc = document else { return }
        var annotations: [CanvasAnnotation] = (try? doc.get(key: "annotations")) ?? []
        annotations.removeAll { $0.id == id }
        try doc.put(key: "annotations", value: annotations.map { $0.toSyncRepresentation() })
        broadcastChanges()
    }

    private func broadcastChanges() {
        guard let doc = document else { return }
        let changes = doc.changes
        for transport in transports {
            transport.send(changes)
        }
    }

    func receiveChanges(_ changes: [Data]) {
        guard let doc = document else { return }
        do {
            try doc.merge(changes)
            applyDocumentToModels(doc)
            lastSyncedAt = Date()
        } catch {
            print("Failed to merge changes: \(error)")
        }
    }

    private func applyDocumentToModels(_ doc: Document) {
        guard let container = modelContainer else { return }
        let context = ModelContext(container)

        if let projectData: SyncProject = try? doc.get(key: "project") {
            if let project = try? context.fetch(FetchDescriptor<DesignProject>(predicate: #Predicate { $0.id == projectData.id })).first {
                project.applySyncRepresentation(projectData)
                try? context.save()
            }
        }

        if let layersData: [SyncCanvasLayer] = try? doc.get(key: "layers") {
            for layerData in layersData {
                if let layer = try? context.fetch(FetchDescriptor<CanvasLayer>(predicate: #Predicate { $0.id == layerData.id })).first {
                    layer.applySyncRepresentation(layerData)
                }
            }
            try? context.save()
        }

        if let annotationsData: [SyncCanvasAnnotation] = try? doc.get(key: "annotations") {
            for annotationData in annotationsData {
                let annotation = CanvasAnnotation(from: annotationData)
                context.insert(annotation)
            }
            try? context.save()
        }
    }

    private func startPeriodicSync() {
        Timer.publish(every: 30, on: .main, in: .common)
            .autoconnect()
            .sink { [weak self] _ in
                self?.broadcastChanges()
            }
            .store(in: &cancellables)
    }

    // MARK: - Conflict Detection

    func checkForConflicts() async {
        guard let doc = document else { return }

        do {
            let conflicts = try await conflictService.detectConflicts(in: doc)
            conflictCount = conflicts.count
            hasConflicts = !conflicts.isEmpty
        } catch {
            logger.error("Failed to check conflicts: \(error)")
        }
    }

    func getConflicts() async -> [ConflictInfo] {
        guard let doc = document else { return [] }
        do {
            return try await conflictService.detectConflicts(in: doc)
        } catch {
            logger.error("Failed to get conflicts: \(error)")
            return []
        }
    }

    func autoResolveConflicts() async -> [ConflictResolution] {
        guard let doc = document else { return [] }
        do {
            let conflicts = try await conflictService.detectConflicts(in: doc)
            return try await conflictService.autoResolve(conflicts: conflicts)
        } catch {
            logger.error("Failed to auto-resolve conflicts: \(error)")
            return []
        }
    }

    func applyResolutions(_ resolutions: [ConflictResolution]) async throws {
        guard var doc = document else { return }
        for resolution in resolutions {
            try await conflictService.applyResolution(resolution, to: &doc)
        }
        // Re-save document
        if let docID = documentID {
            try doc.save(docID)
        }
        await checkForConflicts()
    }

    func getConflictSummary() async -> DocumentConflictSummary? {
        guard let docID = documentID else { return nil }
        do {
            return try await conflictService.getConflictSummary(for: docID.description)
        } catch {
            logger.error("Failed to get conflict summary: \(error)")
            return nil
        }
    }
}

private let logger = Logger(subsystem: "com.atelierai", category: "SyncEngine")

enum SyncState {
    case disconnected
    case connecting
    case connected
    case syncing
    case error(String)
}

struct SyncPeer: Identifiable, Hashable {
    let id: UUID
    let name: String
    let transportType: TransportType
    var isConnected: Bool
    var lastSeen: Date
}

enum TransportType: String, CaseIterable {
    case lan = "LAN"
    case bluetooth = "Bluetooth"
    case cloudKit = "iCloud"
}

protocol SyncTransport: AnyObject {
    var delegate: SyncTransportDelegate? { get set }
    func start(engine: SyncEngine, documentID: DocumentID) async throws
    func stop()
    func send(_ changes: [Data])
}

protocol SyncTransportDelegate: AnyObject {
    func transport(_ transport: SyncTransport, didDiscoverPeer peer: SyncPeer)
    func transport(_ transport: SyncTransport, didLosePeer peer: SyncPeer)
    func transport(_ transport: SyncTransport, didReceiveChanges changes: [Data])
    func transport(_ transport: SyncTransport, didUpdateState state: SyncState)
}
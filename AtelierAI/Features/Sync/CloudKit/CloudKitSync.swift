import Foundation
import CloudKit
import Combine

final class CloudKitSync: NSObject, SyncTransport {
    static let isAvailable: Bool = {
        return FileManager.default.ubiquityIdentityToken != nil
    }()

    weak var delegate: SyncTransportDelegate?

    private let container = CKContainer.default()
    private var database: CKDatabase { container.privateCloudDatabase }
    private var syncSubscription: CKQuerySubscription?
    private var lastSyncToken: CKServerChangeToken?
    private var documentID: DocumentID?
    private var engine: SyncEngine?

    func start(engine: SyncEngine, documentID: DocumentID) async throws {
        self.engine = engine
        self.documentID = documentID

        try await setupSubscription()
        try await fetchInitialChanges()
    }

    func stop() {
        if let subscription = syncSubscription {
            database.delete(withSubscriptionID: subscription.subscriptionID) { _, _ in }
        }
        syncSubscription = nil
    }

    func send(_ changes: [Data]) {
        guard let docID = documentID else { return }
        let record = CKRecord(recordType: "SyncDocument", recordID: CKRecord.ID(recordName: docID.description))
        record["changes"] = encodeChanges(changes) as CKRecordValue
        record["timestamp"] = Date() as CKRecordValue
        record["deviceID"] = UIDevice.current.identifierForVendor?.uuidString as CKRecordValue?

        database.save(record) { [weak self] _, error in
            if let error = error {
                print("CloudKit save failed: \(error)")
            }
        }
    }

    private func setupSubscription() async throws {
        let predicate = NSPredicate(format: "recordType == %@", "SyncDocument")
        let subscription = CKQuerySubscription(recordType: "SyncDocument", predicate: predicate, options: [.firesOnRecordCreation, .firesOnRecordUpdate])
        let notificationInfo = CKSubscription.NotificationInfo()
        notificationInfo.shouldSendContentAvailable = true
        subscription.notificationInfo = notificationInfo

        do {
            syncSubscription = try await database.save(subscription)
        } catch let error as CKError where error.code == .serverRecordChanged {
            syncSubscription = try await database.fetchSubscription(withIdentifier: subscription.subscriptionID)
        }
    }

    private func fetchInitialChanges() async throws {
        let query = CKQuery(recordType: "SyncDocument", predicate: NSPredicate(value: true))
        query.sortDescriptors = [NSSortDescriptor(key: "timestamp", ascending: false)]

        let (results, token) = try await database.records(matching: query, resultsLimit: 100)
        lastSyncToken = token

        var allChanges: [Data] = []
        for (_, result) in results {
            switch result {
            case .success(let record):
                if let changesData = record["changes"] as? Data {
                    let changes = decodeChanges(changesData)
                    allChanges.append(contentsOf: changes)
                }
            case .failure(let error):
                print("CloudKit fetch error: \(error)")
            }
        }

        if !allChanges.isEmpty {
            delegate?.transport(self, didReceiveChanges: allChanges)
        }
    }

    func fetchChanges() async {
        guard let token = lastSyncToken else { return }

        do {
            let (results, newToken) = try await database.records(matching: CKQuery(recordType: "SyncDocument", predicate: NSPredicate(value: true)), resultsLimit: 100, inZoneWith: nil, desiredKeys: ["changes", "timestamp"], resultsOffset: 0)
            lastSyncToken = newToken

            var allChanges: [Data] = []
            for (_, result) in results {
                switch result {
                case .success(let record):
                    if let changesData = record["changes"] as? Data {
                        let changes = decodeChanges(changesData)
                        allChanges.append(contentsOf: changes)
                    }
                case .failure(let error):
                    print("CloudKit changes error: \(error)")
                }
            }

            if !allChanges.isEmpty {
                delegate?.transport(self, didReceiveChanges: allChanges)
            }
        } catch {
            print("CloudKit fetch changes failed: \(error)")
        }
    }

    private func encodeChanges(_ changes: [Data]) -> Data {
        var buffer = Data()
        var count = UInt32(changes.count)
        buffer.append(Data(bytes: &count, count: 4))
        for change in changes {
            var length = UInt32(change.count)
            buffer.append(Data(bytes: &length, count: 4))
            buffer.append(change)
        }
        return buffer
    }

    private func decodeChanges(_ data: Data) -> [Data] {
        var changes: [Data] = []
        var offset = 0
        guard data.count >= 4 else { return changes }
        let count = data.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: offset, as: UInt32.self) }
        offset += 4
        for _ in 0..<count {
            guard offset + 4 <= data.count else { break }
            let length = data.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: offset, as: UInt32.self) }
            offset += 4
            guard offset + Int(length) <= data.count else { break }
            let changeData = data.subdata(in: offset..<offset + Int(length))
            changes.append(changeData)
            offset += Int(length)
        }
        return changes
    }
}
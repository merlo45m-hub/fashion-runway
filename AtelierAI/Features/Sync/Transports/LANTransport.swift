import Foundation
import Network
import Combine

final class LANTransport: NSObject, SyncTransport {
    weak var delegate: SyncTransportDelegate?

    private var listener: NWListener?
    private var browser: NWBrowser?
    private var connections: [NWConnection] = []
    private let serviceType = "_atelierai._tcp."
    private let queue = DispatchQueue(label: "com.atelierai.sync.lan")

    func start(engine: SyncEngine, documentID: DocumentID) async throws {
        let parameters = NWParameters.tcp
        parameters.includePeerToPeer = true

        listener = try NWListener(using: parameters)
        listener?.service = NWListener.Service(name: UIDevice.current.name, type: serviceType)
        listener?.newConnectionHandler = { [weak self] connection in
            self?.handleNewConnection(connection)
        }
        listener?.stateUpdateHandler = { [weak self] state in
            self?.handleListenerState(state)
        }
        listener?.start(queue: queue)

        let browserDescriptor = NWBrowser.Descriptor.bonjour(type: serviceType, domain: nil)
        browser = NWBrowser(for: browserDescriptor, using: parameters)
        browser?.browseResultsChangedHandler = { [weak self] results, changes in
            self?.handleBrowseResults(results, changes: changes)
        }
        browser?.stateUpdateHandler = { [weak self] state in
            self?.handleBrowserState(state)
        }
        browser?.start(queue: queue)
    }

    func stop() {
        listener?.cancel()
        browser?.cancel()
        for connection in connections {
            connection.cancel()
        }
        connections.removeAll()
    }

    func send(_ changes: [Data]) {
        let data = encodeChanges(changes)
        for connection in connections where connection.state == .ready {
            connection.send(content: data, completion: .contentProcessed { _ in })
        }
    }

    private func handleNewConnection(_ connection: NWConnection) {
        connection.stateUpdateHandler = { [weak self] state in
            self?.handleConnectionState(connection, state: state)
        }
        connection.start(queue: queue)
        connections.append(connection)
        receive(on: connection)
    }

    private func handleConnectionState(_ connection: NWConnection, state: NWConnection.State) {
        switch state {
        case .ready:
            let peer = SyncPeer(
                id: UUID(),
                name: connection.endpoint.debugDescription,
                transportType: .lan,
                isConnected: true,
                lastSeen: Date()
            )
            delegate?.transport(self, didDiscoverPeer: peer)
        case .failed(let error):
            print("LAN connection failed: \(error)")
            connections.removeAll { $0 === connection }
            connection.cancel()
        case .cancelled:
            connections.removeAll { $0 === connection }
        default:
            break
        }
    }

    private func receive(on connection: NWConnection) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 65536) { [weak self] data, _, isComplete, error in
            guard let self = self else { return }
            if let data = data, !data.isEmpty {
                let changes = self.decodeChanges(data)
                self.delegate?.transport(self, didReceiveChanges: changes)
            }
            if !isComplete, error == nil {
                self.receive(on: connection)
            }
        }
    }

    private func handleListenerState(_ state: NWListener.State) {
        switch state {
        case .ready:
            delegate?.transport(self, didUpdateState: .connected)
        case .failed(let error):
            delegate?.transport(self, didUpdateState: .error(error.localizedDescription))
        case .cancelled:
            delegate?.transport(self, didUpdateState: .disconnected)
        default:
            break
        }
    }

    private func handleBrowserState(_ state: NWBrowser.State) {
        switch state {
        case .failed(let error):
            print("LAN browser failed: \(error)")
        case .cancelled:
            break
        default:
            break
        }
    }

    private func handleBrowseResults(_ results: Set<NWBrowser.Result>, changes: [NWBrowser.Result.Change]) {
        for change in changes {
            switch change {
            case .added(let result):
                connectToResult(result)
            case .removed(let result):
                disconnectFromResult(result)
            case .changed(let result, _):
                break
            @unknown default:
                break
            }
        }
    }

    private func connectToResult(_ result: NWBrowser.Result) {
        let connection = NWConnection(to: result.endpoint, using: .tcp)
        connection.stateUpdateHandler = { [weak self] state in
            self?.handleConnectionState(connection, state: state)
        }
        connection.start(queue: queue)
        connections.append(connection)
        receive(on: connection)
    }

    private func disconnectFromResult(_ result: NWBrowser.Result) {
        if let connection = connections.first(where: { $0.endpoint == result.endpoint }) {
            connection.cancel()
            connections.removeAll { $0 === connection }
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
import Foundation
import MultipeerConnectivity
import Combine

final class BluetoothTransport: NSObject, SyncTransport {
    weak var delegate: SyncTransportDelegate?

    private let serviceType = "atelierai-sync"
    private let myPeerID = MCPeerID(displayName: UIDevice.current.name)
    private var session: MCSession?
    private var advertiser: MCNearbyServiceAdvertiser?
    private var browser: MCNearbyServiceBrowser?
    private var peerMapping: [MCPeerID: SyncPeer] = [:]

    func start(engine: SyncEngine, documentID: DocumentID) async throws {
        session = MCSession(peer: myPeerID, securityIdentity: nil, encryptionPreference: .required)
        session?.delegate = self

        advertiser = MCNearbyServiceAdvertiser(peer: myPeerID, discoveryInfo: nil, serviceType: serviceType)
        advertiser?.delegate = self
        advertiser?.startAdvertisingPeer()

        browser = MCNearbyServiceBrowser(peer: myPeerID, serviceType: serviceType)
        browser?.delegate = self
        browser?.startBrowsingForPeers()
    }

    func stop() {
        advertiser?.stopAdvertisingPeer()
        browser?.stopBrowsingForPeers()
        session?.disconnect()
        session = nil
        peerMapping.removeAll()
    }

    func send(_ changes: [Data]) {
        guard let session = session else { return }
        let data = encodeChanges(changes)
        let connectedPeers = session.connectedPeers
        guard !connectedPeers.isEmpty else { return }
        try? session.send(data, toPeers: connectedPeers, with: .reliable)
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

extension BluetoothTransport: MCSessionDelegate {
    func session(_ session: MCSession, peer peerID: MCPeerID, didChange state: MCSessionState) {
        switch state {
        case .connected:
            let peer = SyncPeer(
                id: UUID(),
                name: peerID.displayName,
                transportType: .bluetooth,
                isConnected: true,
                lastSeen: Date()
            )
            peerMapping[peerID] = peer
            delegate?.transport(self, didDiscoverPeer: peer)
        case .notConnected:
            if let peer = peerMapping[peerID] {
                delegate?.transport(self, didLosePeer: peer)
                peerMapping.removeValue(forKey: peerID)
            }
        case .connecting:
            break
        @unknown default:
            break
        }
    }

    func session(_ session: MCSession, didReceive data: Data, fromPeer peerID: MCPeerID) {
        let changes = decodeChanges(data)
        delegate?.transport(self, didReceiveChanges: changes)
    }

    func session(_ session: MCSession, didReceive stream: InputStream, withName streamName: String, fromPeer peerID: MCPeerID) {}

    func session(_ session: MCSession, didStartReceivingResourceWithName resourceName: String, fromPeer peerID: MCPeerID, with progress: Progress) {}

    func session(_ session: MCSession, didFinishReceivingResourceWithName resourceName: String, fromPeer peerID: MCPeerID, at localURL: URL?, withError error: Error?) {}
}

extension BluetoothTransport: MCNearbyServiceAdvertiserDelegate {
    func advertiser(_ advertiser: MCNearbyServiceAdvertiser, didNotStartAdvertisingPeer error: Error) {
        print("Bluetooth advertiser failed: \(error)")
    }

    func advertiser(_ advertiser: MCNearbyServiceAdvertiser, didReceiveInvitationFromPeer peerID: MCPeerID, withContext context: Data?, invitationHandler: @escaping (Bool, MCSession?) -> Void) {
        invitationHandler(true, session)
    }
}

extension BluetoothTransport: MCNearbyServiceBrowserDelegate {
    func browser(_ browser: MCNearbyServiceBrowser, foundPeer peerID: MCPeerID, withDiscoveryInfo info: [String: String]?) {
        browser.invitePeer(peerID, to: session!, withContext: nil, timeout: 30)
    }

    func browser(_ browser: MCNearbyServiceBrowser, lostPeer peerID: MCPeerID) {
        if let peer = peerMapping[peerID] {
            delegate?.transport(self, didLosePeer: peer)
            peerMapping.removeValue(forKey: peerID)
        }
    }

    func browser(_ browser: MCNearbyServiceBrowser, didNotStartBrowsingForPeers error: Error) {
        print("Bluetooth browser failed: \(error)")
    }
}
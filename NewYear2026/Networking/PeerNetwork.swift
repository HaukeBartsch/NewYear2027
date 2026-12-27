//
//  PeerNetwork.swift
//  NewYear2026
//
//  Self-organising local networking with the Network framework
//  (NWListener / NWBrowser / NWConnection, available from iOS 12, so the
//  game also runs on older iPads).
//
//  Every device advertises a Bonjour service named after its peer ID and
//  browses for the others. The device with the smallest ID is the host: all
//  other devices open a TCP connection to it and exchange length-prefixed
//  Codable messages. When the host leaves, the next-smallest ID takes over
//  automatically, so players can join or leave at any moment.
//

import Foundation
import Network

/// A message on the wire, tagged with the sender's peer ID.
nonisolated struct Envelope: Codable, Sendable {
    let from: String
    let message: GameMessage
}

nonisolated enum NetworkEvent: Sendable {
    /// The set of peer IDs currently visible via Bonjour changed.
    case discovered(Set<String>)
    case connected(String)
    case disconnected(String)
    case received(GameMessage, from: String)
}

/// One TCP connection to another device with simple 4-byte length framing.
nonisolated final class PeerLink: @unchecked Sendable {
    let connection: NWConnection
    /// Known up-front for outgoing links, learned from the first message for incoming ones.
    var peerID: String?

    init(connection: NWConnection, peerID: String?) {
        self.connection = connection
        self.peerID = peerID
    }

    func send(_ payload: Data) {
        var length = UInt32(payload.count).bigEndian
        var frame = Data(bytes: &length, count: 4)
        frame.append(payload)
        connection.send(content: frame, completion: .contentProcessed { _ in })
    }

    /// Reads frames forever, calling `onFrame` for each and `onClose` once at the end.
    func receiveLoop(onFrame: @escaping @Sendable (Data) -> Void, onClose: @escaping @Sendable () -> Void) {
        connection.receive(minimumIncompleteLength: 4, maximumLength: 4) { header, _, isComplete, error in
            guard error == nil, let header, header.count == 4 else {
                if isComplete || error != nil { onClose() }
                return
            }
            let length = header.reduce(0) { ($0 << 8) | Int($1) }
            guard length > 0, length < 8_000_000 else { onClose(); return }
            self.connection.receive(minimumIncompleteLength: length, maximumLength: length) { body, _, _, error in
                guard error == nil, let body, body.count == length else { onClose(); return }
                onFrame(body)
                self.receiveLoop(onFrame: onFrame, onClose: onClose)
            }
        }
    }
}

nonisolated final class PeerNetwork: @unchecked Sendable {
    static let serviceType = "_woodland._tcp"

    /// Unique ID of this device for the lifetime of the app (also its Bonjour name).
    let localID: String
    let events: AsyncStream<NetworkEvent>

    private let continuation: AsyncStream<NetworkEvent>.Continuation
    private let queue = DispatchQueue(label: "woodland.network")
    private let lock = NSLock()
    private var running = false
    private var listener: NWListener?
    private var browser: NWBrowser?
    private var discovered: [String: NWEndpoint] = [:]
    private var links: [String: PeerLink] = [:]
    private var hostLink: PeerLink?

    init(playerName: String) {
        // The random prefix keeps IDs unique and gives a stable ordering for host election.
        localID = "\(UUID().uuidString.prefix(8))-\(playerName.prefix(24))"
        (events, continuation) = AsyncStream.makeStream(of: NetworkEvent.self)
    }

    /// The elected host: the smallest ID among this device and all visible peers.
    var hostID: String {
        lock.withLock { ([localID] + discovered.keys).min() ?? localID }
    }

    private static func parameters() -> NWParameters {
        let tcp = NWProtocolTCP.Options()
        // Keepalives detect devices that vanished without closing the connection.
        tcp.enableKeepalive = true
        tcp.keepaliveIdle = 2
        tcp.keepaliveInterval = 1
        tcp.keepaliveCount = 3
        tcp.noDelay = true
        let parameters = NWParameters(tls: nil, tcp: tcp)
        parameters.includePeerToPeer = true
        return parameters
    }

    // MARK: Lifecycle

    func start() {
        let shouldStart = lock.withLock {
            defer { running = true }
            return !running
        }
        guard shouldStart else { return }
        startListener()
        startBrowser()
    }

    /// Leaves the game: stops advertising, browsing and all connections.
    func stop() {
        let (oldListener, oldBrowser, oldLinks) = lock.withLock {
            running = false
            discovered.removeAll()
            defer {
                listener = nil
                browser = nil
                links.removeAll()
                hostLink = nil
            }
            return (listener, browser, Array(links.values) + [hostLink].compactMap { $0 })
        }
        oldListener?.cancel()
        oldBrowser?.cancel()
        oldLinks.forEach { $0.connection.cancel() }
        continuation.yield(.discovered([]))
    }

    private var isRunning: Bool { lock.withLock { running } }

    private func startListener() {
        guard isRunning, let listener = try? NWListener(using: PeerNetwork.parameters()) else { return }
        listener.service = NWListener.Service(name: localID, type: PeerNetwork.serviceType)
        listener.newConnectionHandler = { [weak self] connection in
            self?.accept(connection)
        }
        listener.stateUpdateHandler = { [weak self] state in
            if case .failed = state { self?.restartListener() }
        }
        lock.withLock { self.listener = listener }
        listener.start(queue: queue)
    }

    private func restartListener() {
        lock.withLock { listener }?.cancel()
        queue.asyncAfter(deadline: .now() + 2) { [weak self] in self?.startListener() }
    }

    private func startBrowser() {
        guard isRunning else { return }
        let browser = NWBrowser(for: .bonjour(type: PeerNetwork.serviceType, domain: nil), using: PeerNetwork.parameters())
        browser.browseResultsChangedHandler = { [weak self] results, _ in
            self?.updateDiscovered(results)
        }
        browser.stateUpdateHandler = { [weak self] state in
            if case .failed = state {
                self?.lock.withLock { self?.browser }?.cancel()
                self?.queue.asyncAfter(deadline: .now() + 2) { self?.startBrowser() }
            }
        }
        lock.withLock { self.browser = browser }
        browser.start(queue: queue)
    }

    private func updateDiscovered(_ results: Set<NWBrowser.Result>) {
        var found: [String: NWEndpoint] = [:]
        for result in results {
            if case let .service(name, _, _, _) = result.endpoint, name != localID {
                found[name] = result.endpoint
            }
        }
        lock.withLock { discovered = found }
        continuation.yield(.discovered(Set(found.keys)))
        maintainHostConnection()
    }

    // MARK: Connections

    /// Makes sure this device is connected to the current host (also called periodically).
    func maintainHostConnection() {
        let (endpoint, host, stale) = lock.withLock { () -> (NWEndpoint?, String, PeerLink?) in
            let host = ([localID] + discovered.keys).min() ?? localID
            guard running, host != localID else {
                // We are the host (or offline): no outgoing link needed.
                let old = hostLink
                hostLink = nil
                return (nil, host, old)
            }
            if let current = hostLink, current.peerID == host { return (nil, host, nil) }
            let old = hostLink
            hostLink = nil
            return (discovered[host], host, old)
        }
        stale?.connection.cancel()
        guard let endpoint else { return }

        let link = PeerLink(connection: NWConnection(to: endpoint, using: PeerNetwork.parameters()), peerID: host)
        lock.withLock { hostLink = link }
        link.connection.stateUpdateHandler = { [weak self, weak link] state in
            guard let self, let link else { return }
            switch state {
            case .ready:
                // Introduce ourselves so the host can map the connection to our ID.
                if let data = self.encode(.ping) { link.send(data) }
                self.register(link, id: host)
            case .failed, .cancelled:
                self.drop(link)
            default:
                break
            }
        }
        link.connection.start(queue: queue)
        startReceiving(on: link)
    }

    private func accept(_ connection: NWConnection) {
        let link = PeerLink(connection: connection, peerID: nil)
        connection.stateUpdateHandler = { [weak self, weak link] state in
            guard let self, let link else { return }
            if case .failed = state { self.drop(link) }
            if case .cancelled = state { self.drop(link) }
        }
        connection.start(queue: queue)
        startReceiving(on: link)
    }

    private func startReceiving(on link: PeerLink) {
        link.receiveLoop(onFrame: { [weak self, weak link] data in
            guard let self, let link,
                  let envelope = try? PropertyListDecoder().decode(Envelope.self, from: data) else { return }
            if link.peerID == nil {
                link.peerID = envelope.from
                self.register(link, id: envelope.from)
            }
            if !envelope.message.isPing {
                self.continuation.yield(.received(envelope.message, from: envelope.from))
            }
        }, onClose: { [weak self, weak link] in
            guard let self, let link else { return }
            link.connection.cancel()
            self.drop(link)
        })
    }

    private func register(_ link: PeerLink, id: String) {
        let replaced = lock.withLock {
            let old = links[id]
            links[id] = link
            return old
        }
        if let replaced, replaced !== link { replaced.connection.cancel() }
        continuation.yield(.connected(id))
    }

    private func drop(_ link: PeerLink) {
        let removedID: String? = lock.withLock {
            if hostLink === link { hostLink = nil }
            guard let id = link.peerID, links[id] === link else { return nil }
            links[id] = nil
            return id
        }
        if let removedID { continuation.yield(.disconnected(removedID)) }
    }

    // MARK: Sending

    private func encode(_ message: GameMessage) -> Data? {
        let encoder = PropertyListEncoder()
        encoder.outputFormat = .binary
        return try? encoder.encode(Envelope(from: localID, message: message))
    }

    /// Sends to all connected peers, or only to `peers` if given.
    func send(_ message: GameMessage, to peers: Set<String>? = nil) {
        guard let data = encode(message) else { return }
        let targets = lock.withLock { links.filter { peers?.contains($0.key) ?? true }.map(\.value) }
        for target in targets { target.send(data) }
    }
}

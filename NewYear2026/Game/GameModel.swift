//
//  GameModel.swift
//  NewYear2026
//
//  Ties networking, echo-location and the ecosystem together.
//
//  • Every device runs this model. The elected host (smallest peer ID) keeps
//    the roster, assigns aspects, runs the simulation and coordinates the
//    acoustic ranging rounds; it broadcasts a `WorldSnapshot` every second.
//  • Every other device renders the latest snapshot and keeps it, so it can
//    seamlessly continue the woods if the host leaves.
//

import CoreGraphics
import Foundation
import Observation
import simd

@Observable
final class GameModel {
    static let tickInterval = 0.25
    /// Physical table width (metres) that maps onto the full map width.
    static let tableWidthMeters = 0.8
    static let slotDuration = 0.55

    let playerName: String
    /// Pencil plates of every microscopic specimen the team has found.
    let album = FieldAlbum()
    @ObservationIgnored private let network: PeerNetwork
    @ObservationIgnored private let ranger = AcousticRanger()
    var localID: String { network.localID }

    // MARK: Shared state (rendered on every device)

    private(set) var terrain: Terrain?
    private(set) var field = EcoField()
    private(set) var players: [PlayerInfo] = []
    private(set) var animals: [AnimalState] = []
    private(set) var won = false
    private(set) var log: [String] = []
    /// Pre-rendered colour images of every stratum, refreshed with the field.
    private(set) var stratumImages: [Stratum: CGImage] = [:]
    private(set) var hostID: String
    private(set) var connectedPeers: Set<String> = []
    private(set) var isOnline = true

    // MARK: Local device settings

    private(set) var stratum: Stratum = .ground
    private(set) var manualPositioning: Bool
    private(set) var manualPosition: SIMD2<Float>?
    private(set) var echoReady = false
    private(set) var rangingStatus = "Starting echo-location…"

    // MARK: Host-only state

    @ObservationIgnored private var ecosystem: Ecosystem?
    @ObservationIgnored private var roster: [String: PlayerInfo] = [:]
    @ObservationIgnored private var solver = RangingSolver()
    @ObservationIgnored private var meterPositions: [String: SIMD2<Double>] = [:]
    @ObservationIgnored private var pendingRound: PendingRound?
    @ObservationIgnored private var nextRoundAt = Date()
    @ObservationIgnored private var roundCounter = 0
    @ObservationIgnored private var wasHost = false

    // MARK: Client-side state

    @ObservationIgnored private var lastSnapshot: WorldSnapshot?
    @ObservationIgnored private var tick = 0
    @ObservationIgnored private var started = false

    private struct PendingRound {
        var round: RangingRound
        var reports: [String: [String: Double]] = [:]
        var deadline: Date
    }

    var isHost: Bool { hostID == localID }
    var me: PlayerInfo? { players.first { $0.id == localID } }
    var myAspect: Aspect? { me?.aspect }
    var residentCount: Int { animals.filter(\.resident).count }

    init() {
        let names = ["Owl", "Fern", "Moss", "Acorn", "Birch", "Rowan", "Hazel", "Willow", "Lichen", "Beetle", "Moth", "Badger"]
        playerName = "\(names.randomElement() ?? "Ranger") \(Int.random(in: 10...99))"
        network = PeerNetwork(playerName: playerName)
        hostID = network.localID
        #if targetEnvironment(simulator)
        // Simulators have no usable speaker/microphone pair on a table.
        manualPositioning = true
        #else
        manualPositioning = false
        #endif
    }

    // MARK: Lifecycle

    func start() {
        guard !started else { return }
        started = true
        network.start()
        Task { [network] in
            for await event in network.events {
                self.handle(event)
            }
        }
        Task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(GameModel.tickInterval))
                self.runTick()
            }
        }
        if manualPositioning {
            manualPosition = Terrain.mapCenter
            rangingStatus = "Touch positioning – drag your marker."
        } else {
            Task { await startEcho() }
        }
    }

    /// Leave or re-join the shared woods.
    func toggleOnline() {
        if isOnline {
            network.stop()
            connectedPeers = []
            isOnline = false
        } else {
            isOnline = true
            network.start()
        }
    }

    private func startEcho() async {
        do {
            try await ranger.start()
            echoReady = true
            rangingStatus = "Echo-location ready – waiting for other devices."
        } catch {
            echoReady = false
            rangingStatus = "\(error.localizedDescription) Using touch positioning."
            setManualPositioning(true)
        }
        announce()
    }

    // MARK: Player actions

    func setManualPositioning(_ manual: Bool) {
        manualPositioning = manual
        if manual {
            manualPosition = manualPosition ?? me?.position ?? Terrain.mapCenter
            rangingStatus = "Touch positioning – drag your marker."
        } else if !echoReady {
            rangingStatus = "Starting echo-location…"
            Task { await startEcho() }
        } else {
            rangingStatus = "Echo-location ready."
        }
        announce()
    }

    func moveManually(to point: SIMD2<Float>) {
        guard manualPositioning else { return }
        manualPosition = Terrain.clampToMap(point)
        announce()
    }

    func selectStratum(_ newStratum: Stratum) {
        stratum = newStratum
        announce()
    }

    func requestAspect(_ aspect: Aspect) {
        if isHost {
            grant(aspect, to: localID)
            publishHostState()
        } else {
            network.send(.requestAspect(aspect), to: [hostID])
        }
    }

    func requestNewWoodland() {
        if isHost {
            newWoodland()
        } else {
            network.send(.requestNewWoodland, to: [hostID])
        }
    }

    /// Starts over for everyone at the table: a new woodland and an empty field album.
    func requestRestart() {
        if isHost {
            restart()
        } else {
            network.send(.requestRestart, to: [hostID])
        }
    }

    private func restart() {
        let now = Date()
        album.reset(since: now)
        network.send(.albumReset(since: now))
        newWoodland()
    }

    /// The Microbe Dive runs only on this device; its result is sent to the host,
    /// which applies it here and at several other places in the woods.
    func completeMicrobeDive(improvement: Double, discoveries: Int) {
        let strength = Float(min(1, max(0.2, 0.3 + improvement * 2 + Double(discoveries) * 0.05)))
        let extraSites = min(5, 2 + discoveries / 2)
        if isHost {
            applyMicrobeDive(from: localID, strength: strength, extraSites: extraSites)
            publishHostState()
        } else {
            network.send(.microbeDive(strength: strength, extraSites: extraSites), to: [hostID])
        }
    }

    /// A specimen was touched during a Microbe Dive: add its page and share it.
    func recordSpecimen(_ sketch: SpecimenSketch) {
        var sketch = sketch
        sketch.finder = playerName
        if album.merge([sketch]) { shareAlbum() }
    }

    /// Clients send their pages to the host; the host shares the merged album with everyone.
    private func shareAlbum(to peers: Set<String>? = nil) {
        guard !album.pages.isEmpty else { return }
        network.send(.albumPages(album.pages), to: isHost ? peers : [hostID])
    }

    private func applyMicrobeDive(from peer: String, strength: Float, extraSites: Int) {
        guard var ecosystem else { return }
        let origin = roster[peer]?.position ?? Terrain.mapCenter
        // Duplicate the effect at additional forest locations, spread across the map.
        let forestCells = (0..<Terrain.cellCount).filter { ecosystem.terrain.kinds[$0] == .forest }
        var sites = [origin]
        for _ in 0..<extraSites {
            guard let cell = forestCells.randomElement() else { break }
            sites.append(Terrain.center(of: cell))
        }
        ecosystem.applyMicrobeBoost(at: sites, strength: strength, by: roster[peer]?.name ?? "A player")
        self.ecosystem = ecosystem
    }

    /// Tells the host about this device's settings (or applies them directly when hosting).
    private func announce() {
        let hello = GameMessage.hello(name: playerName, stratum: stratum, manual: manualPositioning,
                                      echoReady: echoReady, position: manualPositioning ? manualPosition : nil)
        if isHost {
            receiveHello(hello, from: localID)
        } else {
            network.send(hello, to: [hostID])
        }
    }

    // MARK: Network events

    private func handle(_ event: NetworkEvent) {
        switch event {
        case .discovered:
            let newHost = network.hostID
            if newHost != hostID {
                hostID = newHost
                announce()
            }
        case .connected(let peer):
            connectedPeers.insert(peer)
            if peer == hostID {
                announce()
                shareAlbum()
            }
            if isHost, let ecosystem { network.send(.world(snapshot(of: ecosystem)), to: [peer]) }
            // A newcomer who missed a restart drops its old pages first.
            if isHost, let since = album.startedAt { network.send(.albumReset(since: since), to: [peer]) }
            if isHost { shareAlbum(to: [peer]) }
        case .disconnected(let peer):
            connectedPeers.remove(peer)
            if isHost {
                roster[peer] = nil
                meterPositions[peer] = nil
                solver.retain(only: Set(roster.keys))
            }
        case .received(let message, let peer):
            receive(message, from: peer)
        }
    }

    private func receive(_ message: GameMessage, from peer: String) {
        switch message {
        case .ping:
            break
        case .hello:
            if isHost { receiveHello(message, from: peer) }
        case .requestAspect(let aspect):
            if isHost { grant(aspect, to: peer) }
        case .requestNewWoodland:
            if isHost { newWoodland() }
        case .requestRestart:
            if isHost { restart() }
        case .albumReset(let since):
            if peer == hostID { album.reset(since: since) }
        case .microbeDive(let strength, let extraSites):
            if isHost { applyMicrobeDive(from: peer, strength: strength, extraSites: extraSites) }
        case .albumPages(let pages):
            // The host passes anything new on to the whole team.
            if album.merge(pages) && isHost { shareAlbum() }
        case .rangingRound(let round):
            if peer == hostID { participate(in: round) }
        case .rangingReport(let report):
            if isHost { receiveReport(report) }
        case .world(let snapshot):
            if !isHost && peer == hostID { apply(snapshot) }
        }
    }

    // MARK: Tick

    private func runTick() {
        tick += 1
        if tick % 12 == 0 { network.maintainHostConnection() }
        if isHost {
            if !wasHost { becomeHost() }
            hostTick()
        } else if wasHost {
            // Another device took over; keep rendering its snapshots.
            wasHost = false
            ecosystem = nil
            pendingRound = nil
        }
    }

    private func becomeHost() {
        wasHost = true
        if ecosystem == nil {
            if let snapshot = lastSnapshot, let restored = EcoField(quantized: snapshot.field) {
                // Continue the woods from the last known state.
                ecosystem = Ecosystem(terrain: Terrain(seed: snapshot.seed), field: restored, animals: snapshot.animals,
                                      elapsed: snapshot.elapsed, won: snapshot.won, log: snapshot.log)
                roster = Dictionary(uniqueKeysWithValues: snapshot.players.map { ($0.id, $0) })
            } else {
                ecosystem = Ecosystem(terrain: Terrain(seed: UInt64.random(in: 1...UInt64(UInt32.max))))
            }
        }
        announce()
        nextRoundAt = Date().addingTimeInterval(1)
    }

    private func newWoodland() {
        ecosystem = Ecosystem(terrain: Terrain(seed: UInt64.random(in: 1...UInt64(UInt32.max))))
        publishHostState()
        if let ecosystem { network.send(.world(snapshot(of: ecosystem))) }
    }

    private func hostTick() {
        guard var ecosystem else { return }
        syncRoster()
        assignAspects()
        updatePositions()
        let influences = roster.values.compactMap { player -> Influence? in
            guard let aspect = player.aspect, let position = player.position else { return nil }
            return Influence(aspect: aspect, stratum: player.stratum, position: position)
        }
        ecosystem.step(dt: Float(GameModel.tickInterval), influences: influences)
        self.ecosystem = ecosystem
        publishHostState()
        if tick % 4 == 0 { network.send(.world(snapshot(of: ecosystem))) }
        manageRanging()
    }

    private func publishHostState() {
        guard let ecosystem else { return }
        if terrain?.seed != ecosystem.terrain.seed { terrain = ecosystem.terrain }
        field = ecosystem.field
        animals = ecosystem.animals
        won = ecosystem.won
        log = ecosystem.log
        players = roster.values.sorted { $0.id < $1.id }
        refreshImages()
    }

    private func snapshot(of ecosystem: Ecosystem) -> WorldSnapshot {
        WorldSnapshot(seed: ecosystem.terrain.seed, elapsed: ecosystem.elapsed, players: roster.values.sorted { $0.id < $1.id },
                      field: ecosystem.field.quantized(), animals: ecosystem.animals, won: ecosystem.won, log: ecosystem.log)
    }

    private func apply(_ snapshot: WorldSnapshot) {
        lastSnapshot = snapshot
        if terrain?.seed != snapshot.seed { terrain = Terrain(seed: snapshot.seed) }
        if let decoded = EcoField(quantized: snapshot.field) { field = decoded }
        players = snapshot.players
        animals = snapshot.animals
        won = snapshot.won
        log = snapshot.log
        refreshImages()
    }

    private func refreshImages() {
        guard let terrain else { return }
        var images: [Stratum: CGImage] = [:]
        for stratum in Stratum.allCases {
            images[stratum] = StratumPalette.image(for: stratum, field: field, terrain: terrain)
        }
        stratumImages = images
    }

    // MARK: Roster (host)

    private func receiveHello(_ message: GameMessage, from peer: String) {
        guard case let .hello(name, stratum, manual, echoReady, position) = message else { return }
        var player = roster[peer] ?? PlayerInfo(id: peer, name: name, manual: manual)
        player.name = name
        player.stratum = stratum
        player.manual = manual
        player.echoReady = echoReady
        if manual {
            player.position = position ?? player.position
            player.locating = false
        }
        roster[peer] = player
    }

    private func syncRoster() {
        let present = connectedPeers.union([localID])
        roster = roster.filter { present.contains($0.key) }
        for peer in present where roster[peer] == nil {
            // Connected but no hello yet: show a placeholder until it arrives.
            let name = String(peer.split(separator: "-", maxSplits: 1).last ?? "Player")
            roster[peer] = PlayerInfo(id: peer, name: name, manual: true)
        }
    }

    private func assignAspects() {
        var used = Set<Aspect>()
        for id in roster.keys.sorted() {
            guard let aspect = roster[id]?.aspect else { continue }
            if used.contains(aspect) { roster[id]?.aspect = nil } else { used.insert(aspect) }
        }
        for id in roster.keys.sorted() where roster[id]?.aspect == nil {
            if let free = Aspect.allCases.first(where: { !used.contains($0) }) {
                roster[id]?.aspect = free
                used.insert(free)
            }
        }
    }

    /// Gives `aspect` to the player; whoever held it gets the requester's old aspect.
    private func grant(_ aspect: Aspect, to peer: String) {
        guard roster[peer] != nil else { return }
        let previous = roster[peer]?.aspect
        if let holder = roster.first(where: { $0.value.aspect == aspect && $0.key != peer })?.key {
            roster[holder]?.aspect = previous
        }
        roster[peer]?.aspect = aspect
    }

    private func updatePositions() {
        let ids = roster.keys.sorted()
        let echoIDs = ids.filter { roster[$0]?.manual == false && roster[$0]?.echoReady == true }
        let located = echoIDs.filter { meterPositions[$0] != nil }
        let centroid = located.isEmpty ? SIMD2<Double>.zero
            : located.reduce(SIMD2<Double>.zero) { $0 + meterPositions[$1]! } / Double(located.count)

        for (index, id) in ids.enumerated() {
            guard var player = roster[id] else { continue }
            // Placeholder spot on a ring around the centre.
            let angle = Float(index) / Float(max(ids.count, 1)) * 2 * .pi
            let placeholder = Terrain.mapCenter + SIMD2(cos(angle), sin(angle)) * 0.18

            if player.manual {
                player.position = player.position ?? placeholder
                player.locating = false
            } else if echoIDs.count == 1 && echoIDs.first == id {
                player.position = Terrain.mapCenter
                player.locating = false
            } else if let meters = meterPositions[id] {
                let offset = (meters - centroid) / GameModel.tableWidthMeters
                player.position = Terrain.clampToMap(Terrain.mapCenter + SIMD2<Float>(Float(offset.x), Float(offset.y)))
                player.locating = false
            } else {
                player.position = player.position ?? placeholder
                player.locating = true
            }
            roster[id] = player
        }
    }

    // MARK: Echo-location rounds (host side)

    private func manageRanging() {
        if let pending = pendingRound {
            if pending.reports.count >= pending.round.order.count || Date() > pending.deadline {
                finishRound(pending)
            }
            return
        }
        guard Date() >= nextRoundAt else { return }
        let order = roster.values.filter { !$0.manual && $0.echoReady }.map(\.id).sorted()
        guard order.count >= 2 else {
            nextRoundAt = Date().addingTimeInterval(2)
            if echoReady && !manualPositioning {
                rangingStatus = "Echo-location ready – place another device on the table."
            }
            return
        }
        roundCounter += 1
        let round = RangingRound(id: roundCounter, order: order, slotDuration: GameModel.slotDuration)
        pendingRound = PendingRound(round: round,
                                    deadline: Date().addingTimeInterval(Double(order.count) * round.slotDuration + 3))
        network.send(.rangingRound(round), to: Set(order))
        participate(in: round)
    }

    private func receiveReport(_ report: RangingReport) {
        guard pendingRound?.round.id == report.roundID else { return }
        pendingRound?.reports[report.reporter] = report.arrivals
    }

    private func finishRound(_ pending: PendingRound) {
        pendingRound = nil
        nextRoundAt = Date().addingTimeInterval(1)
        solver.ingest(reports: pending.reports)
        let ids = pending.round.order
        let distances = solver.distances.filter { ids.contains($0.key.a) && ids.contains($0.key.b) }
        guard !distances.isEmpty else { return }
        let solved = Trilateration.solve(ids: ids, distances: distances, previous: meterPositions)
        let measuredIDs = Set(distances.keys.flatMap { [$0.a, $0.b] })
        for (id, position) in solved where measuredIDs.contains(id) {
            // Smooth so the marker glides instead of jumping.
            meterPositions[id] = meterPositions[id].map { $0 * 0.4 + position * 0.6 } ?? position
        }
    }

    // MARK: Echo-location rounds (every device)

    /// Chirp in our slot, record everyone's chirps, and report arrival times to the host.
    private func participate(in round: RangingRound) {
        guard echoReady, !manualPositioning, ranger.isRunning,
              let slot = round.order.firstIndex(of: localID) else { return }
        let ranger = self.ranger
        let rate = ranger.inputSampleRate
        let startIndex = ranger.currentSampleIndex
        let localID = self.localID

        Task {
            try? await Task.sleep(for: .seconds(Double(slot) * round.slotDuration))
            ranger.emitChirp(descending: slot % 2 == 1)
            // Wait for the remaining slots plus the microphone tap latency.
            try? await Task.sleep(for: .seconds(Double(round.order.count - slot) * round.slotDuration + 0.5))

            let windows = round.order.enumerated().map { k, emitter in
                ChirpWindow(emitter: emitter,
                            start: startIndex + Int64((Double(k) * round.slotDuration - 0.08) * rate),
                            length: Int((round.slotDuration - 0.02) * rate),
                            descending: k % 2 == 1)
            }
            let arrivals = await Task.detached { ranger.detectArrivals(in: windows) }.value
            let report = RangingReport(roundID: round.id, reporter: localID, arrivals: arrivals)
            if self.isHost {
                self.receiveReport(report)
            } else {
                self.network.send(.rangingReport(report), to: [self.hostID])
            }
            let heard = arrivals.count
            if arrivals[localID] == nil {
                self.rangingStatus = "Can't hear my own chirp – turn the volume up."
            } else {
                self.rangingStatus = "Echo-location: heard \(heard) of \(round.order.count) devices."
            }
        }
    }

    // MARK: Hints

    /// Context-sensitive advice for the local player based on the woods around their device.
    func hints() -> [String] {
        guard let terrain, let me, let position = me.position else { return [] }
        let r = Ecosystem.influenceRadius
        func near(_ layer: Layer) -> Float { field.mean(layer, near: position, radius: r, terrain: terrain) }
        var tips: [String] = []
        if let aspect = me.aspect {
            tips.append("\(aspect.title) at \(me.stratum.title): \(me.stratum.effectSummary(of: aspect))")
        }
        if near(.rootHealth) < 0.4 {
            tips.append("Roots here are weak. Fungi, rich soil, moles and groundwater heal them – work the Root Zone or Deep Soil.")
        }
        if near(.moisture) > 0.85 { tips.append("Waterlogged! Moles drown and roots rot. Move Rain away or bring Sunlight.") }
        if near(.moisture) < 0.25 { tips.append("Too dry – moss and ferns struggle. Bring Rain or close the canopy.") }
        if near(.deadwood) > 0.4 && near(.bacteria) < 0.2 { tips.append("Logs pile up but need moisture for bacteria and fungi to decompose them.") }
        if near(.light) < 0.25 && near(.flowers) < 0.1 { tips.append("Deep shade: flowers and moths need Sunlight gaps.") }
        if near(.canopy) < 0.3 && terrain.kinds[Terrain.cell(at: position)] == .forest {
            tips.append("Thin canopy: healthy roots grow full treetops, which shelter lichen and spiders.")
        }
        return Array(tips.prefix(3))
    }
}

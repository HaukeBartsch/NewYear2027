//
//  MicrobeDiveView.swift
//  NewYear2026
//
//  Renders the Microbe Dive like a bright-field light microscope: a round,
//  vignetted field of view, translucent organisms with dark outlines, and
//  out-of-focus soil grains drifting above and below the focal plane.
//

import SwiftUI

struct MicrobeDiveView: View {
    /// Called when the player surfaces: improvement in water quality and number of discoveries.
    let onSurface: (Double, Int) -> Void
    /// Called with a field-album sketch the moment you touch a new specimen.
    let onDiscover: (SpecimenSketch) -> Void

    @State private var world: MicrobeWorld
    @State private var showCellGuide = false
    /// Underwater ambience, music and the sounds of nearby organisms.
    @State private var soundscape = MicrobeSoundscape()
    @AppStorage("microbeSoundMuted") private var soundMuted = false
    /// The journal group whose icons are shown, if any.
    @State private var openJournalGroup: SpeciesGroup?

    /// - Parameters:
    ///   - stratum: the woodland layer the dive takes place in.
    ///   - album: the field album's pages so far; they start out in the journal.
    ///   - playerName: the player diving, to tell their own earlier finds from a team mate's.
    init(stratum: Stratum, album: [SpecimenSketch] = [], playerName: String = "",
         onDiscover: @escaping (SpecimenSketch) -> Void = { _ in },
         onSurface: @escaping (Double, Int) -> Void) {
        self.onSurface = onSurface
        self.onDiscover = onDiscover
        _world = State(initialValue: MicrobeWorld(stratum: stratum, album: album, playerName: playerName))
    }

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                Color.black.ignoresSafeArea()
                // The world steps about 60 times a second; redrawing faster (ProMotion
                // displays run at 120 Hz) would only draw the same frame twice.
                TimelineView(.animation(minimumInterval: 1.0 / 60)) { timeline in
                    // Plain values for the shader closure, which must be Sendable.
                    let time = Float(timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 1000))
                    let cell = world.cellPosition
                    let rgb = world.waterRGB
                    let worldSize = Float(MicrobeWorld.size.width)
                    Canvas { context, size in
                        MicroscopeRenderer(world: world, size: size).draw(in: context)
                    }
                    // Microscope optics and textures (see Microscope.metal).
                    .visualEffect { content, geometry in
                        content.layerEffect(
                            ShaderLibrary.microscopeOptics(
                                .float2(geometry.size),
                                .float2(cell.x - geometry.size.width / 2, cell.y - geometry.size.height / 2),
                                .float(worldSize),
                                .color(Color(red: rgb.x, green: rgb.y, blue: rgb.z)),
                                .float(time)),
                            maxSampleOffset: CGSize(width: 6, height: 6))
                    }
                }
                .ignoresSafeArea()
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            world.steering = CGVector(dx: value.location.x - proxy.size.width / 2,
                                                      dy: value.location.y - proxy.size.height / 2)
                        }
                        .onEnded { _ in world.steering = nil }
                )
                .accessibilityLabel("Microscope view. Touch and hold to steer your bacterium towards your finger.")

                hud
            }
        }
        // The microscope HUD uses white text on dark panels; keep it dark even
        // though the woodland map around it uses the light paper scheme.
        .environment(\.colorScheme, .dark)
        .onChange(of: world.sketches.count) { old, new in
            for sketch in world.sketches[min(old, new)..<new] { onDiscover(sketch) }
            // Show the new find in its group of the journal.
            if let id = world.sketches.last?.discoveryID, new > old, let species = Species.named(id) {
                withAnimation(.snappy) { openJournalGroup = species.group }
            }
        }
        .task {
            soundscape.start()
            soundscape.setMuted(soundMuted)
            // A monotonic clock: the wall clock (Date) can jump backwards when
            // the device syncs its time, which would make the step negative.
            let clock = ContinuousClock()
            var last = clock.now
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(16))
                let now = clock.now
                let elapsed = now - last
                world.step(dt: Double(elapsed.components.seconds) + Double(elapsed.components.attoseconds) * 1e-18)
                soundscape.post(world.takeSoundEvents(), ambience: world.ambience)
                last = now
            }
            soundscape.stop()
        }
        .onChange(of: soundMuted) { _, muted in soundscape.setMuted(muted) }
    }

    private var hud: some View {
        VStack {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 8) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Microbe Dive · 1000×").font(.headline)
                        Text("\(world.stratum.title) · \(world.stratum.dropName)")
                            .font(.caption.bold())
                            .foregroundStyle(Color(red: world.stratum.cleanWaterRGB.x, green: world.stratum.cleanWaterRGB.y,
                                                   blue: world.stratum.cleanWaterRGB.z))
                        Meter(label: "Energy", value: world.energy, color: .yellow)
                        Meter(label: "Cell health", value: world.health, color: .green)
                        // What your cell is doing right now, in words.
                        Text(world.cellActivity)
                            .font(.caption2)
                            .foregroundStyle(.white.opacity(0.85))
                            .fixedSize(horizontal: false, vertical: true)
                        Button {
                            withAnimation(.snappy) { showCellGuide.toggle() }
                        } label: {
                            Label(showCellGuide ? "Hide cell guide" : "Inside your cell", systemImage: "info.circle")
                                .font(.caption.bold())
                        }
                        .buttonStyle(.plain)
                    }
                    .frame(width: 230, alignment: .leading)
                    .padding(10)
                    .panel()
                    if showCellGuide {
                        CellGuide { withAnimation(.snappy) { showCellGuide = false } }
                            .transition(.opacity.combined(with: .move(edge: .top)))
                    }
                }
                Spacer()
                VStack(alignment: .leading, spacing: 4) {
                    Text("Water quality \(Int(world.waterQuality * 100))%").font(.headline)
                    Meter(label: "Poison", value: world.toxicity, color: .red)
                    Meter(label: "Nutrients", value: world.nutrients, color: .cyan)
                    Text("Filtered: \(world.poisonsFiltered) · Journal: \(world.journal.count)/\(Species.catalog.count)")
                        .font(.caption2)
                    MilestoneTrack(quality: world.waterQuality, reached: world.milestonesReached, next: world.nextMilestone)
                }
                .frame(width: 210)
                .padding(10)
                .panel()
            }
            if let message = world.message {
                Text(message)
                    .font(.callout.weight(.medium))
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .panel(cornerRadius: 20)
                    .transition(.opacity)
            }
            if let milestone = world.latestMilestone {
                MilestoneBanner(milestone: milestone)
                    .transition(.scale.combined(with: .opacity))
            }
            Spacer()
            if let discovery = world.latestDiscovery {
                DiscoveryCard(discovery: discovery, news: world.latestNews) { world.dismissDiscovery() }
            }
            HStack(spacing: 12) {
                journal
                Spacer()
                Button {
                    soundMuted.toggle()
                } label: {
                    Image(systemName: soundMuted ? "speaker.slash.fill" : "speaker.wave.2.fill")
                        .frame(width: 24)
                }
                .buttonStyle(.bordered)
                .accessibilityLabel(soundMuted ? "Turn sound on" : "Turn sound off")
                Button {
                    world.releaseNutrients()
                } label: {
                    Label("Release nutrients", systemImage: "sparkles")
                }
                .buttonStyle(.borderedProminent)
                .tint(.cyan)
                Button {
                    onSurface(world.waterQuality - world.startQuality, world.discovered.count)
                } label: {
                    Label("Surface", systemImage: "arrow.up.circle.fill")
                }
                .buttonStyle(.borderedProminent)
                .tint(.green)
            }
        }
        .padding()
        .foregroundStyle(.white)
        .animation(.spring(duration: 0.4), value: world.latestMilestone)
    }

    /// The journal, by group: one chip per group with how many of its species
    /// were found; tapping a chip opens the group's icons above the chips.
    private var journal: some View {
        VStack(alignment: .leading, spacing: 4) {
            if let open = Species.byGroup.first(where: { $0.group == openJournalGroup }) {
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(spacing: 6) {
                        ForEach(open.species) { species in
                            let found = world.journal.contains(species)
                            Text(found ? species.icon : "?")
                                .font(.title3)
                                .frame(width: 34, height: 34)
                                .background(.white.opacity(found ? 0.25 : 0.08), in: .circle)
                                .accessibilityLabel(found ? species.title : "Undiscovered")
                        }
                    }
                    .padding(.horizontal, 8)
                }
                .frame(height: 42)
                .transition(.opacity.combined(with: .move(edge: .bottom)))
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(Species.byGroup, id: \.group) { entry in
                        let found = entry.species.count { world.journal.contains($0) }
                        let isOpen = entry.group == openJournalGroup
                        Button {
                            withAnimation(.snappy) { openJournalGroup = isOpen ? nil : entry.group }
                        } label: {
                            HStack(spacing: 4) {
                                Text(entry.group.icon)
                                Text("\(found)/\(entry.species.count)")
                                    .font(.caption.monospacedDigit())
                            }
                            .padding(.horizontal, 10)
                            .frame(height: 34)
                            .background(.white.opacity(isOpen ? 0.35 : (found > 0 ? 0.2 : 0.08)), in: .capsule)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("\(entry.group.title): \(found) of \(entry.species.count) found")
                        .accessibilityAddTraits(isOpen ? .isSelected : [])
                    }
                }
                .padding(.horizontal, 8)
            }
        }
        .padding(.vertical, 8)
        .frame(maxWidth: 560)
        .panel(cornerRadius: 24)
    }
}

private struct Meter: View {
    let label: String
    let value: Double
    let color: Color

    var body: some View {
        HStack(spacing: 6) {
            Text(label).font(.caption2).frame(width: 64, alignment: .leading)
            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule().fill(.white.opacity(0.2))
                    Capsule().fill(color).frame(width: proxy.size.width * CGFloat(min(max(value, 0), 1)))
                }
            }
            .frame(height: 7)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(label) \(Int(value * 100)) percent")
    }
}

/// Water quality bar with a tick for each cleaning milestone.
private struct MilestoneTrack: View {
    let quality: Double
    let reached: Set<WaterMilestone>
    let next: WaterMilestone?

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            GeometryReader { proxy in
                let w = proxy.size.width
                ZStack(alignment: .leading) {
                    Capsule().fill(.white.opacity(0.2)).frame(height: 5)
                    Capsule().fill(.mint).frame(width: w * CGFloat(min(max(quality, 0), 1)), height: 5)
                    ForEach(WaterMilestone.allCases) { milestone in
                        let done = reached.contains(milestone)
                        Image(systemName: milestone.symbol)
                            .font(.system(size: 8, weight: .bold))
                            .frame(width: 14, height: 14)
                            .background(done ? Color.mint : Color.black.opacity(0.6), in: .circle)
                            .overlay(Circle().stroke(.white.opacity(done ? 0.9 : 0.4), lineWidth: 1))
                            .position(x: w * CGFloat(milestone.threshold), y: 7)
                    }
                }
            }
            .frame(height: 14)
            Text(next.map { "Next: \($0.title) at \(Int($0.threshold * 100))%" } ?? "All milestones reached!")
                .font(.caption2)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Water milestones: \(reached.count) of \(WaterMilestone.allCases.count) reached")
    }
}

/// Celebration shown when a cleaning milestone is reached.
private struct MilestoneBanner: View {
    let milestone: WaterMilestone

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: milestone.symbol)
                .font(.title)
                .foregroundStyle(.mint)
            VStack(alignment: .leading, spacing: 4) {
                Text("Milestone \(milestone.rawValue + 1)/\(WaterMilestone.allCases.count): \(milestone.title)")
                    .font(.headline)
                Text(milestone.detail).font(.callout)
            }
        }
        .padding(14)
        .frame(maxWidth: 480)
        .panel(cornerRadius: 18)
    }
}

/// Labels for the parts of the player's bacterium.
private struct CellGuide: View {
    let onClose: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack {
                Text("Inside your bacterium").font(.headline)
                Spacer()
                Button(action: onClose) { Image(systemName: "xmark.circle.fill") }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Close")
            }
            Text("Bacteria have no nucleus and no mitochondria. Their DNA floats freely, and respiration happens in the cell membrane. Look at the larger plankton to see real nuclei (purple) and mitochondria (orange).")
                .font(.caption)
                .fixedSize(horizontal: false, vertical: true)
            part(Color(red: 0.45, green: 0.55, blue: 0.28), "Cell wall", "A mesh of sugar chains that holds the cell's shape.")
            part(Color(red: 0.95, green: 0.85, blue: 0.30), "Cell membrane", "Lets food in and pumps waste out. Its respiration proteins glow while they make ATP.")
            part(Color(red: 0.35, green: 0.35, blue: 0.80), "Nucleoid", "One long loop of DNA, tangled up in the middle of the cell.")
            part(Color(red: 0.55, green: 0.40, blue: 0.85), "Plasmids", "Small extra rings of DNA. They can carry genes for breaking down poison.")
            part(Color(red: 0.45, green: 0.30, blue: 0.50), "Ribosomes", "Tiny machines that build proteins.")
            part(Color(red: 0.90, green: 0.62, blue: 0.20), "Storage granules", "Your energy reserve: the more energy you have, the more granules you carry.")
            part(.red, "Flagellar motor", "Spins the flagellum, driven by protons flowing back into the cell.")
            Divider()
            Text("Eating: enzymes digest detritus outside the cell → sugar comes in → glycolysis (+2 ATP) → respiration in the membrane (+≈30 ATP).")
                .font(.caption2)
                .fixedSize(horizontal: false, vertical: true)
            Text("Swimming: at your size water feels as thick as honey. Nothing coasts – stop swimming and you stop at once – and Brownian motion slowly knocks you off course unless you keep steering.")
                .font(.caption2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(14)
        .frame(width: 330)
        .panel(cornerRadius: 18)
    }

    private func part(_ color: Color, _ name: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Circle().fill(color).frame(width: 10, height: 10).padding(.top, 3)
            Text("\(Text(name).bold()) – \(text)")
                .font(.caption2)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

private struct DiscoveryCard: View {
    let discovery: Species
    let news: DiscoveryNews
    let onClose: () -> Void

    private var headline: String {
        switch news {
        case .new: "New in your journal: \(discovery.title)"
        case .seenAgain: "Seen again: \(discovery.title)"
        case .alsoFound: "Also found by you: \(discovery.title)"
        }
    }

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "book.closed.fill").font(.title2)
            VStack(alignment: .leading, spacing: 4) {
                Text(headline).font(.headline)
                if case .alsoFound(let firstFinder) = news {
                    Text("First found by \(firstFinder)").font(.caption).foregroundStyle(.secondary)
                }
                if let shell = discovery.shell {
                    Text(shell).font(.caption.bold()).foregroundStyle(.mint)
                }
                Text(discovery.fact).font(.callout)
            }
            Button(action: onClose) {
                Image(systemName: "xmark.circle.fill").font(.title2)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Close")
        }
        .padding(14)
        .frame(maxWidth: 520)
        .panel(cornerRadius: 18)
    }
}

/// Draws one frame of the microscope view.
struct MicroscopeRenderer {
    let world: MicrobeWorld
    let size: CGSize

    /// Screen position of a world point, using its nearest image on the torus
    /// (the camera follows the cell).
    func screen(_ p: CGPoint) -> CGPoint {
        let d = MicrobeWorld.delta(from: world.cellPosition, to: p)
        return CGPoint(x: d.dx + size.width / 2, y: d.dy + size.height / 2)
    }

    /// Lattice for an out-of-focus plane that repeats exactly once per world
    /// period (scaled by parallax), so wrapping around the torus is seamless.
    private func periodicLattice(parallax: CGFloat, spacing: CGFloat) -> (spacing: CGFloat, period: Int) {
        let periodLength = MicrobeWorld.size.width * parallax
        let period = max(1, Int((periodLength / spacing).rounded()))
        return (periodLength / CGFloat(period), period)
    }

    private func mod(_ a: Int, _ n: Int) -> Int { ((a % n) + n) % n }

    func visible(_ p: CGPoint, margin: CGFloat = 60) -> Bool {
        p.x > -margin && p.y > -margin && p.x < size.width + margin && p.y < size.height + margin
    }

    // MARK: Soft-body mechanics

    /// Water bear's travelling squash wave, in the body's own frame. Segments are
    /// pushed along by a small displacement wave; where it compresses the body
    /// it widens by the same factor, so the area (volume) stays the same.
    /// `tun` (0…1) pulls head and hind end in and shortens the body into a barrel.
    static func tardigradeSquash(radius r: CGFloat, time: Double, phase: Double, tun: Double = 0) -> (CGPoint) -> CGPoint {
        let gait = time * 1.6 + phase
        let amplitude = 0.035 * (1 - tun), k = Double.pi
        let rr = max(r, 0.001)
        return { q in
            let wave = k * Double(q.x / rr) - gait
            let stretch = 1 + amplitude * k * cos(wave)
            var x = q.x / rr + CGFloat(amplitude * sin(wave))
            var y = q.y / CGFloat(stretch)
            if tun > 0 {
                // Ends drawn in smoothly (tanh), corners rounded off into a barrel.
                let t = CGFloat(tun)
                let barrel = 0.5 * CGFloat(tanh(Double(x) / 0.5))
                x = x + (barrel - x) * t
                let round = sqrt(max(0.1, 1 - pow(abs(x) / 0.56, 4)))
                y *= (1 + 0.15 * t) * (1 + (round - 1) * t)
            }
            return CGPoint(x: x * rr, y: y)
        }
    }

    /// Nematode centre line from tail (index 0) to head: a travelling wave,
    /// rescaled so the worm keeps a constant length of 2r however it bends.
    static func nematodeSpine(radius r: CGFloat, time: Double, phase: Double, segments n: Int) -> [CGPoint] {
        var points = (0...n).map { k -> CGPoint in
            let u = CGFloat(k) / CGFloat(n)
            let y = CGFloat(sin(Double(u) * 9 - time * 4 + phase)) * r * 0.12 * (0.4 + 0.6 * (1 - u))
            return CGPoint(x: -r + 2 * r * u, y: y)
        }
        for _ in 0..<2 {
            let length = zip(points, points.dropFirst()).reduce(CGFloat(0)) { $0 + hypot($1.1.x - $1.0.x, $1.1.y - $1.0.y) }
            let shrink = 2 * r / max(length, 0.001)
            points = points.map { CGPoint(x: $0.x * shrink, y: $0.y) }
        }
        return points
    }

    /// Width factors along a nematode spine: fatter at bends, thinner where it
    /// is straight, averaging 1 so the body's volume is unchanged.
    static func nematodeBulge(_ spine: [CGPoint]) -> [CGFloat] {
        let n = spine.count - 1
        let raw = (0...n).map { k -> CGFloat in
            let a = spine[max(0, k - 1)], b = spine[k], c = spine[min(n, k + 1)]
            let turn1 = atan2(b.y - a.y, b.x - a.x), turn2 = atan2(c.y - b.y, c.x - b.x)
            return 1 + 3 * abs(turn2 - turn1)
        }
        let mean = raw.reduce(0, +) / CGFloat(raw.count)
        return raw.map { $0 / mean }
    }

    /// One specimen for the field album, drawn at `particle.position`.
    func drawSpecimen(_ particle: Particle, in context: GraphicsContext, time: Double) {
        drawParticle(particle, at: particle.position, in: context, time: time)
    }

    /// An amoeba for the field album, drawn at `amoeba.position`.
    func drawSpecimen(_ amoeba: Amoeba, in context: GraphicsContext, time: Double) {
        drawAmoeba(amoeba, at: amoeba.position, in: context, time: time)
    }

    /// Every organism side by side, plus your cell enlarged – for previews.
    func drawGallery(in context: GraphicsContext, time: Double) {
        context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Color(red: 0.90, green: 0.90, blue: 0.84)))
        let kinds = Species.creatures.map(ParticleKind.organism) + [.flagellate, .ciliate, .coccus]
            + MicrobeWorld.foodGrains.map(ParticleKind.organism)
        let columns = 6
        let rows = (kinds.count + columns - 1) / columns
        // Leave room at the bottom for the enlarged cell.
        let cellW = size.width / CGFloat(columns), cellH = size.height / (CGFloat(rows) + 1.6)
        for (i, kind) in kinds.enumerated() {
            let center = CGPoint(x: cellW * (CGFloat(i % columns) + 0.5), y: cellH * (CGFloat(i / columns) + 0.5))
            let stalked = kind.isAnchored
            let radius: CGFloat = switch kind {
            case .ciliate: 40
            case .coccus: 8
            case .organism(let species) where species.isCreature: species.radius
            default: 18
            }
            var particle = Particle(kind: kind, position: center, radius: radius, phase: stalked ? -.pi / 2 : 0.3)
            particle.meals = 2
            particle.digest = 4
            if stalked { particle.position.y += 90 }
            drawParticle(particle, at: particle.position, in: context, time: time)
            let label = kind.species?.id ?? "\(kind)"
            context.draw(Text(label).font(.caption), at: CGPoint(x: center.x, y: center.y + cellH * 0.45))
        }
        var cellContext = context
        let c = CGPoint(x: size.width / 2, y: size.height - cellH * 0.6)
        cellContext.translateBy(x: c.x, y: c.y)
        cellContext.scaleBy(x: 3, y: 3)
        cellContext.translateBy(x: -size.width / 2, y: -size.height / 2)
        drawCell(in: cellContext, time: time)
    }

    func draw(in context: GraphicsContext) {
        let t = world.time
        let rect = CGRect(origin: .zero, size: size)

        // Water: clear and slightly green when healthy, murky amber when poisoned.
        let rgb = world.waterRGB
        let water = Color(red: rgb.x, green: rgb.y, blue: rgb.z)
        context.fill(Path(rect), with: .color(water))

        // Out-of-focus soil grains below the focal plane (slower parallax, blurred).
        drawGrains(in: context, parallax: 0.55, salt: 1, color: Color(red: 0.55, green: 0.48, blue: 0.36).opacity(0.35),
                   scale: 1.6, blur: 10)
        // Small, out-of-focus creatures deeper in the water film.
        drawPlaneCreatures(in: context, parallax: 0.55, salt: 3, scale: 0.5, blur: 2.2, opacity: 0.75, time: t)

        drawFocalDebris(in: context, time: t)
        drawMats(in: context, time: t)
        drawBurrows(in: context)
        // Litter and droppings lie underneath everything that lives on them.
        for particle in world.particles where particle.kind == .litter || particle.kind == .pellet {
            let p = screen(particle.position)
            guard visible(p, margin: particle.radius * 1.3 + 20) else { continue }
            drawParticle(particle, at: p, in: context, time: t)
        }
        drawHyphae(in: context)
        for amoeba in world.amoebas {
            let p = screen(amoeba.position)
            guard visible(p, margin: amoeba.radius * 1.6) else { continue }
            drawAmoeba(amoeba, at: p, in: context, time: t)
        }
        for particle in world.particles where particle.kind != .litter && particle.kind != .pellet {
            let p = screen(particle.position)
            // Large organisms (and Vorticella's bell on its stalk) reach far from their centre.
            guard visible(p, margin: particle.kind.isHaeckel ? particle.radius * 5 + 60 : 60) else { continue }
            drawParticle(particle, at: p, in: context, time: t)
        }
        drawCell(in: context, time: t)

        // Debris above the focal plane: faster parallax, heavily blurred.
        drawGrains(in: context, parallax: 1.5, salt: 2, color: Color(red: 0.35, green: 0.30, blue: 0.22).opacity(0.25),
                   scale: 2.2, blur: 16)
        // Large, strongly blurred creatures drifting just above the focal plane.
        drawPlaneCreatures(in: context, parallax: 1.5, salt: 4, scale: 2.2, blur: 6, opacity: 0.55, time: t)

        // Round field of view with a soft vignette, like looking down an eyepiece.
        let radius = min(size.width, size.height) * 0.62
        let center = CGPoint(x: size.width / 2, y: size.height / 2)
        context.fill(Path(rect), with: .radialGradient(Gradient(stops: [
            .init(color: .clear, location: 0.0),
            .init(color: .clear, location: 0.72),
            .init(color: .black.opacity(0.55), location: 0.92),
            .init(color: .black, location: 1.0),
        ]), center: center, startRadius: 0, endRadius: radius))
        var outside = Path(rect)
        outside.addEllipse(in: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2))
        context.fill(outside, with: .color(.black), style: FillStyle(eoFill: true))

        // Scale bar.
        let bar = CGRect(x: center.x - 30, y: center.y + radius * 0.78, width: 60, height: 3)
        context.fill(Path(bar), with: .color(.black.opacity(0.6)))
        context.draw(Text("10 µm").font(.caption2).foregroundStyle(.black.opacity(0.7)), at: CGPoint(x: bar.midX, y: bar.minY - 8))
    }

    /// Out-of-focus soil grains. Each is drawn with a soft radial-gradient edge
    /// as wide as a Gaussian blur of radius `blur`, which looks the same as
    /// blurring the whole plane but needs no full-screen offscreen pass.
    private func drawGrains(in context: GraphicsContext, parallax: CGFloat, salt: Int, color: Color, scale: CGFloat,
                            blur: CGFloat) {
        // A fixed lattice of grains in world space, jittered deterministically.
        let (spacing, period) = periodicLattice(parallax: parallax, spacing: 260)
        let o = CGPoint(x: world.cellPosition.x * parallax, y: world.cellPosition.y * parallax)
        let startX = Int(floor((o.x - size.width) / spacing)) - 1, endX = Int(floor((o.x + size.width) / spacing)) + 1
        let startY = Int(floor((o.y - size.height) / spacing)) - 1, endY = Int(floor((o.y + size.height) / spacing)) + 1
        for gx in startX...endX {
            for gy in startY...endY {
                // Hash the lattice index modulo the period so the plane tiles the torus.
                let hx = mod(gx, period), hy = mod(gy, period)
                let h = cellHash(hx * 977 + hy, salt)
                guard h < 0.55 else { continue }
                let wx = CGFloat(gx) * spacing + CGFloat(cellHash(hx, hy + salt)) * spacing
                let wy = CGFloat(gy) * spacing + CGFloat(cellHash(hy, hx + salt * 7)) * spacing
                let p = CGPoint(x: wx - o.x + size.width / 2, y: wy - o.y + size.height / 2)
                let r = CGFloat(40 + 60 * h) * scale
                // A Gaussian blur softens an edge over about ±1.5 × its radius.
                let edge = blur * 1.5, outer = r + edge
                guard visible(p, margin: outer) else { continue }
                var grain = context
                grain.translateBy(x: p.x, y: p.y)
                grain.scaleBy(x: 1, y: 0.8)
                grain.fill(Path(ellipseIn: CGRect(x: -outer, y: -outer, width: outer * 2, height: outer * 2)),
                           with: .radialGradient(Gradient(stops: [
                               .init(color: color, location: 0),
                               .init(color: color, location: (r - edge) / outer),
                               .init(color: color.opacity(0.5), location: r / outer),
                               .init(color: color.opacity(0), location: 1),
                           ]), center: .zero, startRadius: 0, endRadius: outer))
            }
        }
    }

    /// Haeckel-style creatures on an out-of-focus plane above (parallax > 1,
    /// larger) or below (parallax < 1, smaller) the focal plane. They sit on a
    /// fixed, jittered lattice in plane space and drift gently.
    private func drawPlaneCreatures(in context: GraphicsContext, parallax: CGFloat, salt: Int, scale: CGFloat,
                                    blur: CGFloat, opacity: Double, time: Double) {
        let (spacing, period) = periodicLattice(parallax: parallax, spacing: 340 * max(scale * 0.8, 1))
        let o = CGPoint(x: world.cellPosition.x * parallax, y: world.cellPosition.y * parallax)
        let startX = Int(floor((o.x - size.width) / spacing)) - 1, endX = Int(floor((o.x + size.width) / spacing)) + 1
        let startY = Int(floor((o.y - size.height) / spacing)) - 1, endY = Int(floor((o.y + size.height) / spacing)) + 1
        // Only creatures that live in this layer of the woods.
        let planeKinds = Species.creatures.filter { $0.abundance(world.stratum) > 0 }
        context.drawLayer { layer in
            layer.addFilter(.blur(radius: blur))
            layer.opacity = opacity
            // Composite the whole plane first so the blur is applied once.
            layer.drawLayer { plane in
                for gx in startX...endX {
                    for gy in startY...endY {
                        let hx = mod(gx, period), hy = mod(gy, period)
                        let h = cellHash(hx * 613 + hy, salt)
                        guard h < 0.6 else { continue }
                        let kinds = planeKinds
                        let kind = kinds[Int(cellHash(hy * 389 + hx, salt + 9) * Double(kinds.count)) % kinds.count]
                        let drift = CGPoint(x: sin(time * 0.08 + h * 40) * 30, y: cos(time * 0.07 + h * 23) * 30)
                        let wx = (CGFloat(gx) + CGFloat(cellHash(hx, hy + salt))) * spacing + drift.x
                        let wy = (CGFloat(gy) + CGFloat(cellHash(hy, hx + salt * 7))) * spacing + drift.y
                        let p = CGPoint(x: wx - o.x + size.width / 2, y: wy - o.y + size.height / 2)
                        let r = kind.radius * scale
                        guard visible(p, margin: r * 2.5) else { continue }
                        let creature = Particle(kind: .organism(kind), position: p, radius: r, phase: h * 2 * .pi)
                        drawHaeckel(creature, plan: kind.bodyPlan, at: p, in: plane, time: time)
                    }
                }
            }
        }
    }

    /// Microbial mats: a slime halo, then the stacked layers (green
    /// cyanobacteria, purple sulfur bacteria, a dark oxygen-free core), with
    /// gliding cyanobacterial threads and oxygen bubbles swelling on top.
    private func drawMats(in context: GraphicsContext, time: Double) {
        for mat in world.mats {
            let c = screen(mat.center)
            guard visible(c, margin: mat.radius * 1.4) else { continue }

            /// A smooth lobed outline, `scale` times the mat's edge.
            func outline(scale: CGFloat, salt: Double) -> Path {
                let n = 40
                let points = (0..<n).map { k -> CGPoint in
                    let a = Double(k) / Double(n) * 2 * .pi
                    let r = mat.edge(a, salt: salt) * scale
                    return CGPoint(x: c.x + cos(a) * r, y: c.y + sin(a) * r)
                }
                return Path { path in
                    func mid(_ a: CGPoint, _ b: CGPoint) -> CGPoint { CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2) }
                    path.move(to: mid(points[n - 1], points[0]))
                    for k in 0..<n { path.addQuadCurve(to: mid(points[k], points[(k + 1) % n]), control: points[k]) }
                    path.closeSubpath()
                }
            }

            // Slime (EPS) halo, then the layers from the top down, each a little smaller.
            let slime = outline(scale: 1.12, salt: 0.7)
            context.fill(slime, with: .color(Color(red: 0.86, green: 0.84, blue: 0.62).opacity(0.28)))
            context.stroke(slime, with: .color(Color(red: 0.55, green: 0.52, blue: 0.35).opacity(0.25)), lineWidth: 1)
            let green = outline(scale: 1, salt: 0)
            context.fill(green, with: .color(Color(red: 0.36, green: 0.56, blue: 0.30).opacity(0.42)))
            context.stroke(green, with: .color(Color(red: 0.18, green: 0.32, blue: 0.16).opacity(0.45)), lineWidth: 1.4)
            let purple = outline(scale: 0.7, salt: 1.9)
            context.fill(purple, with: .color(Color(red: 0.66, green: 0.30, blue: 0.72).opacity(0.5)))
            context.stroke(purple, with: .color(Color(red: 0.36, green: 0.14, blue: 0.40).opacity(0.35)), lineWidth: 1)
            context.fill(outline(scale: 0.42, salt: 3.3), with: .color(Color(red: 0.16, green: 0.14, blue: 0.16).opacity(0.45)))

            // Gliding threads of cyanobacteria, cells shown as a dashed core.
            var threads = Path()
            for f in mat.filaments {
                let r = mat.edge(f.angle) * CGFloat(f.distance)
                let base = CGPoint(x: c.x + cos(f.angle) * r, y: c.y + sin(f.angle) * r)
                // Threads lie roughly along the mat, slowly gliding back and forth.
                let along = f.angle + .pi / 2 + sin(f.phase) * 0.9
                let glide = CGFloat(sin(time * 0.25 + f.phase)) * 8
                let dx = CGFloat(cos(along)), dy = CGFloat(sin(along))
                let start = CGPoint(x: base.x + dx * (glide - f.length / 2), y: base.y + dy * (glide - f.length / 2))
                let end = CGPoint(x: base.x + dx * (glide + f.length / 2), y: base.y + dy * (glide + f.length / 2))
                let bend = CGFloat(sin(time * 0.6 + f.phase * 3)) * 6
                threads.move(to: start)
                threads.addQuadCurve(to: end, control: CGPoint(x: base.x + dx * glide - dy * bend,
                                                               y: base.y + dy * glide + dx * bend))
            }
            context.stroke(threads, with: .color(Color(red: 0.16, green: 0.34, blue: 0.18).opacity(0.75)),
                           style: StrokeStyle(lineWidth: 3.4, lineCap: .round))
            context.stroke(threads, with: .color(Color(red: 0.52, green: 0.76, blue: 0.42).opacity(0.85)),
                           style: StrokeStyle(lineWidth: 1.8, lineCap: .butt, dash: [3.2, 1.1]))

            // Oxygen bubbles from photosynthesis: they swell, then let go.
            for k in 0..<7 {
                let h = cellHash(k, Int(mat.seed * 1000))
                let a = h * 2 * .pi
                let r = mat.edge(a) * CGFloat(0.25 + 0.6 * cellHash(k + 31, Int(mat.seed * 1000)))
                let cycle = (time / 7 + h * 5).truncatingRemainder(dividingBy: 1)
                let size = CGFloat(2 + 7 * cycle)
                let p = CGPoint(x: c.x + cos(a) * r, y: c.y + sin(a) * r)
                let bubble = Path(ellipseIn: CGRect(x: p.x - size, y: p.y - size, width: size * 2, height: size * 2))
                context.fill(bubble, with: .color(.white.opacity(0.25 * (1 - cycle * 0.5))))
                context.stroke(bubble, with: .color(.white.opacity(0.7 * (1 - cycle * 0.6))), lineWidth: 1)
            }
        }
    }

    private func drawHyphae(in context: GraphicsContext) {
        for hypha in world.hyphae where hypha.points.count > 1 {
            // Points are stored unwrapped, so draw the whole thread relative
            // to the nearest image of its base.
            let base = hypha.points[0], baseOnScreen = screen(base)
            // Threads grow 12 points per segment: skip those that can't reach the screen.
            let reach = CGFloat(hypha.points.count) * 12
            guard visible(baseOnScreen, margin: reach + 60) else { continue }
            func place(_ point: CGPoint) -> CGPoint {
                CGPoint(x: baseOnScreen.x + point.x - base.x, y: baseOnScreen.y + point.y - base.y)
            }
            var path = Path()
            path.move(to: baseOnScreen)
            for point in hypha.points.dropFirst() { path.addLine(to: place(point)) }
            guard path.boundingRect.insetBy(dx: -60, dy: -60).intersects(CGRect(origin: .zero, size: size)) else { continue }
            context.stroke(path, with: .color(Color(red: 0.30, green: 0.32, blue: 0.36).opacity(0.45)),
                           style: StrokeStyle(lineWidth: 7, lineCap: .round, lineJoin: .round))
            context.stroke(path, with: .color(Color(red: 0.95, green: 0.96, blue: 0.92).opacity(0.75)),
                           style: StrokeStyle(lineWidth: 4, lineCap: .round, lineJoin: .round))
            // Septa: cross-walls every few segments.
            for (index, point) in hypha.points.enumerated() where index % 4 == 2 {
                let p = place(point)
                context.fill(Path(ellipseIn: CGRect(x: p.x - 1.5, y: p.y - 1.5, width: 3, height: 3)), with: .color(.black.opacity(0.35)))
            }
        }
        if world.onHighway {
            let p = screen(world.cellPosition)
            context.stroke(Path(ellipseIn: CGRect(x: p.x - 30, y: p.y - 30, width: 60, height: 60)),
                           with: .color(.white.opacity(0.5)), style: StrokeStyle(lineWidth: 1.5, dash: [4, 4]))
        }
    }

    /// Outline radius of an amoeba in direction `angle`: a wobbling body plus
    /// pseudopods that slowly extend and retract.
    private func amoebaRadius(_ amoeba: Amoeba, angle: Double) -> CGFloat {
        let t = amoeba.phase
        var r = 1 + 0.07 * sin(3 * angle + t * 0.7) + 0.05 * sin(5 * angle - t * 1.1 + 2)
        for (k, pod) in amoeba.pods.enumerated() {
            var delta = angle - pod
            while delta > .pi { delta -= 2 * .pi }
            while delta < -.pi { delta += 2 * .pi }
            let extension_ = max(0, sin(t * 0.45 + Double(k) * 2.1)) * (k == 1 ? 0.8 : 0.55)
            r += extension_ * exp(-delta * delta / 0.05)
        }
        return amoeba.radius * CGFloat(r)
    }

    /// A smooth closed blob through the outline, scaled by `inset`.
    private func amoebaPath(_ amoeba: Amoeba, at p: CGPoint, inset: CGFloat) -> Path {
        let n = 48
        let radii = (0..<n).map { k in amoebaRadius(amoeba, angle: Double(k) / Double(n) * 2 * .pi) }
        // The cell keeps its volume: when a pseudopod bulges out, the rest of
        // the body draws in, so the outline's area stays the same.
        let meanSquare = radii.reduce(0) { $0 + $1 * $1 } / CGFloat(n)
        let keepArea = sqrt(1.25 * amoeba.radius * amoeba.radius / max(meanSquare, 1))
        let points = (0..<n).map { k -> CGPoint in
            let a = Double(k) / Double(n) * 2 * .pi
            let r = radii[k] * keepArea * inset
            return CGPoint(x: p.x + cos(a) * r, y: p.y + sin(a) * r)
        }
        return Path { path in
            func mid(_ a: CGPoint, _ b: CGPoint) -> CGPoint { CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2) }
            path.move(to: mid(points[n - 1], points[0]))
            for k in 0..<n {
                path.addQuadCurve(to: mid(points[k], points[(k + 1) % n]), control: points[k])
            }
            path.closeSubpath()
        }
    }

    private func drawAmoeba(_ amoeba: Amoeba, at p: CGPoint, in context: GraphicsContext, time: Double) {
        let r = amoeba.radius
        // Clear outer ectoplasm with a dark membrane, granular endoplasm inside.
        let outer = amoebaPath(amoeba, at: p, inset: 1)
        context.fill(outer, with: .color(Color(red: 0.80, green: 0.84, blue: 0.78).opacity(0.45)))
        let inner = amoebaPath(amoeba, at: p, inset: 0.78)
        context.fill(inner, with: .color(Color(red: 0.66, green: 0.70, blue: 0.60).opacity(0.45)))
        context.stroke(outer, with: .color(.black.opacity(0.45)), lineWidth: 1.4)

        // Granules streaming slowly in the cytoplasm.
        context.drawLayer { granules in
            granules.clip(to: inner)
            for k in 0..<40 {
                let h1 = cellHash(k, 11), h2 = cellHash(k, 12)
                let a = h1 * 2 * .pi + amoeba.phase * 0.15 * (h2 - 0.3)
                let d = r * 0.85 * CGFloat(sqrt(h2))
                let g = CGPoint(x: p.x + cos(a) * d, y: p.y + sin(a) * d)
                granules.fill(Path(ellipseIn: CGRect(x: g.x - 1.6, y: g.y - 1.6, width: 3.2, height: 3.2)),
                              with: .color(.black.opacity(0.22)))
            }
        }

        // Mitochondria in the endoplasm; they glow while it digests a meal.
        for k in 0..<10 {
            let a = cellHash(k, 21) * 2 * .pi + amoeba.phase * 0.05
            let d = r * 0.65 * CGFloat(sqrt(cellHash(k, 22)))
            drawMitochondrion(at: CGPoint(x: p.x + cos(a) * d, y: p.y + sin(a) * d), length: r * 0.1, angle: a * 2,
                              activity: amoeba.vacuoles.isEmpty ? 0 : 0.7, time: time, in: context)
        }

        // Food vacuoles with half-digested amber detritus.
        for v in amoeba.vacuoles {
            let c = CGPoint(x: p.x + v.x * r, y: p.y + v.y * r)
            let vac = Path(ellipseIn: CGRect(x: c.x - 8, y: c.y - 8, width: 16, height: 16))
            context.fill(vac, with: .color(Color(red: 0.95, green: 0.95, blue: 0.88).opacity(0.6)))
            context.stroke(vac, with: .color(.black.opacity(0.3)), lineWidth: 0.8)
            context.fill(Path(ellipseIn: CGRect(x: c.x - 3.5, y: c.y - 3, width: 7, height: 6)),
                         with: .color(Color(red: 0.85, green: 0.58, blue: 0.22).opacity(0.7)))
        }

        // Nucleus with a dark nucleolus, trailing behind the direction of travel.
        let nucleus = CGPoint(x: p.x - cos(amoeba.heading) * r * 0.25, y: p.y - sin(amoeba.heading) * r * 0.25)
        let nucleusPath = Path(ellipseIn: CGRect(x: nucleus.x - r * 0.17, y: nucleus.y - r * 0.15, width: r * 0.34, height: r * 0.30))
        context.fill(nucleusPath, with: .color(Color(red: 0.55, green: 0.58, blue: 0.62).opacity(0.55)))
        context.stroke(nucleusPath, with: .color(.black.opacity(0.5)), lineWidth: 1)
        context.fill(Path(ellipseIn: CGRect(x: nucleus.x - r * 0.06, y: nucleus.y - r * 0.06, width: r * 0.12, height: r * 0.12)),
                     with: .color(.black.opacity(0.45)))

        // Contractile vacuole: fills slowly, then empties with a pop.
        let cycle = (amoeba.phase * 0.25).truncatingRemainder(dividingBy: 1)
        let vr = r * 0.13 * CGFloat(cycle < 0.9 ? cycle / 0.9 : (1 - cycle) * 10)
        let vc = CGPoint(x: p.x + cos(amoeba.heading + 2.4) * r * 0.5, y: p.y + sin(amoeba.heading + 2.4) * r * 0.5)
        let cv = Path(ellipseIn: CGRect(x: vc.x - vr, y: vc.y - vr, width: vr * 2, height: vr * 2))
        context.fill(cv, with: .color(.white.opacity(0.55)))
        context.stroke(cv, with: .color(.black.opacity(0.3)), lineWidth: 0.8)
    }

    private func drawParticle(_ particle: Particle, at p: CGPoint, in context: GraphicsContext, time: Double) {
        let r = particle.radius
        switch particle.kind {
        case .organism(let species):
            drawOrganism(particle, plan: species.bodyPlan, at: p, in: context, time: time)
        case .poison:
            drawPoison(particle, at: p, in: context)
        case .detritus:
            drawDetritus(particle, at: p, in: context, time: time)
        case .nutrient:
            let fade = max(0, 1 - particle.age / 3)
            context.fill(Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2)),
                         with: .color(Color(red: 0.3, green: 0.85, blue: 0.95).opacity(0.8 * fade)))
        case .litter:
            drawLitter(particle, at: p, in: context)
        case .pellet:
            drawPellet(particle, at: p, in: context)
        case .coccus, .flagellate, .ciliate:
            drawPrey(particle, at: p, in: context, time: time)
        }
    }

    /// Viruses, spores and pollen are drawn here; everything else in `drawHaeckel`.
    private func drawOrganism(_ particle: Particle, plan: BodyPlan, at p: CGPoint, in context: GraphicsContext, time: Double) {
        let outline = Color.black.opacity(0.55)
        let r = particle.radius
        switch plan {
        case .tailedPhage:
            // Icosahedral head, tail and splayed tail fibres.
            let angle = particle.phase + sin(time + particle.phase) * 0.3
            var head = Path()
            for k in 0..<6 {
                let a = angle + Double(k) * .pi / 3
                let v = CGPoint(x: p.x + cos(a) * r * 0.7, y: p.y + sin(a) * r * 0.7)
                if k == 0 { head.move(to: v) } else { head.addLine(to: v) }
            }
            head.closeSubpath()
            context.fill(head, with: .color(Color(red: 0.55, green: 0.45, blue: 0.70).opacity(0.5)))
            context.stroke(head, with: .color(outline), lineWidth: 1)
            let tailEnd = CGPoint(x: p.x + cos(angle + .pi / 2) * r * 1.6, y: p.y + sin(angle + .pi / 2) * r * 1.6)
            var tail = Path()
            tail.move(to: CGPoint(x: p.x + cos(angle + .pi / 2) * r * 0.7, y: p.y + sin(angle + .pi / 2) * r * 0.7))
            tail.addLine(to: tailEnd)
            for side in [-0.7, 0.7] {
                tail.move(to: tailEnd)
                tail.addLine(to: CGPoint(x: tailEnd.x + cos(angle + .pi / 2 + side) * r * 0.7, y: tailEnd.y + sin(angle + .pi / 2 + side) * r * 0.7))
            }
            context.stroke(tail, with: .color(outline), lineWidth: 1)
        case .filamentousPhage:
            var thread = Path()
            for k in 0...12 {
                let s = CGFloat(k) / 12 * 2 - 1
                let point = CGPoint(x: p.x + cos(particle.phase) * s * r * 1.6 + sin(time * 2 + Double(k)) * 1.5,
                                    y: p.y + sin(particle.phase) * s * r * 1.6 + cos(time * 2 + Double(k)) * 1.5)
                if k == 0 { thread.move(to: point) } else { thread.addLine(to: point) }
            }
            context.stroke(thread, with: .color(Color(red: 0.45, green: 0.35, blue: 0.60).opacity(0.8)), lineWidth: 2)
        case .envelopedVirus:
            var spikes = Path()
            for k in 0..<10 {
                let a = particle.phase + Double(k) * .pi / 5 + time * 0.3
                spikes.move(to: CGPoint(x: p.x + cos(a) * r * 0.8, y: p.y + sin(a) * r * 0.8))
                spikes.addLine(to: CGPoint(x: p.x + cos(a) * r * 1.25, y: p.y + sin(a) * r * 1.25))
            }
            context.stroke(spikes, with: .color(outline), lineWidth: 1.2)
            let body = Path(ellipseIn: CGRect(x: p.x - r * 0.8, y: p.y - r * 0.8, width: r * 1.6, height: r * 1.6))
            context.fill(body, with: .color(Color(red: 0.75, green: 0.50, blue: 0.55).opacity(0.5)))
            context.stroke(body, with: .color(outline), lineWidth: 1)
        case .roundSpore, .ovalSpore:
            let w = plan == .ovalSpore ? r * 2.4 : r * 2
            let h = plan == .ovalSpore ? r * 1.4 : r * 2
            let shape = Path(ellipseIn: CGRect(x: p.x - w / 2, y: p.y - h / 2, width: w, height: h))
                .applying(CGAffineTransform(translationX: -p.x, y: -p.y)
                    .concatenating(CGAffineTransform(rotationAngle: particle.phase))
                    .concatenating(CGAffineTransform(translationX: p.x, y: p.y)))
            context.fill(shape, with: .color(Color(red: 0.62, green: 0.48, blue: 0.28).opacity(particle.germinated ? 0.35 : 0.6)))
            context.stroke(shape, with: .color(Color(red: 0.30, green: 0.20, blue: 0.10).opacity(0.8)), lineWidth: 2.2)
        case .pollen:
            drawPollen(particle, at: p, in: context)
        case .mycelium, .amoeba:
            break
        default:
            drawHaeckel(particle, plan: plan, at: p, in: context, time: time)
        }
    }

    private func drawPoison(_ particle: Particle, at p: CGPoint, in context: GraphicsContext) {
        let r = particle.radius
        var crystal = Path()
        for k in 0..<7 {
            let a = particle.phase + Double(k) / 7 * 2 * .pi
            let rr = r * CGFloat(0.7 + 0.5 * cellHash(Int(particle.phase * 1000) + k, 3))
            let v = CGPoint(x: p.x + cos(a) * rr, y: p.y + sin(a) * rr)
            if k == 0 { crystal.move(to: v) } else { crystal.addLine(to: v) }
        }
        crystal.closeSubpath()
        context.fill(Path(ellipseIn: CGRect(x: p.x - r * 1.8, y: p.y - r * 1.8, width: r * 3.6, height: r * 3.6)),
                     with: .color(Color(red: 0.7, green: 0.3, blue: 0.1).opacity(0.12)))
        context.fill(crystal, with: .color(Color(red: 0.25, green: 0.18, blue: 0.12).opacity(0.85)))
    }

    private func drawDetritus(_ particle: Particle, at p: CGPoint, in context: GraphicsContext, time: Double) {
        let outline = Color.black.opacity(0.55)
        let r = particle.radius
        let shard = Path(roundedRect: CGRect(x: p.x - r, y: p.y - r * 0.5, width: r * 2, height: r), cornerRadius: 2)
            .applying(CGAffineTransform(translationX: -p.x, y: -p.y)
                .concatenating(CGAffineTransform(rotationAngle: particle.phase + time * 0.2))
                .concatenating(CGAffineTransform(translationX: p.x, y: p.y)))
        context.fill(shard, with: .color(Color(red: 0.90, green: 0.62, blue: 0.20).opacity(0.65)))
        context.stroke(shard, with: .color(outline), lineWidth: 0.8)
    }

    // MARK: Prey

    private func drawPrey(_ particle: Particle, at p: CGPoint, in context: GraphicsContext, time: Double) {
        let r = particle.radius
        let toScreen = CGAffineTransform(rotationAngle: particle.heading)
            .concatenating(CGAffineTransform(translationX: p.x, y: p.y))
        switch particle.kind {
        case .coccus:
            // A pair of tiny round bacteria (diplococcus).
            for side in [-0.85, 0.85] {
                let c = CGPoint(x: side * Double(r), y: 0).applying(toScreen)
                let cell = Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2))
                context.fill(cell, with: .color(Color(red: 0.55, green: 0.52, blue: 0.70).opacity(0.6)))
                context.stroke(cell, with: .color(ink.opacity(0.6)), lineWidth: 0.6)
            }

        case .flagellate:
            // Green flagellate (after Chlamydomonas): cup-shaped chloroplast,
            // red eyespot and two beating flagella at the front.
            let body = Path(ellipseIn: CGRect(x: -r, y: -r * 0.8, width: r * 2, height: r * 1.6)).applying(toScreen)
            context.fill(body, with: .color(Color(red: 0.80, green: 0.88, blue: 0.70).opacity(0.6)))
            let chloroplast = Path(ellipseIn: CGRect(x: -r * 0.9, y: -r * 0.65, width: r * 1.4, height: r * 1.3)).applying(toScreen)
            context.fill(chloroplast, with: .color(Color(red: 0.30, green: 0.62, blue: 0.25).opacity(0.65)))
            // Thylakoid membranes in the chloroplast and the starch-making pyrenoid.
            var thylakoids = Path()
            for k in 0..<3 {
                let y = (CGFloat(k) - 1) * r * 0.3
                thylakoids.move(to: CGPoint(x: -r * 0.75, y: y))
                thylakoids.addQuadCurve(to: CGPoint(x: r * 0.3, y: y * 1.2), control: CGPoint(x: -r * 0.2, y: y - r * 0.15))
            }
            context.stroke(thylakoids.applying(toScreen), with: .color(Color(red: 0.15, green: 0.40, blue: 0.12).opacity(0.6)), lineWidth: 0.5)
            let pyrenoid = CGPoint(x: -r * 0.45, y: 0).applying(toScreen)
            context.fill(Path(ellipseIn: CGRect(x: pyrenoid.x - r * 0.18, y: pyrenoid.y - r * 0.18, width: r * 0.36, height: r * 0.36)),
                         with: .color(Color(red: 0.85, green: 0.92, blue: 0.75).opacity(0.8)))
            drawNucleus(at: CGPoint(x: r * 0.25, y: 0).applying(toScreen), radius: r * 0.26, in: context)
            for side in [-1.0, 1.0] {
                drawMitochondrion(at: CGPoint(x: r * 0.5, y: CGFloat(side) * r * 0.45).applying(toScreen), length: r * 0.38,
                                  angle: particle.heading, activity: 0, time: time, in: context)
                drawContractileVacuole(at: CGPoint(x: r * 0.78, y: CGFloat(side) * r * 0.18).applying(toScreen), radius: r * 0.1,
                                       phase: particle.phase + (side > 0 ? 0.5 : 0), time: time, canals: false, in: context)
            }
            context.stroke(body, with: .color(ink.opacity(0.7)), lineWidth: 0.7)
            let eye = CGPoint(x: r * 0.45, y: -r * 0.45).applying(toScreen)
            context.fill(Path(ellipseIn: CGRect(x: eye.x - 1.3, y: eye.y - 1.3, width: 2.6, height: 2.6)), with: .color(.red.opacity(0.8)))
            let beat = sin(time * 14 + particle.phase)
            var flagella = Path()
            for side in [-1.0, 1.0] {
                flagella.move(to: CGPoint(x: r, y: 0))
                flagella.addQuadCurve(to: CGPoint(x: r * 1.6, y: side * r * (1.6 + 0.6 * beat)),
                                      control: CGPoint(x: r * 2.4, y: side * r * 0.4))
            }
            context.stroke(flagella.applying(toScreen), with: .color(ink.opacity(0.55)), lineWidth: 0.6)

        case .ciliate:
            // Slipper-shaped ciliate (after Paramecium): rows of beating cilia
            // around the edge and an oral groove.
            let length = r * 2.6, width = r
            let outlinePoints = (0..<40).map { k -> CGPoint in
                let a = Double(k) / 40 * 2 * .pi
                let blunt = 1 + 0.2 * cos(a)
                return CGPoint(x: cos(a) * length / 2, y: sin(a) * width / 2 * blunt)
            }
            let body = Path { path in
                path.addLines(outlinePoints)
                path.closeSubpath()
            }.applying(toScreen)
            context.fill(body, with: .color(Color(red: 0.78, green: 0.82, blue: 0.86).opacity(0.55)))
            var cilia = Path()
            for (k, point) in outlinePoints.enumerated() {
                let a = Double(k) / 40 * 2 * .pi
                let len = 2 + 1.5 * sin(time * 12 - a * 6)
                let normal = CGVector(dx: cos(a) * width / 2, dy: sin(a) * length / 2)
                let n = max(hypot(normal.dx, normal.dy), 0.001)
                cilia.move(to: point)
                cilia.addLine(to: CGPoint(x: point.x + normal.dx / n * len, y: point.y + normal.dy / n * len))
            }
            context.stroke(cilia.applying(toScreen), with: .color(ink.opacity(0.45)), lineWidth: 0.5)
            context.stroke(body, with: .color(ink.opacity(0.75)), lineWidth: 0.9)
            var groove = Path()
            groove.move(to: CGPoint(x: length * 0.35, y: -width * 0.1))
            groove.addQuadCurve(to: CGPoint(x: -length * 0.02, y: width * 0.12), control: CGPoint(x: length * 0.15, y: width * 0.35))
            context.stroke(groove.applying(toScreen), with: .color(ink.opacity(0.5)), lineWidth: 0.8)
            // Macronucleus (runs the cell) and micronucleus (kept for reproduction).
            let nucleus = Path(ellipseIn: CGRect(x: -length * 0.18, y: -width * 0.18, width: length * 0.3, height: width * 0.36)).applying(toScreen)
            context.fill(nucleus, with: .color(Color(red: 0.62, green: 0.56, blue: 0.80).opacity(0.6)))
            context.stroke(nucleus, with: .color(ink.opacity(0.6)), lineWidth: 0.7)
            let micro = CGPoint(x: length * 0.14, y: -width * 0.12).applying(toScreen)
            context.fill(Path(ellipseIn: CGRect(x: micro.x - width * 0.07, y: micro.y - width * 0.07, width: width * 0.14, height: width * 0.14)),
                         with: .color(Color(red: 0.45, green: 0.38, blue: 0.68).opacity(0.8)))
            // Food vacuoles with swallowed bacteria: green when fresh, brown as they are digested.
            for k in 0..<particle.meals {
                let progress = k == 0 ? min(1, particle.digest / 8) : 0
                let c = CGPoint(x: length * (0.22 - 0.16 * CGFloat(k)), y: width * (k % 2 == 0 ? 0.15 : -0.05)).applying(toScreen)
                let s = width * 0.16 * CGFloat(1 - 0.4 * progress)
                let vac = Path(ellipseIn: CGRect(x: c.x - s, y: c.y - s, width: s * 2, height: s * 2))
                context.fill(vac, with: .color(Color(red: 0.95, green: 0.95, blue: 0.88).opacity(0.75)))
                context.stroke(vac, with: .color(ink.opacity(0.45)), lineWidth: 0.6)
                context.fill(Path(ellipseIn: CGRect(x: c.x - s * 0.5, y: c.y - s * 0.5, width: s, height: s)),
                             with: .color(Color(red: 0.35 + 0.3 * progress, green: 0.55 - 0.15 * progress, blue: 0.35 - 0.1 * progress).opacity(0.8)))
            }
            // Mitochondria along the cortex; they glow while the meal is turned into energy.
            for k in 0..<6 {
                let x = length * (-0.32 + 0.13 * CGFloat(k))
                let y = width * (k % 2 == 0 ? 0.32 : -0.32)
                let active = particle.meals > 0 ? 0.5 + 0.5 * sin(time * 3 + Double(k)) : 0
                drawMitochondrion(at: CGPoint(x: x, y: y).applying(toScreen), length: width * 0.24,
                                  angle: particle.heading, activity: active, time: time, in: context)
            }
            for x in [-0.3, 0.3] {
                drawContractileVacuole(at: CGPoint(x: length * CGFloat(x), y: -width * 0.05).applying(toScreen), radius: width * 0.08,
                                       phase: particle.phase + x, time: time, canals: true, in: context)
            }

        default:
            break
        }
    }

    /// Visible meals: oil droplets in diatoms, starch grains in desmids, food
    /// vacuoles with green prey in the hunters.
    private func drawMeals(_ particle: Particle, style: BodyPlan.MealStyle, at p: CGPoint, radius r: CGFloat, in context: GraphicsContext) {
        guard style != .none else { return }
        for k in 0..<particle.meals {
            let a = particle.phase * 3 + Double(k) * 2.4
            let d = r * (0.32 + 0.14 * CGFloat(k % 3))
            let c = CGPoint(x: p.x + cos(a) * d, y: p.y + sin(a) * d)
            switch style {
            case .oilDroplets:
                let s = r * 0.09
                let drop = Path(ellipseIn: CGRect(x: c.x - s, y: c.y - s, width: s * 2, height: s * 2))
                context.fill(drop, with: .color(Color(red: 0.98, green: 0.82, blue: 0.30).opacity(0.85)))
                context.stroke(drop, with: .color(ink.opacity(0.5)), lineWidth: 0.5)
            case .starchGrains:
                let s = r * 0.07
                let grain = Path(ellipseIn: CGRect(x: c.x - s, y: c.y - s, width: s * 2, height: s * 2))
                context.fill(grain, with: .color(.white.opacity(0.85)))
                context.stroke(grain, with: .color(ink.opacity(0.5)), lineWidth: 0.5)
            default:
                let s = r * 0.13
                let vacuole = Path(ellipseIn: CGRect(x: c.x - s, y: c.y - s, width: s * 2, height: s * 2))
                context.fill(vacuole, with: .color(Color(red: 0.95, green: 0.95, blue: 0.88).opacity(0.8)))
                context.stroke(vacuole, with: .color(ink.opacity(0.5)), lineWidth: 0.5)
                context.fill(Path(ellipseIn: CGRect(x: c.x - s * 0.5, y: c.y - s * 0.4, width: s, height: s * 0.8)),
                             with: .color(Color(red: 0.35, green: 0.60, blue: 0.30).opacity(0.7)))
            }
        }
    }

    // MARK: Haeckel-style creatures

    /// Sepia engraving ink.
    var ink: Color { Color(red: 0.24, green: 0.16, blue: 0.10) }

    private func rotated(_ path: Path, around p: CGPoint, by angle: Double) -> Path {
        path.applying(CGAffineTransform(translationX: -p.x, y: -p.y)
            .concatenating(CGAffineTransform(rotationAngle: angle))
            .concatenating(CGAffineTransform(translationX: p.x, y: p.y)))
    }

    /// Closed outline through `count` samples of a polar radius function.
    private func polarPath(at p: CGPoint, count: Int, radius: (Double) -> CGFloat) -> Path {
        Path { path in
            for k in 0...count {
                let a = Double(k) / Double(count) * 2 * .pi
                let r = radius(a)
                let q = CGPoint(x: p.x + cos(a) * r, y: p.y + sin(a) * r)
                if k == 0 { path.move(to: q) } else { path.addLine(to: q) }
            }
            path.closeSubpath()
        }
    }

    private func drawHaeckel(_ particle: Particle, plan: BodyPlan, at p: CGPoint, in context: GraphicsContext, time: Double) {
        // Well-fed creatures swell a little.
        let r = particle.radius * (1 + 0.03 * CGFloat(particle.meals))
        // Elongated, stalked and many-celled organisms show their meals in their own drawing.
        defer { drawMeals(particle, style: plan.mealStyle, at: p, radius: r, in: context) }
        switch plan {
        case .centricDiatom:
            // Centric diatom (after Arachnoidiscus): a glass disc with radial
            // ribs, concentric rings of pores and a central rosette.
            let look = particle.look
            let ribCount = max(6, look.count ?? 24)
            let spin = particle.phase + time * 0.05
            let disc = Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2))
            // Marginal spines (as in Stephanodiscus).
            if let spines = look.spines, spines > 0 {
                var spikes = Path()
                for k in 0..<spines {
                    let a = spin + (Double(k) + 0.5) / Double(spines) * 2 * .pi
                    spikes.move(to: CGPoint(x: p.x + cos(a) * r, y: p.y + sin(a) * r))
                    spikes.addLine(to: CGPoint(x: p.x + cos(a) * r * 1.16, y: p.y + sin(a) * r * 1.16))
                }
                context.stroke(spikes, with: .color(ink.opacity(0.7)), lineWidth: 0.8)
            }
            context.fill(disc, with: .color(look.tintColor(default: Color(red: 0.86, green: 0.76, blue: 0.48)).opacity(0.45)))
            context.stroke(disc, with: .color(ink.opacity(0.85)), lineWidth: 1.4)
            context.stroke(Path(ellipseIn: CGRect(x: p.x - r * 0.9, y: p.y - r * 0.9, width: r * 1.8, height: r * 1.8)),
                           with: .color(ink.opacity(0.5)), lineWidth: 0.6)
            var ribs = Path()
            for k in 0..<ribCount {
                let a = spin + Double(k) / Double(ribCount) * 2 * .pi
                ribs.move(to: CGPoint(x: p.x + cos(a) * r * 0.28, y: p.y + sin(a) * r * 0.28))
                ribs.addLine(to: CGPoint(x: p.x + cos(a) * r * 0.9, y: p.y + sin(a) * r * 0.9))
            }
            context.stroke(ribs, with: .color(ink.opacity(0.55)), lineWidth: 0.6)
            for ring in [0.45, 0.62, 0.78] {
                for k in 0..<ribCount {
                    let a = spin + (Double(k) + 0.5) / Double(ribCount) * 2 * .pi
                    let d = r * CGFloat(ring)
                    let q = CGPoint(x: p.x + cos(a) * d, y: p.y + sin(a) * d)
                    let s = r * CGFloat(0.035 + 0.02 * ring)
                    context.fill(Path(ellipseIn: CGRect(x: q.x - s, y: q.y - s, width: s * 2, height: s * 2)), with: .color(ink.opacity(0.6)))
                }
            }
            let rosette = polarPath(at: p, count: 60) { a in r * 0.26 * CGFloat(0.75 + 0.25 * abs(cos(4 * (a - spin)))) }
            context.fill(rosette, with: .color(look.accentColor(default: Color(red: 0.72, green: 0.56, blue: 0.30)).opacity(0.5)))
            context.stroke(rosette, with: .color(ink.opacity(0.8)), lineWidth: 0.8)

        case .lobedDesmid:
            // Micrasterias: two mirror-image, deeply lobed halves joined at a
            // narrow waist, with a bright green chloroplast.
            let look = particle.look
            let lobeCount = Double(max(1, look.count ?? 5)), teethCount = Double(look.spines ?? 40)
            let depth = Double(look.depth)
            let tilt = particle.phase + sin(time * 0.3 + particle.phase) * 0.15
            // Longer cells are stretched across the waist before turning.
            let stretch = CGAffineTransform(translationX: -p.x, y: -p.y)
                .concatenating(CGAffineTransform(scaleX: look.elongation, y: 1))
                .concatenating(CGAffineTransform(translationX: p.x, y: p.y))
            let outline = polarPath(at: p, count: 180) { a in
                // Lobes per half, tiny teeth at the lobe tips, notches at the waist.
                // Broad, flat-topped lobes separated by narrow, deep incisions.
                let lobes = pow(abs(cos(lobeCount * a)), 0.3)
                let teeth = teethCount > 0 ? 0.035 * abs(sin(teethCount * a)) : 0
                var rr = (0.95 - 0.5 * depth) + 0.5 * depth * lobes + teeth
                for waist in [Double.pi / 2, 3 * Double.pi / 2] {
                    var delta = a - waist
                    while delta > .pi { delta -= 2 * .pi }
                    while delta < -.pi { delta += 2 * .pi }
                    rr *= 1 - 0.75 * exp(-delta * delta / 0.012)
                }
                return r * CGFloat(rr)
            }
            let body = rotated(outline.applying(stretch), around: p, by: tilt)
            context.fill(body, with: .color(look.tintColor(default: Color(red: 0.45, green: 0.68, blue: 0.32)).opacity(0.5)))
            let inner = rotated(polarPath(at: p, count: 90) { a in
                r * 0.5 * CGFloat(0.8 + 0.2 * abs(cos(lobeCount * a))) * CGFloat(1 - 0.7 * exp(-pow(abs(sin(a)) - 1, 2) / 0.01))
            }.applying(stretch), around: p, by: tilt)
            context.fill(inner, with: .color(look.accentColor(default: Color(red: 0.28, green: 0.55, blue: 0.22)).opacity(0.45)))
            context.stroke(body, with: .color(ink.opacity(0.85)), lineWidth: 1.1)
            var isthmus = Path()
            isthmus.move(to: CGPoint(x: p.x - r * 0.95, y: p.y))
            isthmus.addLine(to: CGPoint(x: p.x + r * 0.95, y: p.y))
            context.stroke(rotated(isthmus, around: p, by: tilt + .pi / 2), with: .color(ink.opacity(0.4)), lineWidth: 0.6)

        case .heliozoan:
            // Sun animalcule: a foamy sphere with long, beaded axopods.
            let look = particle.look
            let armCount = max(6, look.count ?? 36)
            let spin = particle.phase + time * 0.04
            var axopods = Path()
            for k in 0..<armCount {
                let a = spin + Double(k) / Double(armCount) * 2 * .pi
                let len = r * CGFloat(2.1 + 0.25 * cellHash(Int(particle.phase * 100) + k, 5)) * look.depth
                axopods.move(to: CGPoint(x: p.x + cos(a) * r * 0.9, y: p.y + sin(a) * r * 0.9))
                axopods.addLine(to: CGPoint(x: p.x + cos(a) * len, y: p.y + sin(a) * len))
                // Tiny granules travelling along the arms.
                let bead = r * (1 + (CGFloat(1.1 + 0.9 * ((time * 0.15 + Double(k) * 0.37).truncatingRemainder(dividingBy: 1))) - 1) * look.depth)
                let q = CGPoint(x: p.x + cos(a) * bead, y: p.y + sin(a) * bead)
                context.fill(Path(ellipseIn: CGRect(x: q.x - 1.1, y: q.y - 1.1, width: 2.2, height: 2.2)), with: .color(ink.opacity(0.6)))
            }
            context.stroke(axopods, with: .color(ink.opacity(0.5)), lineWidth: 0.6)
            let sphere = Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2))
            context.fill(sphere, with: .color(look.tintColor(default: Color(red: 0.93, green: 0.90, blue: 0.80)).opacity(0.7)))
            // Foamy, vacuolated outer layer.
            for k in 0..<18 {
                let a = spin + Double(k) / 18 * 2 * .pi
                let q = CGPoint(x: p.x + cos(a) * r * 0.74, y: p.y + sin(a) * r * 0.74)
                context.stroke(Path(ellipseIn: CGRect(x: q.x - r * 0.15, y: q.y - r * 0.15, width: r * 0.3, height: r * 0.3)),
                               with: .color(ink.opacity(0.4)), lineWidth: 0.6)
            }
            context.stroke(sphere, with: .color(ink.opacity(0.8)), lineWidth: 1)
            drawNucleus(at: p, radius: r * 0.28, in: context)
            for k in 0..<4 {
                let a = spin + Double(k) / 4 * 2 * .pi + 0.4
                drawMitochondrion(at: CGPoint(x: p.x + cos(a) * r * 0.5, y: p.y + sin(a) * r * 0.5), length: r * 0.22,
                                  angle: a + .pi / 2, activity: particle.meals > 0 ? 0.6 : 0, time: time, in: context)
            }

        case .honeycombTest:
            // Arcella seen from above: an amber dome with a honeycomb of
            // hexagonal facets and a round aperture where pseudopods peek out.
            let look = particle.look
            let spin = particle.phase
            // An oval shell is squashed across its long axis (turned with the shell).
            let oval = CGAffineTransform(translationX: -p.x, y: -p.y)
                .concatenating(CGAffineTransform(scaleX: 1, y: 1 / look.elongation))
                .concatenating(CGAffineTransform(rotationAngle: spin))
                .concatenating(CGAffineTransform(translationX: p.x, y: p.y))
            // Spines on the back of the shell (as in Centropyxis).
            if let spines = look.spines, spines > 0 {
                var spikes = Path()
                for k in 0..<spines {
                    let a = .pi * (0.55 + 0.9 * (Double(k) + 0.5) / Double(spines))
                    spikes.move(to: CGPoint(x: p.x + cos(a) * r * 0.95, y: p.y + sin(a) * r * 0.95))
                    spikes.addLine(to: CGPoint(x: p.x + cos(a) * r * 1.3, y: p.y + sin(a) * r * 1.3))
                }
                context.stroke(spikes.applying(oval), with: .color(ink.opacity(0.75)), style: StrokeStyle(lineWidth: 1.6, lineCap: .round))
            }
            let shell = Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2)).applying(oval)
            context.fill(shell, with: .color(look.tintColor(default: Color(red: 0.78, green: 0.55, blue: 0.25)).opacity(0.55)))
            context.drawLayer { comb in
                comb.clip(to: shell)
                let s = r * 0.16 * 16 / CGFloat(max(4, look.count ?? 16))
                let span = max(7, Int(r / (s * 1.3)) + 2)
                var hexes = Path()
                for row in -span...span {
                    for col in -span...span {
                        let cx = p.x + CGFloat(col) * s * 1.73 + (row % 2 == 0 ? 0 : s * 0.87)
                        let cy = p.y + CGFloat(row) * s * 1.5
                        guard hypot(cx - p.x, cy - p.y) < r * 0.95 else { continue }
                        for k in 0...6 {
                            let a = Double(k) / 6 * 2 * .pi + .pi / 6
                            let q = CGPoint(x: cx + cos(a) * s * 0.95, y: cy + sin(a) * s * 0.95)
                            if k == 0 { hexes.move(to: q) } else { hexes.addLine(to: q) }
                        }
                    }
                }
                comb.stroke(rotated(hexes, around: p, by: spin), with: .color(ink.opacity(0.35)), lineWidth: 0.5)
            }
            context.stroke(shell, with: .color(ink.opacity(0.9)), lineWidth: 1.6)
            context.stroke(Path(ellipseIn: CGRect(x: p.x - r * 0.82, y: p.y - r * 0.82, width: r * 1.64, height: r * 1.64)).applying(oval),
                           with: .color(ink.opacity(0.45)), lineWidth: 0.7)
            let aperture = Path(ellipseIn: CGRect(x: p.x - r * 0.3, y: p.y - r * 0.3, width: r * 0.6, height: r * 0.6))
            context.fill(aperture, with: .color(Color(red: 0.92, green: 0.90, blue: 0.82).opacity(0.85)))
            context.stroke(aperture, with: .color(ink.opacity(0.8)), lineWidth: 1)
            var pods = Path()
            for k in 0..<3 {
                let a = spin + Double(k) * 2.1 + sin(time * 0.5 + Double(k)) * 0.4
                let len = r * CGFloat(0.12 + 0.12 * (0.5 + 0.5 * sin(time * 0.7 + Double(k) * 1.7)))
                pods.move(to: CGPoint(x: p.x + cos(a) * r * 0.05, y: p.y + sin(a) * r * 0.05))
                pods.addQuadCurve(to: CGPoint(x: p.x + cos(a) * (r * 0.18 + len), y: p.y + sin(a) * (r * 0.18 + len)),
                                  control: CGPoint(x: p.x + cos(a + 0.4) * r * 0.15, y: p.y + sin(a + 0.4) * r * 0.15))
            }
            context.stroke(pods, with: .color(Color(red: 0.55, green: 0.58, blue: 0.50).opacity(0.8)),
                           style: StrokeStyle(lineWidth: 3, lineCap: .round))

        case .sandTest:
            drawDifflugia(particle, at: p, radius: r, in: context, time: time)
        case .scaleTest:
            drawEuglypha(particle, at: p, radius: r, in: context, time: time)
        case .pennateDiatom:
            drawPinnularia(particle, at: p, radius: r, in: context)
        case .loricateRotifer:
            drawKeratella(particle, at: p, radius: r, in: context, time: time)
        case .tardigrade:
            drawTardigrade(particle, at: p, radius: r, in: context, time: time)
        case .nematode:
            drawNematode(particle, at: p, radius: r, in: context, time: time)
        case .stalkedBell:
            drawVorticella(particle, at: p, radius: r, in: context, time: time)
        case .ironStalk:
            drawIronBacteria(particle, at: p, radius: r, in: context, time: time)
        case .redCyst:
            drawHaematococcus(particle, at: p, radius: r, in: context, time: time)
        case .chainDiatom:
            drawMelosira(particle, at: p, radius: r, in: context)
        case .needleDiatom:
            drawSynedra(particle, at: p, radius: r, in: context)
        case .composite(let anatomy):
            drawComposite(particle, anatomy: anatomy, at: p, radius: r, in: context, time: time)
        case .trichome:
            drawTrichome(particle, at: p, radius: r, in: context, time: time)
        case .beadedFilament:
            drawBeadedFilament(particle, at: p, radius: r, in: context, time: time)
        case .branchedFilament:
            drawBranchedFilament(particle, at: p, radius: r, in: context, time: time)
        case .copepod:
            drawCopepod(particle, at: p, radius: r, in: context, time: time)
        case .waterMite:
            drawWaterMite(particle, at: p, radius: r, in: context, time: time)
        case .boxMite:
            drawOribatidMite(particle, at: p, radius: r, in: context, time: time)
        case .springtail:
            drawSpringtail(particle, at: p, radius: r, in: context, time: time)
        case .proturan:
            drawProturan(particle, at: p, radius: r, in: context, time: time)
        case .pauropod:
            drawPauropod(particle, at: p, radius: r, in: context, time: time)

        default:
            break
        }
    }

    // MARK: Colourful soil-water life

    /// Fibres, mineral specks, empty cyst shells and rusty spiral fragments
    /// scattered through the focal plane, as in a real drop under the microscope.
    private func drawFocalDebris(in context: GraphicsContext, time: Double) {
        let (spacing, period) = periodicLattice(parallax: 1, spacing: 150)
        let o = world.cellPosition
        let startX = Int(floor((o.x - size.width / 2) / spacing)) - 1, endX = Int(floor((o.x + size.width / 2) / spacing)) + 1
        let startY = Int(floor((o.y - size.height / 2) / spacing)) - 1, endY = Int(floor((o.y + size.height / 2) / spacing)) + 1
        var fibres = Path(), specks = Path(), shells = Path(), spirals = Path(), cores = Path()
        for gx in startX...endX {
            for gy in startY...endY {
                let hx = mod(gx, period), hy = mod(gy, period)
                let h = cellHash(hx * 733 + hy, 51)
                let jx = CGFloat(cellHash(hx, hy + 52)), jy = CGFloat(cellHash(hy, hx + 53))
                let p = CGPoint(x: (CGFloat(gx) + jx) * spacing - o.x + size.width / 2,
                                y: (CGFloat(gy) + jy) * spacing - o.y + size.height / 2)
                let a = cellHash(hx + 17, hy) * 2 * .pi
                switch h {
                case ..<0.32:
                    // A fine plant fibre or broken hypha.
                    let len = CGFloat(30 + 60 * cellHash(hy, hx + 54))
                    fibres.move(to: p)
                    fibres.addQuadCurve(to: CGPoint(x: p.x + cos(a) * len, y: p.y + sin(a) * len),
                                        control: CGPoint(x: p.x + cos(a + 0.5) * len * 0.5, y: p.y + sin(a + 0.5) * len * 0.5))
                case ..<0.55:
                    // A little cluster of mineral and organic specks.
                    for k in 0..<5 {
                        let q = CGPoint(x: p.x + CGFloat(cellHash(hx + k, hy + 55) - 0.5) * 24,
                                        y: p.y + CGFloat(cellHash(hy + k, hx + 56) - 0.5) * 24)
                        let r = CGFloat(0.8 + 1.8 * cellHash(hx + k, hy + 57))
                        specks.addEllipse(in: CGRect(x: q.x - r, y: q.y - r, width: r * 2, height: r * 2))
                    }
                case ..<0.68:
                    // An empty glassy cyst or egg shell, sometimes with a red-brown remnant.
                    let r = CGFloat(6 + 7 * cellHash(hy, hx + 58))
                    shells.addEllipse(in: CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2))
                    if cellHash(hx, hy + 59) < 0.5 {
                        cores.addEllipse(in: CGRect(x: p.x - r * 0.25, y: p.y - r * 0.25, width: r * 0.5, height: r * 0.5))
                    }
                case ..<0.78:
                    // A broken-off piece of rusty iron-bacteria stalk.
                    spirals.addPath(trochoid(length: 40, loops: 4, size: 3).applying(
                        CGAffineTransform(rotationAngle: a).concatenating(CGAffineTransform(translationX: p.x, y: p.y))))
                default:
                    break
                }
            }
        }
        context.stroke(fibres, with: .color(Color(red: 0.30, green: 0.28, blue: 0.26).opacity(0.35)), lineWidth: 0.6)
        context.fill(specks, with: .color(Color(red: 0.42, green: 0.30, blue: 0.20).opacity(0.6)))
        context.fill(shells, with: .color(.white.opacity(0.35)))
        context.stroke(shells, with: .color(Color(red: 0.35, green: 0.35, blue: 0.35).opacity(0.4)), lineWidth: 0.6)
        context.fill(cores, with: .color(Color(red: 0.75, green: 0.30, blue: 0.15).opacity(0.7)))
        context.stroke(spirals, with: .color(Color(red: 0.78, green: 0.42, blue: 0.20).opacity(0.7)), lineWidth: 1.1)
    }

    /// A looping coil (prolate trochoid) along the x axis, centred on the origin –
    /// the shape of a twisted iron-bacteria stalk seen from the side.
    private func trochoid(length: CGFloat, loops: Int, size b: CGFloat) -> Path {
        let total = Double(loops) * 2 * .pi
        let k = length / CGFloat(total)
        return Path { path in
            let steps = loops * 16
            for i in 0...steps {
                let t = total * Double(i) / Double(steps)
                let q = CGPoint(x: k * CGFloat(t) - b * CGFloat(sin(t)) - length / 2, y: -b * CGFloat(cos(t)))
                if i == 0 { path.move(to: q) } else { path.addLine(to: q) }
            }
        }
    }

    /// Gallionella: twisted rusty ribbons with a bean-shaped cell at the growing tip.
    private func drawIronBacteria(_ particle: Particle, at p: CGPoint, radius r: CGFloat, in context: GraphicsContext, time: Double) {
        let t = localTransform(p, angle: particle.phase + sin(time * 0.1 + particle.phase) * 0.1)
        // Darker and denser once it has bound a lot of poison.
        let load = Double(particle.meals) / 6
        let rust = Color(red: 0.82 - 0.25 * load, green: 0.46 - 0.18 * load, blue: 0.20 - 0.08 * load)
        for strand in 0..<2 {
            let coil = trochoid(length: r * 2, loops: 9, size: r * 0.09)
                .applying(CGAffineTransform(translationX: 0, y: CGFloat(strand) * r * 0.06))
            context.stroke(coil.applying(t), with: .color(rust.opacity(strand == 0 ? 0.9 : 0.45)), lineWidth: strand == 0 ? 1.8 : 1)
        }
        let tip = CGPoint(x: r * 1.02, y: 0).applying(t)
        let bean = Path(ellipseIn: CGRect(x: -r * 0.07, y: -r * 0.04, width: r * 0.14, height: r * 0.08))
            .applying(localTransform(tip, angle: particle.phase))
        context.fill(bean, with: .color(Color(red: 0.70, green: 0.80, blue: 0.70).opacity(0.8)))
        context.stroke(bean, with: .color(ink.opacity(0.6)), lineWidth: 0.6)
    }

    /// Haematococcus: a clear, thick-walled cyst whose cell is red when stressed
    /// by poor water and turns green as the water gets cleaner.
    private func drawHaematococcus(_ particle: Particle, at p: CGPoint, radius r: CGFloat, in context: GraphicsContext, time: Double) {
        let look = particle.look
        let envelope = Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2))
        context.fill(envelope, with: .color(look.tintColor(default: .white).opacity(0.4)))
        context.stroke(envelope, with: .color(Color(red: 0.35, green: 0.35, blue: 0.38).opacity(0.55)), lineWidth: 0.9)
        context.stroke(Path(ellipseIn: CGRect(x: p.x - r * 0.9, y: p.y - r * 0.9, width: r * 1.8, height: r * 1.8)),
                       with: .color(.white.opacity(0.7)), lineWidth: 1)
        let core: Color, rim: Color
        if let fixed = look.accent {
            // Species that keep their colour (green coccal algae, orange cysts…).
            core = Color(fixed)
            rim = Color(RGB(min(1, fixed.r + 0.15), min(1, fixed.g + 0.15), min(1, fixed.b + 0.1)))
        } else {
            let green = min(1, max(0, (world.waterQuality - 0.4) / 0.35))
            core = Color(red: 0.82 - 0.50 * green, green: 0.18 + 0.45 * green, blue: 0.12 + 0.10 * green)
            rim = Color(red: 0.92 - 0.45 * green, green: 0.55 + 0.20 * green, blue: 0.25)
        }
        // One cell, or a packet of cells that stayed together after dividing.
        for (c, inner) in Self.cystCells(look.count ?? 1, radius: r) {
            let q = CGPoint(x: p.x + c.x, y: p.y + c.y)
            let cell = Path(ellipseIn: CGRect(x: q.x - inner, y: q.y - inner, width: inner * 2, height: inner * 2))
            context.fill(cell, with: .radialGradient(Gradient(colors: [core, rim.opacity(0.8)]), center: q, startRadius: 0, endRadius: inner))
            context.stroke(cell, with: .color(ink.opacity(0.4)), lineWidth: 0.6)
        }
        // A glint of light on the glassy wall.
        context.fill(Path(ellipseIn: CGRect(x: p.x - r * 0.6, y: p.y - r * 0.65, width: r * 0.28, height: r * 0.16)),
                     with: .color(.white.opacity(0.85)))
    }

    /// Centres and radii of the cells inside a cyst envelope: one in the middle,
    /// a pair, or a packet of up to four.
    static func cystCells(_ count: Int, radius r: CGFloat) -> [(CGPoint, CGFloat)] {
        switch count {
        case ...1: [(.zero, r * 0.45)]
        case 2: [(CGPoint(x: -r * 0.3, y: 0), r * 0.32), (CGPoint(x: r * 0.3, y: 0), r * 0.32)]
        case 3: (0..<3).map { k in
                let a = Double(k) / 3 * 2 * .pi - .pi / 2
                return (CGPoint(x: cos(a) * r * 0.32, y: sin(a) * r * 0.32), r * 0.3)
            }
        default: [(-1.0, -1.0), (1, -1), (-1, 1), (1, 1)].map { (CGPoint(x: $0.0 * r * 0.27, y: $0.1 * r * 0.27), r * 0.25) }
        }
    }

    /// Melosira: a chain of glass cylinders full of golden-brown chloroplasts.
    private func drawMelosira(_ particle: Particle, at p: CGPoint, radius r: CGFloat, in context: GraphicsContext) {
        let t = localTransform(p, angle: particle.phase)
        let look = particle.look
        let cells = Self.chainCells(particle.phase, look: look)
        let cellLength = r * 2 / CGFloat(cells), height = r * 0.42 / look.elongation
        let seed = Int(particle.phase * 1000)
        var dots = Path()
        var links = Path()
        for k in 0..<cells {
            let x = -r + CGFloat(k) * cellLength
            let frustule = Path(roundedRect: CGRect(x: x + 1, y: -height / 2, width: cellLength - 2, height: height),
                                cornerRadius: height * 0.18).applying(t)
            context.fill(frustule, with: .color(look.tintColor(default: Color(red: 0.92, green: 0.90, blue: 0.80)).opacity(0.55)))
            context.stroke(frustule, with: .color(ink.opacity(0.7)), lineWidth: 0.9)
            // Small spines that lock neighbouring cells together (as in Aulacoseira).
            if let spines = look.spines, spines > 0, k > 0 {
                for j in 0..<spines {
                    let y = -height / 2 + height * (CGFloat(j) + 0.5) / CGFloat(spines)
                    links.move(to: CGPoint(x: x - 3, y: y))
                    links.addLine(to: CGPoint(x: x + 3, y: y))
                }
            }
            for j in 0..<12 {
                let dx = CGFloat(cellHash(seed + k * 13 + j, 62)) * (cellLength - 8) + 4
                let dy = (CGFloat(cellHash(seed + k * 13 + j, 63)) - 0.5) * (height - 6)
                dots.addEllipse(in: CGRect(x: x + dx - 1.6, y: dy - 1.6, width: 3.2, height: 3.2))
            }
        }
        context.fill(dots.applying(t), with: .color(look.accentColor(default: Color(red: 0.62, green: 0.48, blue: 0.20)).opacity(0.85)))
        context.stroke(links.applying(t), with: .color(ink.opacity(0.8)), lineWidth: 1)
    }

    /// Number of cells in a chain: set by the species, or 5–7 varying between individuals.
    static func chainCells(_ phase: Double, look: Look) -> Int {
        look.count ?? 5 + Int(cellHash(Int(phase * 100), 61) * 3)
    }

    /// Synedra: a long glass needle with fine striae and two golden plastids.
    private func drawSynedra(_ particle: Particle, at p: CGPoint, radius r: CGFloat, in context: GraphicsContext) {
        let t = localTransform(p, angle: particle.phase)
        let look = particle.look
        let striaeCount = max(4, look.count ?? 20)
        let w = r * 0.09 / look.elongation
        let needle = Self.valvePath(length: r * 2, width: w, taper: look.taper).applying(t)
        context.fill(needle, with: .color(look.tintColor(default: Color(red: 0.94, green: 0.95, blue: 0.92)).opacity(0.6)))
        var inside = context
        inside.clip(to: needle)
        for side in [-1.0, 1.0] {
            let plastid = Path(roundedRect: CGRect(x: side < 0 ? -r * 0.8 : r * 0.1, y: -w * 0.3, width: r * 0.7, height: w * 0.6),
                               cornerRadius: w * 0.3).applying(t)
            inside.fill(plastid, with: .color(look.accentColor(default: Color(red: 0.70, green: 0.55, blue: 0.22)).opacity(0.6)))
        }
        var striae = Path()
        for k in -striaeCount...striaeCount {
            let x = CGFloat(k) * r / CGFloat(striaeCount + 1)
            striae.move(to: CGPoint(x: x, y: -w * 0.45))
            striae.addLine(to: CGPoint(x: x, y: w * 0.45))
        }
        inside.stroke(striae.applying(t), with: .color(ink.opacity(0.25)), lineWidth: 0.4)
        var glint = Path()
        glint.move(to: CGPoint(x: -r * 0.9, y: -w * 0.25))
        glint.addLine(to: CGPoint(x: r * 0.9, y: -w * 0.25))
        inside.stroke(glint.applying(t), with: .color(.white.opacity(0.9)), lineWidth: 0.6)
        context.stroke(needle, with: .color(ink.opacity(0.75)), lineWidth: 0.9)
    }

    /// Pollen grain: a winged pine grain or a round grain with pores, golden and textured.
    private func drawPollen(_ particle: Particle, at p: CGPoint, in context: GraphicsContext) {
        let r = particle.radius
        let gold = Color(red: 0.80, green: 0.66, blue: 0.28)
        let t = localTransform(p, angle: particle.phase)
        let seed = Int(particle.phase * 1000)
        var texture = Path()
        if cellHash(seed, 64) < 0.5 {
            // Pine pollen: a body with two air sacs.
            for side in [-1.0, 1.0] {
                let sac = Path(ellipseIn: CGRect(x: CGFloat(side) * r * 0.55 - r * 0.6, y: -r * 0.65, width: r * 1.2, height: r * 1.3)).applying(t)
                context.fill(sac, with: .color(gold.opacity(0.35)))
                context.stroke(sac, with: .color(ink.opacity(0.5)), lineWidth: 0.7)
            }
            let body = Path(ellipseIn: CGRect(x: -r * 0.55, y: -r * 0.5, width: r * 1.1, height: r)).applying(t)
            context.fill(body, with: .color(gold.opacity(0.8)))
            context.stroke(body, with: .color(ink.opacity(0.7)), lineWidth: 0.8)
        } else {
            // Round grain with three pores (like birch pollen).
            let body = Path(ellipseIn: CGRect(x: -r * 0.8, y: -r * 0.8, width: r * 1.6, height: r * 1.6)).applying(t)
            context.fill(body, with: .color(gold.opacity(0.85)))
            context.stroke(body, with: .color(ink.opacity(0.7)), lineWidth: 0.8)
            for k in 0..<3 {
                let a = Double(k) / 3 * 2 * .pi
                let q = CGPoint(x: CGFloat(cos(a)) * r * 0.72, y: CGFloat(sin(a)) * r * 0.72).applying(t)
                context.fill(Path(ellipseIn: CGRect(x: q.x - r * 0.13, y: q.y - r * 0.13, width: r * 0.26, height: r * 0.26)),
                             with: .color(Color(red: 0.95, green: 0.88, blue: 0.62)))
            }
        }
        for k in 0..<14 {
            let q = CGPoint(x: (CGFloat(cellHash(seed + k, 65)) - 0.5) * r * 0.9, y: (CGFloat(cellHash(seed + k, 66)) - 0.5) * r * 0.8)
            texture.addEllipse(in: CGRect(x: q.x - 0.9, y: q.y - 0.9, width: 1.8, height: 1.8))
        }
        context.fill(texture.applying(t), with: .color(Color(red: 0.45, green: 0.32, blue: 0.12).opacity(0.6)))
    }

    /// Harpacticoid copepod: a translucent, segmented crustacean with an orange
    /// oil droplet, a red eye, long antennae and two tail bristles.
    private func drawCopepod(_ particle: Particle, at p: CGPoint, radius r: CGFloat, in context: GraphicsContext, time: Double) {
        let t = localTransform(p, angle: particle.heading)
        // Antennae sweep back with each hop.
        let sweep = CGFloat(pow(max(0, sin(particle.age * 2.5 + particle.phase)), 2)) * 0.5
        var antennae = Path()
        for side in [-1.0, 1.0] {
            antennae.move(to: CGPoint(x: r * 0.9, y: CGFloat(side) * r * 0.1))
            antennae.addQuadCurve(to: CGPoint(x: r * (0.6 - sweep), y: CGFloat(side) * r * (1.1 - sweep * 0.4)),
                                  control: CGPoint(x: r * 1.25, y: CGFloat(side) * r * 0.55))
        }
        context.stroke(antennae.applying(t), with: .color(ink.opacity(0.55)), lineWidth: 0.7)
        // Body segments, tapering towards the tail.
        let segments = 8
        for k in 0..<segments {
            let u = CGFloat(k) / CGFloat(segments)
            let x = r * 0.85 - u * r * 1.7
            let w = r * 0.34 * (1 - 0.6 * u)
            let seg = Path(roundedRect: CGRect(x: x - r * 0.22, y: -w, width: r * 0.24, height: w * 2), cornerRadius: w * 0.6).applying(t)
            context.fill(seg, with: .color(Color(red: 0.90, green: 0.78, blue: 0.62).opacity(0.55)))
            context.stroke(seg, with: .color(ink.opacity(0.5)), lineWidth: 0.6)
        }
        // Legs paddling underneath.
        var legs = Path()
        for k in 0..<4 {
            let x = r * (0.45 - 0.22 * CGFloat(k))
            let kick = CGFloat(sin(time * 10 + Double(k))) * r * 0.06
            for side in [-1.0, 1.0] {
                legs.move(to: CGPoint(x: x, y: CGFloat(side) * r * 0.25))
                legs.addLine(to: CGPoint(x: x - r * 0.12 + kick, y: CGFloat(side) * r * 0.45))
            }
        }
        context.stroke(legs.applying(t), with: .color(ink.opacity(0.45)), lineWidth: 0.6)
        // Orange oil droplet and gut.
        let oil = Path(ellipseIn: CGRect(x: r * 0.05, y: -r * 0.15, width: r * 0.55, height: r * 0.3)).applying(t)
        context.fill(oil, with: .color(Color(red: 0.98, green: 0.55, blue: 0.12).opacity(0.85)))
        var gut = Path()
        gut.move(to: CGPoint(x: r * 0.1, y: 0))
        gut.addLine(to: CGPoint(x: -r * 0.75, y: 0))
        context.stroke(gut.applying(t), with: .color(Color(red: 0.55, green: 0.40, blue: 0.25).opacity(0.4 + 0.08 * Double(particle.meals))),
                       lineWidth: r * 0.07)
        let eye = CGPoint(x: r * 0.82, y: 0).applying(t)
        context.fill(Path(ellipseIn: CGRect(x: eye.x - 2.2, y: eye.y - 2.2, width: 4.4, height: 4.4)), with: .color(Color(red: 0.85, green: 0.12, blue: 0.10)))
        // Tail fork with long bristles.
        var furca = Path()
        for side in [-1.0, 1.0] {
            furca.move(to: CGPoint(x: -r * 0.85, y: CGFloat(side) * r * 0.05))
            furca.addLine(to: CGPoint(x: -r * 1.45, y: CGFloat(side) * r * 0.2))
        }
        context.stroke(furca.applying(t), with: .color(ink.opacity(0.6)), lineWidth: 0.7)
    }

    /// Water mite: a round, bright red body rowing with eight hairy legs.
    private func drawWaterMite(_ particle: Particle, at p: CGPoint, radius r: CGFloat, in context: GraphicsContext, time: Double) {
        let t = localTransform(p, angle: particle.heading)
        var legs = Path(), hairs = Path()
        for k in 0..<4 {
            let base = 0.9 - 0.55 * Double(k)
            for side in [-1.0, 1.0] {
                let row = sin(time * 5 + Double(k) * 0.8) * 0.25
                let a1 = side * (base + row) + .pi / 2 * side * 0.6
                let knee = CGPoint(x: CGFloat(cos(a1)) * r * 1.25, y: CGFloat(sin(a1)) * r * 1.0)
                let a2 = a1 - side * 0.5
                let foot = CGPoint(x: knee.x + CGFloat(cos(a2)) * r * 0.7, y: knee.y + CGFloat(sin(a2)) * r * 0.7)
                legs.move(to: CGPoint(x: CGFloat(cos(a1)) * r * 0.6, y: CGFloat(sin(a1)) * r * 0.5))
                legs.addLine(to: knee)
                legs.addLine(to: foot)
                for j in 1...3 {
                    let u = CGFloat(j) / 4
                    let q = CGPoint(x: knee.x + (foot.x - knee.x) * u, y: knee.y + (foot.y - knee.y) * u)
                    hairs.move(to: q)
                    hairs.addLine(to: CGPoint(x: q.x + CGFloat(cos(a2 + side * 1.4)) * r * 0.12, y: q.y + CGFloat(sin(a2 + side * 1.4)) * r * 0.12))
                }
            }
        }
        context.stroke(legs.applying(t), with: .color(Color(red: 0.75, green: 0.20, blue: 0.15).opacity(0.85)),
                       style: StrokeStyle(lineWidth: r * 0.07, lineCap: .round, lineJoin: .round))
        context.stroke(hairs.applying(t), with: .color(ink.opacity(0.4)), lineWidth: 0.5)
        let body = Path(ellipseIn: CGRect(x: -r * 0.8, y: -r * 0.68, width: r * 1.6, height: r * 1.36)).applying(t)
        context.fill(body, with: .radialGradient(Gradient(colors: [Color(red: 0.95, green: 0.25, blue: 0.15), Color(red: 0.70, green: 0.08, blue: 0.08)]),
                                                 center: CGPoint(x: -r * 0.2, y: -r * 0.2).applying(t), startRadius: 0, endRadius: r))
        // Darker gut pattern showing through the back.
        var pattern = Path()
        for k in 0..<5 {
            let q = CGPoint(x: (CGFloat(cellHash(k, 67)) - 0.5) * r * 0.9, y: (CGFloat(cellHash(k, 68)) - 0.5) * r * 0.8)
            pattern.addEllipse(in: CGRect(x: q.x - r * 0.12, y: q.y - r * 0.1, width: r * 0.24, height: r * 0.2))
        }
        context.fill(pattern.applying(t), with: .color(Color(red: 0.45, green: 0.05, blue: 0.05).opacity(0.5)))
        context.stroke(body, with: .color(ink.opacity(0.7)), lineWidth: 0.9)
        for side in [-1.0, 1.0] {
            let eye = CGPoint(x: r * 0.55, y: CGFloat(side) * r * 0.32).applying(t)
            context.fill(Path(ellipseIn: CGRect(x: eye.x - 2.2, y: eye.y - 2.2, width: 4.4, height: 4.4)), with: .color(.black.opacity(0.8)))
        }
        // Palps at the front.
        var palps = Path()
        for side in [-1.0, 1.0] {
            palps.move(to: CGPoint(x: r * 0.75, y: CGFloat(side) * r * 0.12))
            palps.addQuadCurve(to: CGPoint(x: r * 1.05, y: CGFloat(side) * r * 0.2), control: CGPoint(x: r * 0.95, y: CGFloat(side) * r * 0.05))
        }
        context.stroke(palps.applying(t), with: .color(Color(red: 0.75, green: 0.20, blue: 0.15)), lineWidth: r * 0.06)
    }

    // MARK: Organelles

    /// Nucleus with a double membrane, pores and a dark nucleolus.
    func drawNucleus(at c: CGPoint, radius r: CGFloat, in context: GraphicsContext) {
        let outer = Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2))
        context.fill(outer, with: .color(Color(red: 0.62, green: 0.56, blue: 0.80).opacity(0.6)))
        context.stroke(outer, with: .color(ink.opacity(0.7)), lineWidth: 0.9)
        let inner = r * 0.84
        context.stroke(Path(ellipseIn: CGRect(x: c.x - inner, y: c.y - inner, width: inner * 2, height: inner * 2)),
                       with: .color(ink.opacity(0.35)), lineWidth: 0.5)
        // Nuclear pores: gaps through both membranes.
        var pores = Path()
        let s = max(0.7, r * 0.07)
        for k in 0..<10 {
            let a = Double(k) / 10 * 2 * .pi
            let q = CGPoint(x: c.x + cos(a) * r * 0.92, y: c.y + sin(a) * r * 0.92)
            pores.addEllipse(in: CGRect(x: q.x - s, y: q.y - s, width: s * 2, height: s * 2))
        }
        context.fill(pores, with: .color(Color(red: 0.95, green: 0.93, blue: 0.86)))
        // Nucleolus, where ribosomes are assembled.
        let n = r * 0.3
        context.fill(Path(ellipseIn: CGRect(x: c.x + r * 0.15 - n, y: c.y - r * 0.12 - n, width: n * 2, height: n * 2)),
                     with: .color(ink.opacity(0.55)))
    }

    /// Mitochondrion: a capsule with a folded inner membrane (cristae). It
    /// glows with `activity` (0…1) while it turns food into ATP.
    func drawMitochondrion(at c: CGPoint, length: CGFloat, angle: Double, activity: Double,
                                   time: Double, in context: GraphicsContext) {
        let w = length * 0.45
        let toScreen = CGAffineTransform(rotationAngle: angle).concatenating(CGAffineTransform(translationX: c.x, y: c.y))
        if activity > 0.01 {
            let pulse = 0.6 + 0.4 * sin(time * 6 + Double(c.x) * 0.1)
            let halo = Path(roundedRect: CGRect(x: -length / 2 - 3, y: -w / 2 - 3, width: length + 6, height: w + 6),
                            cornerRadius: w / 2 + 3).applying(toScreen)
            context.fill(halo, with: .color(Color.yellow.opacity(0.35 * activity * pulse)))
        }
        let body = Path(roundedRect: CGRect(x: -length / 2, y: -w / 2, width: length, height: w), cornerRadius: w / 2).applying(toScreen)
        context.fill(body, with: .color(Color(red: 0.93, green: 0.60, blue: 0.38).opacity(0.8)))
        context.stroke(body, with: .color(ink.opacity(0.7)), lineWidth: 0.7)
        var cristae = Path()
        let folds = 5
        for k in 0..<folds {
            let x = -length / 2 + length * (CGFloat(k) + 0.5) / CGFloat(folds)
            let fromTop = k % 2 == 0
            cristae.move(to: CGPoint(x: x, y: fromTop ? -w / 2 : w / 2))
            cristae.addLine(to: CGPoint(x: x, y: fromTop ? w * 0.18 : -w * 0.18))
        }
        context.stroke(cristae.applying(toScreen), with: .color(ink.opacity(0.55)), lineWidth: 0.5)
    }

    /// Contractile vacuole: slowly fills with water, then empties with a pop.
    func drawContractileVacuole(at c: CGPoint, radius r: CGFloat, phase: Double, time: Double,
                                        canals: Bool, in context: GraphicsContext) {
        let cycle = (time * 0.3 + phase).truncatingRemainder(dividingBy: 1)
        let size = r * CGFloat(cycle < 0.85 ? cycle / 0.85 : (1 - cycle) / 0.15)
        if canals {
            var rays = Path()
            for k in 0..<6 {
                let a = Double(k) / 6 * 2 * .pi
                rays.move(to: CGPoint(x: c.x + cos(a) * r * 0.5, y: c.y + sin(a) * r * 0.5))
                rays.addLine(to: CGPoint(x: c.x + cos(a) * r * 2.2, y: c.y + sin(a) * r * 2.2))
            }
            context.stroke(rays, with: .color(.white.opacity(0.6)), lineWidth: max(0.6, r * 0.25))
        }
        let vac = Path(ellipseIn: CGRect(x: c.x - size, y: c.y - size, width: size * 2, height: size * 2))
        context.fill(vac, with: .color(.white.opacity(0.6)))
        context.stroke(vac, with: .color(ink.opacity(0.3)), lineWidth: 0.6)
    }

    // MARK: More soil-water specimens

    /// Outline of a diatom valve centred on the origin along x: a capsule with
    /// rounded ends (`taper` 0) or a lens narrowing to pointed ends (`taper` 1).
    static func valvePath(length: CGFloat, width w: CGFloat, taper: CGFloat) -> Path {
        guard taper > 0 else {
            return Path(roundedRect: CGRect(x: -length / 2, y: -w / 2, width: length, height: w), cornerRadius: w / 2)
        }
        // Flat sides with blunt ends when slightly tapered, a lens when fully tapered.
        let n = Double(2 + 8 * (1 - min(1, taper))), m = Double(0.5 + 0.7 * min(1, taper))
        let steps = 48
        var top: [CGPoint] = [], bottom: [CGPoint] = []
        for k in 0...steps {
            let u = -1 + 2 * Double(k) / Double(steps)
            let half = w / 2 * CGFloat(pow(max(0, 1 - pow(abs(u), n)), m))
            top.append(CGPoint(x: CGFloat(u) * length / 2, y: -half))
            bottom.append(CGPoint(x: CGFloat(u) * length / 2, y: half))
        }
        return Path { path in
            path.addLines(top + bottom.reversed())
            path.closeSubpath()
        }
    }

    func localTransform(_ p: CGPoint, angle: Double) -> CGAffineTransform {
        CGAffineTransform(rotationAngle: angle).concatenating(CGAffineTransform(translationX: p.x, y: p.y))
    }

    /// Difflugia: an urn-shaped shell of glued sand grains, neck towards `phase`.
    private func drawDifflugia(_ particle: Particle, at p: CGPoint, radius r: CGFloat, in context: GraphicsContext, time: Double) {
        let t = localTransform(p, angle: particle.phase)
        let look = particle.look
        let neck = look.depth, stretch = look.elongation
        // Horns on the back of the shell (as in Difflugia corona).
        if let horns = look.spines, horns > 0 {
            var spikes = Path()
            for k in 0..<horns {
                let a = .pi * (0.6 + 0.8 * (Double(k) + 0.5) / Double(horns))
                let base = CGPoint(x: CGFloat(cos(a)) * r * 0.8 * 1.1 * stretch - r * 0.15, y: CGFloat(sin(a)) * r * 0.8)
                spikes.move(to: base)
                spikes.addLine(to: CGPoint(x: base.x + CGFloat(cos(a)) * r * 0.32, y: base.y + CGFloat(sin(a)) * r * 0.32))
            }
            context.stroke(spikes.applying(t), with: .color(ink.opacity(0.75)), style: StrokeStyle(lineWidth: 2, lineCap: .round))
        }
        let shell = Path { path in
            for k in 0...72 {
                let a = Double(k) / 72 * 2 * .pi
                let c = cos(a), s = sin(a)
                let narrow = pow(max(0, c), 4)
                let rr = r * CGFloat(0.85 - 0.45 * narrow)
                let q = CGPoint(x: CGFloat(c) * rr * 1.1 * stretch + r * 0.45 * neck * CGFloat(pow(max(0, c), 8)) - r * 0.15, y: CGFloat(s) * rr)
                if k == 0 { path.move(to: q) } else { path.addLine(to: q) }
            }
            path.closeSubpath()
        }.applying(t)
        context.fill(shell, with: .color(look.tintColor(default: Color(red: 0.74, green: 0.64, blue: 0.48)).opacity(0.65)))
        context.drawLayer { grains in
            grains.clip(to: shell)
            let seed = Int(particle.phase * 1000)
            for k in 0..<max(0, look.count ?? 46) {
                let gx = (CGFloat(cellHash(seed + k, 1)) * 2 - 1) * r * 1.2 * max(1, stretch)
                let gy = (CGFloat(cellHash(seed + k, 2)) * 2 - 1) * r * 0.9
                let g = r * CGFloat(0.07 + 0.07 * cellHash(seed + k, 3))
                let grain = Path { path in
                    for j in 0...5 {
                        let a = Double(j) / 5 * 2 * .pi + cellHash(seed + k, 4)
                        let q = CGPoint(x: gx + cos(a) * g * CGFloat(0.8 + 0.4 * cellHash(seed + k, 10 + j % 5)), y: gy + sin(a) * g)
                        if j == 0 { path.move(to: q) } else { path.addLine(to: q) }
                    }
                    path.closeSubpath()
                }.applying(t)
                let tone = 0.45 + 0.35 * cellHash(seed + k, 5)
                grains.fill(grain, with: .color(Color(red: tone + 0.1, green: tone, blue: tone - 0.08).opacity(0.75)))
                grains.stroke(grain, with: .color(ink.opacity(0.45)), lineWidth: 0.5)
            }
        }
        context.stroke(shell, with: .color(ink.opacity(0.85)), lineWidth: 1.3)
        // Aperture at the neck, with lobed pseudopods reaching out.
        // The tip of the neck (see the outline above: 1.1 × 0.4r + 0.45r − 0.15r).
        let mouth = CGPoint(x: r * Self.difflugiaMouth(look), y: 0)
        var pods = Path()
        for k in 0..<2 {
            let a = Double(k) * 0.7 - 0.35 + sin(time * 0.6 + Double(k)) * 0.2
            let len = r * CGFloat(0.35 + 0.15 * sin(time * 0.8 + Double(k) * 2))
            pods.move(to: mouth)
            pods.addLine(to: CGPoint(x: mouth.x + cos(a) * len, y: mouth.y + sin(a) * len))
        }
        context.stroke(pods.applying(t), with: .color(look.accentColor(default: Color(red: 0.62, green: 0.66, blue: 0.58)).opacity(0.8)),
                       style: StrokeStyle(lineWidth: r * 0.12, lineCap: .round))
    }

    /// Where the neck of a sand-grain shell opens, in units of the radius
    /// (the tip of the outline in `drawDifflugia`, slightly inside it).
    static func difflugiaMouth(_ look: Look) -> CGFloat {
        0.44 * look.elongation + 0.45 * look.depth - 0.17
    }

    /// Euglypha: an oval shell of overlapping glass scales with a toothed opening.
    private func drawEuglypha(_ particle: Particle, at p: CGPoint, radius r: CGFloat, in context: GraphicsContext, time: Double) {
        let t = localTransform(p, angle: particle.phase)
        let look = particle.look
        let half = r * 0.62 / look.elongation
        let shellRect = CGRect(x: -r, y: -half, width: r * 2, height: half * 2)
        // Long glass spines sticking out between the scales (as in Euglypha strigosa).
        if let spines = look.spines, spines > 0 {
            var spikes = Path()
            for k in 0..<spines {
                let a = 2 * .pi * (Double(k) + 0.5) / Double(spines)
                guard cos(a) < 0.75 else { continue }   // none around the aperture
                let base = CGPoint(x: CGFloat(cos(a)) * r * 0.95, y: CGFloat(sin(a)) * half * 0.95)
                let n = CGVector(dx: CGFloat(cos(a)) / r, dy: CGFloat(sin(a)) / half)
                let len = hypot(n.dx, n.dy)
                spikes.move(to: base)
                spikes.addLine(to: CGPoint(x: base.x + n.dx / len * r * 0.35, y: base.y + n.dy / len * r * 0.35))
            }
            context.stroke(spikes.applying(t), with: .color(ink.opacity(0.55)), lineWidth: 0.8)
        }
        let shell = Path(ellipseIn: shellRect).applying(t)
        context.fill(shell, with: .color(look.tintColor(default: Color(red: 0.88, green: 0.90, blue: 0.86)).opacity(0.45)))
        drawNucleus(at: CGPoint(x: -r * 0.35, y: 0).applying(t), radius: r * 0.2, in: context)
        context.drawLayer { scales in
            scales.clip(to: shell)
            var plates = Path()
            for row in -3...3 {
                for col in -6...6 {
                    let x = CGFloat(col) * r * 0.3 + (row % 2 == 0 ? 0 : r * 0.15)
                    let y = CGFloat(row) * r * 0.2
                    plates.addEllipse(in: CGRect(x: x - r * 0.17, y: y - r * 0.11, width: r * 0.34, height: r * 0.22))
                }
            }
            scales.fill(plates.applying(t), with: .color(.white.opacity(0.12)))
            scales.stroke(plates.applying(t), with: .color(ink.opacity(0.35)), lineWidth: 0.5)
        }
        context.stroke(shell, with: .color(ink.opacity(0.85)), lineWidth: 1.2)
        // Toothed aperture plates and fine, thread-like pseudopods.
        var teeth = Path()
        for k in -3...3 {
            let y = CGFloat(k) * r * 0.07
            teeth.move(to: CGPoint(x: r * 0.9, y: y - r * 0.03))
            teeth.addLine(to: CGPoint(x: r * 1.06, y: y))
            teeth.addLine(to: CGPoint(x: r * 0.9, y: y + r * 0.03))
        }
        context.stroke(teeth.applying(t), with: .color(ink.opacity(0.7)), lineWidth: 0.7)
        var filopodia = Path()
        for k in 0..<4 {
            let a = (Double(k) - 1.5) * 0.35 + sin(time * 0.7 + Double(k)) * 0.1
            filopodia.move(to: CGPoint(x: r * 1.02, y: 0))
            filopodia.addLine(to: CGPoint(x: r * 1.02 + cos(a) * r * 0.7, y: sin(a) * r * 0.7))
        }
        context.stroke(filopodia.applying(t), with: .color(look.accentColor(default: Color(red: 0.55, green: 0.60, blue: 0.55)).opacity(0.8)), lineWidth: 0.8)
    }

    /// Pinnularia: a boat-shaped diatom with ribbed glass valves and a central raphe.
    private func drawPinnularia(_ particle: Particle, at p: CGPoint, radius r: CGFloat, in context: GraphicsContext) {
        let t = localTransform(p, angle: particle.phase)
        let look = particle.look
        let ribCount = max(4, look.count ?? 15)
        let length = r * 2, w = r * 0.38 / look.elongation
        let valve = Self.valvePath(length: length, width: w, taper: look.taper).applying(t)
        context.fill(valve, with: .color(look.tintColor(default: Color(red: 0.88, green: 0.80, blue: 0.55)).opacity(0.5)))
        // Everything inside stays within the valve, however pointed its ends.
        var inside = context
        inside.clip(to: valve)
        // Two plate-like chloroplasts along the sides.
        for side in [-1.0, 1.0] {
            let band = Path(roundedRect: CGRect(x: -length * 0.4, y: CGFloat(side) * w * 0.22 - w * 0.12, width: length * 0.8, height: w * 0.24),
                            cornerRadius: w * 0.12).applying(t)
            inside.fill(band, with: .color(look.accentColor(default: Color(red: 0.62, green: 0.48, blue: 0.20)).opacity(0.5)))
        }
        // Transverse ribs (costae), slanting towards the centre.
        var ribs = Path()
        for k in -ribCount...ribCount where abs(k) > 1 {
            let x = CGFloat(k) * length / CGFloat(2 * ribCount + 4)
            let slant = CGFloat(k > 0 ? -1 : 1) * w * 0.08
            ribs.move(to: CGPoint(x: x, y: -w * 0.46))
            ribs.addLine(to: CGPoint(x: x + slant, y: -w * 0.12))
            ribs.move(to: CGPoint(x: x, y: w * 0.46))
            ribs.addLine(to: CGPoint(x: x + slant, y: w * 0.12))
        }
        inside.stroke(ribs.applying(t), with: .color(ink.opacity(0.5)), lineWidth: 0.7)
        // Raphe slits, central nodule and end nodules.
        var raphe = Path()
        raphe.move(to: CGPoint(x: -length * 0.45, y: 0))
        raphe.addLine(to: CGPoint(x: -length * 0.04, y: 0))
        raphe.move(to: CGPoint(x: length * 0.04, y: 0))
        raphe.addLine(to: CGPoint(x: length * 0.45, y: 0))
        context.stroke(raphe.applying(t), with: .color(ink.opacity(0.75)), lineWidth: 0.9)
        for x in [-length * 0.45, 0, length * 0.45] {
            let s = x == 0 ? w * 0.12 : w * 0.07
            context.fill(Path(ellipseIn: CGRect(x: x - s, y: -s, width: s * 2, height: s * 2)).applying(t), with: .color(ink.opacity(0.6)))
        }
        context.stroke(valve, with: .color(ink.opacity(0.85)), lineWidth: 1.2)
    }

    /// Keratella: a rotifer in a spiny, plated lorica with a beating ciliary crown.
    private func drawKeratella(_ particle: Particle, at p: CGPoint, radius r: CGFloat, in context: GraphicsContext, time: Double) {
        let t = localTransform(p, angle: particle.heading)
        let look = particle.look
        let lorica = Path { path in
            path.move(to: CGPoint(x: r * 0.6, y: -r * 0.5))
            path.addQuadCurve(to: CGPoint(x: -r * 0.85, y: -r * 0.15), control: CGPoint(x: -r * 0.2, y: -r * 0.75))
            path.addQuadCurve(to: CGPoint(x: -r * 0.85, y: r * 0.15), control: CGPoint(x: -r * 0.95, y: 0))
            path.addQuadCurve(to: CGPoint(x: r * 0.6, y: r * 0.5), control: CGPoint(x: -r * 0.2, y: r * 0.75))
            path.closeSubpath()
        }.applying(t)
        context.fill(lorica, with: .color(look.tintColor(default: Color(red: 0.86, green: 0.74, blue: 0.48)).opacity(0.5)))
        // Gut with what it has eaten, and the chewing jaws (mastax).
        let gut = Path(ellipseIn: CGRect(x: -r * 0.5, y: -r * 0.2, width: r * 0.6, height: r * 0.4)).applying(t)
        context.fill(gut, with: .color(look.accentColor(default: Color(red: 0.45, green: 0.55, blue: 0.30)).opacity(0.25 + 0.08 * Double(particle.meals))))
        let chew = CGFloat(sin(time * 8)) * r * 0.03
        var jaws = Path()
        jaws.move(to: CGPoint(x: r * 0.12, y: -r * 0.1 - chew))
        jaws.addQuadCurve(to: CGPoint(x: r * 0.3, y: 0), control: CGPoint(x: r * 0.3, y: -r * 0.12))
        jaws.move(to: CGPoint(x: r * 0.12, y: r * 0.1 + chew))
        jaws.addQuadCurve(to: CGPoint(x: r * 0.3, y: 0), control: CGPoint(x: r * 0.3, y: r * 0.12))
        context.stroke(jaws.applying(t), with: .color(ink.opacity(0.8)), lineWidth: 1.2)
        // Plates of the lorica.
        var plates = Path()
        plates.move(to: CGPoint(x: -r * 0.7, y: 0))
        plates.addLine(to: CGPoint(x: r * 0.55, y: 0))
        for x in [-0.4, 0.0, 0.35] {
            plates.move(to: CGPoint(x: r * CGFloat(x), y: -r * 0.55))
            plates.addLine(to: CGPoint(x: r * CGFloat(x) + r * 0.12, y: 0))
            plates.addLine(to: CGPoint(x: r * CGFloat(x), y: r * 0.55))
        }
        context.stroke(plates.applying(t), with: .color(ink.opacity(0.35)), lineWidth: 0.6)
        // Front spines (six in Keratella) and a long rear spine.
        var spines = Path()
        let front = max(0, look.count ?? 6)
        for k in 0..<front {
            let y = front == 1 ? 0 : -0.5 + Double(k) / Double(front - 1)
            let outer = k == 0 || k == front - 1
            spines.move(to: CGPoint(x: r * 0.6, y: r * CGFloat(y)))
            spines.addLine(to: CGPoint(x: r * (outer ? 1.05 : 0.82), y: r * CGFloat(y) * (outer ? 1.25 : 1.05)))
        }
        if look.depth > 0 {
            spines.move(to: CGPoint(x: -r * 0.88, y: 0))
            spines.addLine(to: CGPoint(x: -r * (0.88 + 0.62 * look.depth), y: r * 0.06 * look.depth))
        }
        context.stroke(spines.applying(t), with: .color(ink.opacity(0.85)), lineWidth: 1.1)
        context.stroke(lorica, with: .color(ink.opacity(0.85)), lineWidth: 1.2)
        // The "wheel organ": two crowns of beating cilia.
        var cilia = Path()
        for side in [-1.0, 1.0] {
            let c = CGPoint(x: r * 0.66, y: CGFloat(side) * r * 0.2)
            for k in 0..<12 {
                let a = Double(k) / 12 * 2 * .pi + time * 6 * side
                cilia.move(to: CGPoint(x: c.x + cos(a) * r * 0.12, y: c.y + sin(a) * r * 0.12))
                cilia.addLine(to: CGPoint(x: c.x + cos(a) * r * 0.2, y: c.y + sin(a) * r * 0.2))
            }
        }
        context.stroke(cilia.applying(t), with: .color(ink.opacity(0.5)), lineWidth: 0.6)
    }

    /// Tardigrade, with the anatomy of fluorescence images of a eutardigrade and
    /// the colours of a bright-field light microscope: a plump, glassy cuticle with thick transverse folds, three pairs of stubby
    /// lobed legs along the sides and a fourth pair pointing backwards to form a
    /// forked rear, each leg ending in a cluster of hooked double claws. Inside:
    /// the buccal apparatus (mouth ring, stylets and their supports, buccal tube,
    /// muscular pharyngeal bulb with placoids), the oesophagus, a red-orange
    /// midgut, orange storage cells, small granules and the gonad.
    private func drawTardigrade(_ particle: Particle, at p: CGPoint, radius r: CGFloat, in context: GraphicsContext, time: Double) {
        // A gentle lumbering sway while walking.
        // Tun state (0 = active, 1 = a dried-up, dormant barrel).
        let tun = CGFloat(particle.contraction)
        let sway = 0.035 * sin(time * 1.3 + particle.phase) * (1 - Double(tun))
        let t = localTransform(p, angle: particle.heading + sway)
        // Hydrostatic skeleton: the fluid-filled body keeps its volume, so as the
        // stride passes along it each segment bunches up and fattens, then stretches thin.
        let squash = Self.tardigradeSquash(radius: r, time: time, phase: particle.phase, tun: Double(tun))
        let seed = Int(particle.phase * 1000)
        // Bright-field colours: a glassy, straw-coloured cuticle over an amber,
        // granular body packed with storage cells and dark gut contents.
        let cuticle = Color(red: 0.84, green: 0.80, blue: 0.58)
        let cuticleEdge = Color(red: 0.34, green: 0.27, blue: 0.13)
        let amber = Color(red: 0.62, green: 0.46, blue: 0.18)

        // Body half-width along the axis (x = -0.8 rear … 1.0 head).
        func halfWidth(_ x: CGFloat) -> CGFloat { 0.42 * (1 - 0.38 * x * x) }

        // Legs: slow metachronal wave travelling from the rear legs forwards,
        // the two sides half a cycle apart.
        let gait = time * 1.6 + particle.phase
        struct Leg { var base: CGPoint; var tip: CGPoint; var width: CGFloat }
        var legList: [Leg] = []
        for (k, x) in [0.48, 0.14, -0.22].enumerated() {
            for side in [-1.0, 1.0] {
                let s = CGFloat(side)
                let swing = CGFloat(sin(gait - Double(k) * 0.9 + (side > 0 ? .pi : 0))) * (1 - tun)
                let lift = max(0, swing)   // legs bulge out a little while swinging forwards
                let base = CGPoint(x: r * CGFloat(x), y: s * r * halfWidth(CGFloat(x)) * 0.78)
                var tip = CGPoint(x: base.x + swing * r * 0.06,
                                  y: s * r * (halfWidth(CGFloat(x)) + 0.04 + 0.025 * lift))
                // In a tun the legs are pulled into the body.
                tip = CGPoint(x: base.x + (tip.x - base.x) * (1 - 0.8 * tun), y: base.y + (tip.y - base.y) * (1 - 0.8 * tun))
                legList.append(Leg(base: base, tip: tip, width: r * 0.15 * (1 - 0.4 * tun)))
            }
        }
        // Fourth pair: pointing backwards, forming the forked tail end.
        for side in [-1.0, 1.0] {
            let s = CGFloat(side)
            let swing = CGFloat(sin(gait + 1.2 + (side > 0 ? .pi : 0))) * (1 - tun)
            let base = CGPoint(x: -r * 0.66, y: s * r * 0.15)
            let tip = CGPoint(x: -r * (0.95 + 0.025 * swing), y: s * r * (0.25 + 0.015 * swing))
            legList.append(Leg(base: base,
                               tip: CGPoint(x: base.x + (tip.x - base.x) * (1 - 0.8 * tun), y: base.y + (tip.y - base.y) * (1 - 0.8 * tun)),
                               width: r * 0.15 * (1 - 0.4 * tun)))
        }

        // Leg lobes and their claws (drawn first so the trunk overlaps the bases).
        var lobes = Path(), claws = Path()
        for leg in legList {
            let dx = leg.tip.x - leg.base.x, dy = leg.tip.y - leg.base.y
            let len = max(hypot(dx, dy), 0.001)
            let ux = dx / len, uy = dy / len          // along the leg
            let nx = -uy, ny = ux                      // across the leg
            let w = leg.width / 2
            // A tapered, rounded lobe.
            var lobe = Path()
            lobe.move(to: CGPoint(x: leg.base.x + nx * w, y: leg.base.y + ny * w))
            lobe.addQuadCurve(to: CGPoint(x: leg.tip.x + nx * w * 0.7, y: leg.tip.y + ny * w * 0.7),
                              control: CGPoint(x: leg.base.x + dx * 0.5 + nx * w * 1.25, y: leg.base.y + dy * 0.5 + ny * w * 1.25))
            lobe.addQuadCurve(to: CGPoint(x: leg.tip.x - nx * w * 0.7, y: leg.tip.y - ny * w * 0.7),
                              control: CGPoint(x: leg.tip.x + ux * w * 0.9, y: leg.tip.y + uy * w * 0.9))
            lobe.addQuadCurve(to: CGPoint(x: leg.base.x - nx * w, y: leg.base.y - ny * w),
                              control: CGPoint(x: leg.base.x + dx * 0.5 - nx * w * 1.25, y: leg.base.y + dy * 0.5 - ny * w * 1.25))
            lobe.closeSubpath()
            lobes.addPath(lobe)
            // Two double claws per leg, each a long and a short hooked branch.
            for c in [-1.0, 1.0] {
                let root = CGPoint(x: leg.tip.x + ux * w * 0.3 + nx * w * 0.35 * CGFloat(c),
                                   y: leg.tip.y + uy * w * 0.3 + ny * w * 0.35 * CGFloat(c))
                for (branch, length) in [(0.0, 0.075), (0.55, 0.045)] {
                    let spread = CGFloat(c) * (0.35 + CGFloat(branch))
                    let end = CGPoint(x: root.x + (ux + nx * spread) * r * CGFloat(length),
                                      y: root.y + (uy + ny * spread) * r * CGFloat(length))
                    claws.move(to: root)
                    claws.addQuadCurve(to: CGPoint(x: end.x - nx * CGFloat(c) * r * 0.018 - ux * r * 0.012,
                                                   y: end.y - ny * CGFloat(c) * r * 0.018 - uy * r * 0.012),
                                       control: end)
                }
            }
        }
        let lobePath = lobes.applying(t, squash: squash)
        // Legs: pale and glassy, with a little granular tissue inside.
        context.fill(lobePath, with: .color(cuticle.opacity(0.45)))
        context.fill(lobePath, with: .color(amber.opacity(0.12)))
        context.stroke(lobePath, with: .color(cuticleEdge.opacity(0.7)), lineWidth: 1)
        context.stroke(claws.applying(t, squash: squash), with: .color(Color(red: 0.22, green: 0.15, blue: 0.08).opacity(0.9 * Double(1 - tun))),
                       style: StrokeStyle(lineWidth: max(0.6, r * 0.008), lineCap: .round))

        // Trunk outline: segments bulge between the transverse folds.
        let folds: [CGFloat] = [0.64, 0.32, 0.02, -0.3, -0.56]
        let edges: [CGFloat] = [-0.8] + folds.reversed() + [0.64]
        var body = Path()
        body.move(to: CGPoint(x: -r * 0.8, y: -r * halfWidth(-0.8) * 0.8))
        for k in 1..<edges.count {
            let a = edges[k - 1], b = edges[k]
            let pinch: CGFloat = 0.93
            body.addQuadCurve(to: CGPoint(x: r * b, y: -r * halfWidth(b) * pinch),
                              control: CGPoint(x: r * (a + b) / 2, y: -r * halfWidth((a + b) / 2) * 1.1))
        }
        // The rounded head.
        body.addCurve(to: CGPoint(x: r * 1.0, y: 0),
                      control1: CGPoint(x: r * 0.82, y: -r * halfWidth(0.64)),
                      control2: CGPoint(x: r * 1.0, y: -r * 0.2))
        body.addCurve(to: CGPoint(x: r * 0.64, y: r * halfWidth(0.64) * 0.93),
                      control1: CGPoint(x: r * 1.0, y: r * 0.2),
                      control2: CGPoint(x: r * 0.82, y: r * halfWidth(0.64)))
        for k in stride(from: edges.count - 1, to: 0, by: -1) {
            let a = edges[k], b = edges[k - 1]
            let pinch: CGFloat = k == 1 ? 0.8 : 0.93
            body.addQuadCurve(to: CGPoint(x: r * b, y: r * halfWidth(b) * pinch),
                              control: CGPoint(x: r * (a + b) / 2, y: r * halfWidth((a + b) / 2) * 1.1))
        }
        // The rear end, notched between the fourth pair of legs.
        body.addQuadCurve(to: CGPoint(x: -r * 0.72, y: 0), control: CGPoint(x: -r * 0.9, y: r * 0.1))
        body.addQuadCurve(to: CGPoint(x: -r * 0.8, y: -r * halfWidth(-0.8) * 0.8), control: CGPoint(x: -r * 0.9, y: -r * 0.1))
        body.closeSubpath()
        let bodyPath = body.applying(t, squash: squash)
        context.fill(bodyPath, with: .color(cuticle.opacity(0.4)))
        // A tun loses most of its water: darker, denser and waxy.
        if tun > 0.01 { context.fill(bodyPath, with: .color(amber.opacity(0.3 * Double(tun)))) }
        // The amber body cavity, packed with bubbly storage cells.
        let cavity = Path(ellipseIn: CGRect(x: -r * 0.72, y: -r * 0.31, width: r * 1.52, height: r * 0.62)).applying(t, squash: squash)
        context.fill(cavity, with: .color(amber.opacity(0.45)))
        context.drawLayer { tissue in
            tissue.clip(to: cavity)
            var cells = Path(), glints = Path()
            let count = r > 40 ? 90 : 45
            for k in 0..<count {
                let x = -0.72 + CGFloat(cellHash(k + seed, 81)) * 1.5
                let y = (CGFloat(cellHash(k + seed, 82)) - 0.5) * 0.62
                let s = 0.022 + CGFloat(cellHash(k + seed, 83)) * 0.03
                cells.addEllipse(in: CGRect(x: r * (x - s), y: r * (y - s), width: r * s * 2, height: r * s * 1.8))
                glints.addEllipse(in: CGRect(x: r * (x - s * 0.5), y: r * (y - s * 0.6), width: r * s * 0.6, height: r * s * 0.5))
            }
            // Warp each path once (the squash is computed point by point) and reuse it.
            let cellPath = cells.applying(t, squash: squash)
            tissue.fill(cellPath, with: .color(Color(red: 0.78, green: 0.60, blue: 0.28).opacity(0.45)))
            tissue.stroke(cellPath, with: .color(Color(red: 0.38, green: 0.26, blue: 0.10).opacity(0.45)), lineWidth: 0.5)
            tissue.fill(glints.applying(t, squash: squash), with: .color(Color(red: 0.98, green: 0.95, blue: 0.80).opacity(0.45)))
        }

        // Leg "pockets": each leg's muscles and claw glands show through the cuticle.
        var pockets = Path()
        for leg in legList.prefix(6) {
            let c = CGPoint(x: leg.base.x, y: leg.base.y * 0.82)
            pockets.addEllipse(in: CGRect(x: c.x - r * 0.1, y: c.y - r * 0.08, width: r * 0.2, height: r * 0.16))
        }
        let pocketPath = pockets.applying(t, squash: squash)
        context.fill(pocketPath, with: .color(amber.opacity(0.15)))
        context.stroke(pocketPath, with: .color(Color(red: 0.95, green: 0.92, blue: 0.78).opacity(0.6)), lineWidth: 0.9)

        // Midgut: dark brown food snaking along the middle of the body,
        // darker and fuller after a meal.
        let fed = min(1, 0.55 + 0.12 * Double(particle.meals))
        var gut = Path()
        for k in 0...30 {
            let u = CGFloat(k) / 30
            let x = 0.3 - u * 1.0
            let y = 0.03 + 0.06 * sin(Double(u) * 13 + Double(seed % 7)) + 0.02 * (CGFloat(cellHash(k + seed, 42)) - 0.5)
            if k == 0 { gut.move(to: CGPoint(x: r * x, y: r * y)) } else { gut.addLine(to: CGPoint(x: r * x, y: r * y)) }
        }
        let gutPath = gut.applying(t, squash: squash)
        context.stroke(gutPath, with: .color(Color(red: 0.42, green: 0.26, blue: 0.10).opacity(0.5 * fed)),
                       style: StrokeStyle(lineWidth: r * 0.08, lineCap: .round, lineJoin: .round))
        context.stroke(gutPath, with: .color(Color(red: 0.22, green: 0.12, blue: 0.05).opacity(0.75 * fed)),
                       style: StrokeStyle(lineWidth: r * 0.035, lineCap: .round, lineJoin: .round))

        // Storage cells (orange, rounded) drifting in the body cavity around the gut.
        var storage = Path(), granules = Path(), yellowish = Path()
        for k in 0..<22 {
            let x = -0.5 + CGFloat(cellHash(k + seed, 31)) * 0.75
            let y = (CGFloat(cellHash(k + seed, 32)) - 0.5) * 0.46
            let drift = CGFloat(sin(time * 0.5 + Double(k))) * 0.008
            let s = 0.03 + CGFloat(cellHash(k + seed, 33)) * 0.025
            let rect = CGRect(x: r * (x + drift - s), y: r * (y - s), width: r * s * 2, height: r * s * 1.8)
            if k % 5 == 0 { yellowish.addEllipse(in: rect) } else { storage.addEllipse(in: rect) }
        }
        for k in 0..<34 {
            let x = -0.58 + CGFloat(cellHash(k + seed, 34)) * 0.95
            let y = (CGFloat(cellHash(k + seed, 35)) - 0.5) * 0.5
            let s = 0.008 + CGFloat(cellHash(k + seed, 36)) * 0.01
            granules.addRect(CGRect(x: r * (x - s), y: r * (y - s), width: r * s * 2, height: r * s * 2))
        }
        let storagePath = storage.applying(t, squash: squash)
        context.fill(storagePath, with: .color(Color(red: 0.82, green: 0.56, blue: 0.20).opacity(0.75)))
        context.stroke(storagePath, with: .color(Color(red: 0.40, green: 0.26, blue: 0.08).opacity(0.5)), lineWidth: 0.5)
        context.fill(yellowish.applying(t, squash: squash), with: .color(Color(red: 0.70, green: 0.66, blue: 0.22).opacity(0.7)))
        // Bits of green algae it has sucked out.
        context.fill(granules.applying(t, squash: squash), with: .color(Color(red: 0.42, green: 0.62, blue: 0.18).opacity(0.75)))

        // Gonad: a folded organ above the rear of the gut.
        var gonad = Path()
        for k in 0..<5 {
            let a = Double(k) * 1.3
            gonad.addEllipse(in: CGRect(x: -r * 0.6 + cos(a) * r * 0.04, y: -r * 0.05 + sin(a) * r * 0.04,
                                        width: r * 0.09, height: r * 0.08))
        }
        let gonadPath = gonad.applying(t, squash: squash)
        context.fill(gonadPath, with: .color(Color(red: 0.66, green: 0.44, blue: 0.30).opacity(0.4)))
        context.stroke(gonadPath, with: .color(cuticleEdge.opacity(0.45)), lineWidth: 0.6)

        // Buccal apparatus. Stylet supports: two cuticular wings beside the tube.
        var supports = Path()
        for side in [-1.0, 1.0] {
            let s = CGFloat(side)
            supports.move(to: CGPoint(x: r * 0.9, y: s * r * 0.03))
            supports.addQuadCurve(to: CGPoint(x: r * 0.7, y: s * r * 0.17), control: CGPoint(x: r * 0.86, y: s * r * 0.16))
            supports.addQuadCurve(to: CGPoint(x: r * 0.8, y: s * r * 0.02), control: CGPoint(x: r * 0.72, y: s * r * 0.06))
            supports.closeSubpath()
        }
        context.fill(supports.applying(t, squash: squash), with: .color(Color(red: 0.45, green: 0.36, blue: 0.20).opacity(0.5)))
        // Stylets: needle-like, protruding a little in rhythm with feeding.
        let pierce = CGFloat(max(0, sin(time * 2.2 + particle.phase))) * r * 0.03
        var stylets = Path()
        for side in [-1.0, 1.0] {
            stylets.move(to: CGPoint(x: r * 0.72, y: CGFloat(side) * r * 0.1))
            stylets.addLine(to: CGPoint(x: r * 0.97 + pierce, y: CGFloat(side) * r * 0.012))
        }
        context.stroke(stylets.applying(t, squash: squash), with: .color(Color(red: 0.20, green: 0.14, blue: 0.08).opacity(0.85)), lineWidth: 0.9)
        // Buccal tube to the pharynx.
        var tube = Path()
        tube.move(to: CGPoint(x: r * 0.95, y: 0))
        tube.addLine(to: CGPoint(x: r * 0.52, y: r * 0.02))
        context.stroke(tube.applying(t, squash: squash), with: .color(Color(red: 0.50, green: 0.42, blue: 0.24).opacity(0.85)),
                       lineWidth: max(1, r * 0.022))
        // Mouth ring: a crown of small orange lobes.
        var mouth = Path()
        for k in 0..<8 {
            let a = Double(k) / 8 * 2 * .pi
            mouth.addEllipse(in: CGRect(x: r * 0.94 + cos(a) * r * 0.035 - r * 0.018, y: sin(a) * r * 0.035 - r * 0.018,
                                        width: r * 0.036, height: r * 0.036))
        }
        context.fill(mouth.applying(t, squash: squash), with: .color(Color(red: 0.86, green: 0.76, blue: 0.48).opacity(0.9)))
        context.stroke(mouth.applying(t, squash: squash), with: .color(cuticleEdge.opacity(0.6)), lineWidth: 0.5)
        // Pharyngeal bulb, pumping, with two rows of rod-shaped placoids.
        let pump = 1 + 0.06 * CGFloat(sin(time * 4.4 + particle.phase))
        let bulbRect = CGRect(x: r * 0.36, y: r * (0.02 - 0.065 * pump), width: r * 0.18, height: r * 0.13 * pump)
        let bulb = Path(ellipseIn: bulbRect).applying(t, squash: squash)
        context.fill(bulb, with: .color(Color(red: 0.92, green: 0.88, blue: 0.70).opacity(0.75)))
        context.stroke(bulb, with: .color(cuticleEdge.opacity(0.8)), lineWidth: 0.9)
        var placoids = Path()
        for row in [-1.0, 1.0] {
            for k in 0..<3 {
                placoids.addRoundedRect(in: CGRect(x: r * (0.385 + 0.045 * CGFloat(k)), y: r * (0.02 + CGFloat(row) * 0.028 - 0.012),
                                                   width: r * 0.035, height: r * 0.024),
                                        cornerSize: CGSize(width: r * 0.01, height: r * 0.01))
            }
        }
        context.fill(placoids.applying(t, squash: squash), with: .color(Color(red: 0.36, green: 0.27, blue: 0.10).opacity(0.85)))
        // Oesophagus: a thin tube curving from the bulb back to the midgut.
        var oesophagus = Path()
        oesophagus.move(to: CGPoint(x: r * 0.36, y: r * 0.03))
        oesophagus.addCurve(to: CGPoint(x: r * 0.12, y: r * 0.05),
                            control1: CGPoint(x: r * 0.28, y: r * 0.06),
                            control2: CGPoint(x: r * 0.22, y: r * 0.14))
        context.stroke(oesophagus.applying(t, squash: squash), with: .color(Color(red: 0.45, green: 0.33, blue: 0.15).opacity(0.75)),
                       lineWidth: max(0.8, r * 0.016))
        // Eye spots.
        for side in [-1.0, 1.0] {
            let eye = CGPoint(x: r * 0.8, y: CGFloat(side) * r * 0.2).applying(t, squash: squash)
            let e = max(1.2, r * 0.016)
            context.fill(Path(ellipseIn: CGRect(x: eye.x - e, y: eye.y - e, width: e * 2, height: e * 2)),
                         with: .color(Color(red: 0.12, green: 0.08, blue: 0.05).opacity(0.9)))
        }

        // Transverse cuticle folds: thick translucent bands with a sharp crease.
        var foldPath = Path()
        for x in folds {
            let w = halfWidth(x) * 0.88
            foldPath.move(to: CGPoint(x: r * x, y: -r * w))
            foldPath.addQuadCurve(to: CGPoint(x: r * x, y: r * w), control: CGPoint(x: r * (x + 0.07), y: 0))
        }
        let foldShape = foldPath.applying(t, squash: squash)
        context.stroke(foldShape, with: .color(Color(red: 0.95, green: 0.92, blue: 0.80).opacity(0.35)),
                       lineWidth: max(1.5, r * 0.045))
        context.stroke(foldShape, with: .color(cuticleEdge.opacity(0.55)), lineWidth: 0.8)
        // A tun's cuticle is crumpled into many fine wrinkles.
        if tun > 0.05 {
            var wrinkles = Path()
            for k in 0..<18 {
                let x = -0.75 + CGFloat(k) * 0.09 + CGFloat(cellHash(k + seed, 91) - 0.5) * 0.03
                let w = halfWidth(x) * (0.6 + 0.3 * CGFloat(cellHash(k + seed, 92)))
                wrinkles.move(to: CGPoint(x: r * x, y: -r * w))
                wrinkles.addQuadCurve(to: CGPoint(x: r * (x + 0.02), y: r * w),
                                      control: CGPoint(x: r * (x + 0.05 * CGFloat(cellHash(k + seed, 93) - 0.5)), y: 0))
            }
            context.stroke(wrinkles.applying(t, squash: squash), with: .color(cuticleEdge.opacity(0.5 * Double(tun))), lineWidth: 0.6)
        }
        // Bright phase rim of the cuticle.
        context.stroke(bodyPath, with: .color(Color(red: 0.97, green: 0.95, blue: 0.86).opacity(0.55)), lineWidth: max(2, r * 0.035))
        context.stroke(bodyPath, with: .color(cuticleEdge.opacity(0.9)), lineWidth: 1.1)
    }

    /// Nematode: a slender roundworm wriggling with a travelling wave.
    private func drawNematode(_ particle: Particle, at p: CGPoint, radius r: CGFloat, in context: GraphicsContext, time: Double) {
        let t = localTransform(p, angle: particle.heading)
        let look = particle.look
        let n = 40, base = r * 0.09 / look.elongation
        let centre = Self.nematodeSpine(radius: r, time: time, phase: particle.phase, segments: n)
        var left: [CGPoint] = [], right: [CGPoint] = []
        // Hydrostatic skeleton: the body bulges where it bends and thins where it
        // runs straight, keeping its volume.
        let bulge = Self.nematodeBulge(centre)
        for k in 0...n {
            let u = CGFloat(k) / CGFloat(n)
            let a = centre[max(0, k - 1)], b = centre[min(n, k + 1)]
            let dx = b.x - a.x, dy = b.y - a.y, len = max(hypot(dx, dy), 0.001)
            let width = base * bulge[k] * pow(min(1, u * 6), 0.8) * pow(min(1, (1 - u) * 14 + 0.25), 0.5)
            left.append(CGPoint(x: centre[k].x - dy / len * width, y: centre[k].y + dx / len * width))
            right.append(CGPoint(x: centre[k].x + dy / len * width, y: centre[k].y - dx / len * width))
        }
        let body = Path { path in
            path.addLines(left + right.reversed())
            path.closeSubpath()
        }.applying(t)
        context.fill(body, with: .color(look.tintColor(default: Color(red: 0.90, green: 0.88, blue: 0.80)).opacity(0.75)))
        // Gut, and the pharynx with its bulb near the head.
        var gut = Path()
        gut.addLines(Array(centre[4...28]))
        context.stroke(gut.applying(t), with: .color(look.accentColor(default: Color(red: 0.55, green: 0.45, blue: 0.30)).opacity(0.3 + 0.07 * Double(particle.meals))),
                       lineWidth: base * 0.7)
        var pharynx = Path()
        pharynx.addLines(Array(centre[31...n]))
        context.stroke(pharynx.applying(t), with: .color(ink.opacity(0.5)), lineWidth: 0.8)
        let bulb = centre[32].applying(t)
        context.stroke(Path(ellipseIn: CGRect(x: bulb.x - base * 0.6, y: bulb.y - base * 0.6, width: base * 1.2, height: base * 1.2)),
                       with: .color(ink.opacity(0.6)), lineWidth: 0.7)
        context.stroke(body, with: .color(ink.opacity(0.8)), lineWidth: 1)
    }

    /// Vorticella: a bell on a stalk anchored at `p`; the stalk coils up when disturbed.
    private func drawVorticella(_ particle: Particle, at p: CGPoint, radius r: CGFloat, in context: GraphicsContext, time: Double) {
        let c = CGFloat(particle.contraction)
        let look = particle.look
        let dir = CGVector(dx: cos(particle.phase), dy: sin(particle.phase))
        let normal = CGVector(dx: -dir.dy, dy: dir.dx)
        let length = r * 3 * (1 - 0.75 * c)
        // Stalk: gently curved when stretched, a tight zigzag coil when contracted.
        var stalk = Path()
        for k in 0...60 {
            let u = CGFloat(k) / 60
            let wiggle = sin(Double(u) * 60) * Double(r * 0.22 * c) + sin(Double(u) * 3 + time * 0.3) * Double(r * 0.08)
            let q = CGPoint(x: p.x + dir.dx * length * u + normal.dx * CGFloat(wiggle),
                            y: p.y + dir.dy * length * u + normal.dy * CGFloat(wiggle))
            if k == 0 { stalk.move(to: q) } else { stalk.addLine(to: q) }
        }
        context.stroke(stalk, with: .color(ink.opacity(0.75)), lineWidth: 1.4)
        context.fill(Path(ellipseIn: CGRect(x: p.x - 3, y: p.y - 3, width: 6, height: 6)), with: .color(ink.opacity(0.6)))
        // Bell, rounding up and closing its rim while contracted.
        let base = CGPoint(x: p.x + dir.dx * length, y: p.y + dir.dy * length)
        let t = localTransform(base, angle: particle.phase)
        let reach = r * 1.6 * (1 - 0.35 * c), rim = r * 0.9 * (1 - 0.5 * c)
        let bell = Path { path in
            path.move(to: CGPoint(x: 0, y: -r * 0.15))
            path.addQuadCurve(to: CGPoint(x: reach, y: -rim), control: CGPoint(x: reach * 0.55, y: -r * 0.2))
            path.addQuadCurve(to: CGPoint(x: reach, y: rim), control: CGPoint(x: reach * 1.15, y: 0))
            path.addQuadCurve(to: CGPoint(x: 0, y: r * 0.15), control: CGPoint(x: reach * 0.55, y: r * 0.2))
            path.closeSubpath()
        }.applying(t)
        context.fill(bell, with: .color(look.tintColor(default: Color(red: 0.82, green: 0.86, blue: 0.84)).opacity(0.65)))
        // C-shaped macronucleus, contractile vacuole and food vacuoles.
        var macro = Path()
        macro.addArc(center: CGPoint(x: reach * 0.55, y: 0), radius: r * 0.38, startAngle: .degrees(60), endAngle: .degrees(300), clockwise: false)
        context.stroke(macro.applying(t), with: .color(look.accentColor(default: Color(red: 0.55, green: 0.48, blue: 0.75)).opacity(0.6)),
                       style: StrokeStyle(lineWidth: r * 0.14, lineCap: .round))
        drawContractileVacuole(at: CGPoint(x: reach * 0.75, y: r * 0.35).applying(t), radius: r * 0.12, phase: particle.phase,
                               time: time, canals: false, in: context)
        for k in 0..<particle.meals {
            let q = CGPoint(x: reach * (0.35 + 0.12 * CGFloat(k % 3)), y: r * (CGFloat(k % 2) * 0.3 - 0.15)).applying(t)
            context.fill(Path(ellipseIn: CGRect(x: q.x - r * 0.09, y: q.y - r * 0.09, width: r * 0.18, height: r * 0.18)),
                         with: .color(Color(red: 0.60, green: 0.55, blue: 0.70).opacity(0.7)))
        }
        context.stroke(bell, with: .color(ink.opacity(0.8)), lineWidth: 1.1)
        // Ring of beating cilia around the open rim.
        if c < 0.5 {
            var cilia = Path()
            let ciliaCount = max(3, look.count ?? 14)
            for k in 0..<ciliaCount {
                let y = -rim + 2 * rim * CGFloat(k) / CGFloat(ciliaCount - 1)
                let beat = CGFloat(sin(time * 12 - Double(k) * 0.6)) * r * 0.06
                cilia.move(to: CGPoint(x: reach * 1.05, y: y))
                cilia.addLine(to: CGPoint(x: reach * 1.05 + r * 0.22, y: y + beat))
            }
            context.stroke(cilia.applying(t), with: .color(ink.opacity(0.5 * (1 - Double(c) * 2))), lineWidth: 0.6)
        }
    }

    /// The player's rod-shaped bacterium, drawn with its real parts: cell
    /// wall, membrane with respiration proteins, nucleoid, plasmids,
    /// ribosomes, storage granules and the flagellar motor, plus whatever it
    /// is digesting or pumping out at the moment.
    private func drawCell(in context: GraphicsContext, time: Double) {
        let p = screen(world.cellPosition)
        let length = MicrobeWorld.cellLength, width = MicrobeWorld.cellWidth
        let half = length / 2, wall: CGFloat = 4
        let toScreen = CGAffineTransform(rotationAngle: world.heading).concatenating(CGAffineTransform(translationX: p.x, y: p.y))
        func at(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y).applying(toScreen) }
        let swimming = min(1, Double(world.speed) / 120)

        // Flagellum: a helical wave from the rear pole, faster when swimming hard.
        var flagellum = Path()
        let wave = time * (6 + 18 * swimming)
        for k in 0...36 {
            let s = CGFloat(k) * 3.2
            let amp = 7 * CGFloat(k) / 36
            let point = CGPoint(x: -half - s, y: CGFloat(sin(wave - Double(k) * 0.45)) * amp)
            if k == 0 { flagellum.move(to: point) } else { flagellum.addLine(to: point) }
        }
        context.stroke(flagellum.applying(toScreen), with: .color(.black.opacity(0.55)), lineWidth: 1.4)

        // Cell wall: a mesh of peptidoglycan around the membrane.
        let outer = Path(roundedRect: CGRect(x: -half, y: -width / 2, width: length, height: width), cornerRadius: width / 2)
        let middle = Path(roundedRect: CGRect(x: -half + wall / 2, y: -width / 2 + wall / 2, width: length - wall, height: width - wall),
                          cornerRadius: width / 2 - wall / 2)
        let membrane = Path(roundedRect: CGRect(x: -half + wall, y: -width / 2 + wall, width: length - wall * 2, height: width - wall * 2),
                            cornerRadius: width / 2 - wall)
        context.fill(outer.applying(toScreen), with: .color(Color(red: 0.62, green: 0.70, blue: 0.45).opacity(0.6)))
        context.stroke(middle.applying(toScreen), with: .color(Color(red: 0.35, green: 0.42, blue: 0.20).opacity(0.65)),
                       style: StrokeStyle(lineWidth: wall, dash: [1.2, 1.6]))
        context.stroke(outer.applying(toScreen), with: .color(.black.opacity(0.75)), lineWidth: 1.4)
        let health = world.health
        context.fill(membrane.applying(toScreen), with: .color(Color(red: 0.84 - 0.12 * health, green: 0.90, blue: 0.78).opacity(0.9)))
        context.stroke(membrane.applying(toScreen), with: .color(Color(red: 0.25, green: 0.30, blue: 0.40).opacity(0.8)), lineWidth: 1)

        // Cytoplasm contents, clipped to the membrane.
        context.drawLayer { inside in
            inside.clip(to: membrane.applying(toScreen))
            // Ribosomes, jiggling with Brownian motion.
            var ribosomes = Path()
            for k in 0..<50 {
                let x = (CGFloat(cellHash(k, 71)) - 0.5) * (length - 12) + CGFloat(sin(time * 3 + Double(k))) * 0.6
                let y = (CGFloat(cellHash(k, 72)) - 0.5) * (width - 10) + CGFloat(cos(time * 2.6 + Double(k))) * 0.6
                ribosomes.addEllipse(in: CGRect(x: x - 1.1, y: y - 1.1, width: 2.2, height: 2.2))
            }
            inside.fill(ribosomes.applying(toScreen), with: .color(Color(red: 0.45, green: 0.30, blue: 0.50).opacity(0.6)))
            // Nucleoid: one long, tangled loop of DNA.
            var dna = Path()
            for k in 0...140 {
                let a = Double(k) / 140 * 2 * .pi
                let wobble = 1 + 0.35 * sin(7 * a + time * 0.4) + 0.2 * sin(13 * a - time * 0.3)
                let q = CGPoint(x: CGFloat(cos(a) * wobble) * length * 0.2,
                                y: CGFloat(sin(a) * wobble) * width * 0.18 + CGFloat(sin(a * 11 + time * 0.5)) * 2)
                if k == 0 { dna.move(to: q) } else { dna.addLine(to: q) }
            }
            inside.stroke(dna.applying(toScreen), with: .color(Color(red: 0.30, green: 0.30, blue: 0.78).opacity(0.75)), lineWidth: 1)
            // Two plasmids: small extra rings of DNA.
            for (k, x) in [length * 0.28, -length * 0.3].enumerated() {
                let c = CGPoint(x: x, y: CGFloat(k == 0 ? -1 : 1) * width * 0.15)
                inside.stroke(Path(ellipseIn: CGRect(x: c.x - 3, y: c.y - 2.2, width: 6, height: 4.4)).applying(toScreen),
                              with: .color(Color(red: 0.55, green: 0.40, blue: 0.85).opacity(0.85)), lineWidth: 0.9)
            }
            // Storage granules: the energy reserve, packed towards both poles.
            let granules = Int((world.energy * 8).rounded())
            var stores = Path()
            for k in 0..<granules {
                let side: CGFloat = k % 2 == 0 ? 1 : -1
                let x = side * (half - wall - 7 - CGFloat(k / 2) * 5)
                let y = (CGFloat(cellHash(k, 73)) - 0.5) * width * 0.4
                stores.addEllipse(in: CGRect(x: x - 2.6, y: y - 2.6, width: 5.2, height: 5.2))
            }
            inside.fill(stores.applying(toScreen), with: .color(Color(red: 0.90, green: 0.62, blue: 0.20).opacity(0.85)))
            inside.stroke(stores.applying(toScreen), with: .color(.black.opacity(0.35)), lineWidth: 0.5)
        }

        // Respiration proteins in the membrane: they glow while making ATP.
        let respiring = world.processes.filter { $0.kind == .food && $0.progress >= 2.5 }.count
        let glow = min(1, Double(respiring))
        let complexes: [CGPoint] = (0..<10).map { (k: Int) -> CGPoint in
            let x: CGFloat = -half * 0.6 + CGFloat(k / 2) * length * 0.15
            let side: CGFloat = k % 2 == 0 ? -1 : 1
            return CGPoint(x: x, y: side * (width / 2 - wall))
        }
        for (k, c) in complexes.enumerated() {
            let lit = glow * (0.6 + 0.4 * sin(time * 8 + Double(k)))
            let box = Path(roundedRect: CGRect(x: c.x - 3, y: c.y - 2, width: 6, height: 4), cornerRadius: 1.2).applying(toScreen)
            if lit > 0 {
                let q = at(c.x, c.y)
                context.fill(Path(ellipseIn: CGRect(x: q.x - 6, y: q.y - 6, width: 12, height: 12)), with: .color(Color.yellow.opacity(0.45 * lit)))
            }
            context.fill(box, with: .color(lit > 0 ? Color(red: 1, green: 0.85, blue: 0.25) : Color(red: 0.45, green: 0.50, blue: 0.62)))
            context.stroke(box, with: .color(.black.opacity(0.5)), lineWidth: 0.5)
        }

        // Flagellar motor at the rear pole, with protons streaming in while swimming.
        let motor = at(-half + wall, 0)
        for (radius, alpha) in [(4.0, 0.7), (2.2, 0.9)] {
            context.stroke(Path(ellipseIn: CGRect(x: motor.x - radius, y: motor.y - radius, width: radius * 2, height: radius * 2)),
                           with: .color(Color.red.opacity(alpha)), lineWidth: 0.9)
        }
        let spin = time * (2 + 25 * swimming)
        var spoke = Path()
        spoke.move(to: CGPoint(x: motor.x + cos(spin) * 3.6, y: motor.y + sin(spin) * 3.6))
        spoke.addLine(to: CGPoint(x: motor.x - cos(spin) * 3.6, y: motor.y - sin(spin) * 3.6))
        context.stroke(spoke, with: .color(.red), lineWidth: 0.8)
        if swimming > 0.2 {
            for k in 0..<4 {
                let u = CGFloat((time * 1.5 + Double(k) / 4).truncatingRemainder(dividingBy: 1))
                let q = at(-half - 10 + 14 * u, (CGFloat(k) - 1.5) * 4 * (1 - u))
                context.fill(Path(ellipseIn: CGRect(x: q.x - 1.3, y: q.y - 1.3, width: 2.6, height: 2.6)), with: .color(.red.opacity(0.8)))
            }
        }

        for process in world.processes {
            drawProcess(process, complexes: complexes, half: half, width: width, at: at, time: time, in: context)
        }
    }

    /// One digestion, detox or export pipeline, in the cell's own coordinates.
    private func drawProcess(_ process: CellProcess, complexes: [CGPoint], half: CGFloat, width: CGFloat,
                             at: (CGFloat, CGFloat) -> CGPoint, time: Double, in context: GraphicsContext) {
        func lerp(_ a: CGPoint, _ b: CGPoint, _ u: CGFloat) -> CGPoint {
            CGPoint(x: a.x + (b.x - a.x) * u, y: a.y + (b.y - a.y) * u)
        }
        func dot(_ q: CGPoint, _ r: CGFloat, _ color: Color) {
            let s = at(q.x, q.y)
            context.fill(Path(ellipseIn: CGRect(x: s.x - r, y: s.y - r, width: r * 2, height: r * 2)), with: .color(color))
        }
        let a = process.angle
        let wallPoint = CGPoint(x: CGFloat(cos(a)) * half, y: CGFloat(sin(a)) * width / 2)
        let outside = CGPoint(x: wallPoint.x * 1.3, y: wallPoint.y * 1.3)
        let inner = CGPoint(x: wallPoint.x * 0.6, y: wallPoint.y * 0.6)
        let t = process.progress
        // Non-negative: it is used with `%` to pick array elements, and angles can be negative.
        let seed = abs(Int(a * 1000))
        let sugar = Color(red: 0.95, green: 0.70, blue: 0.20)
        let pyruvate = Color(red: 0.95, green: 0.45, blue: 0.15)
        let atp = Color(red: 1, green: 0.95, blue: 0.30)

        switch process.kind {
        case .food:
            if t < 1 {
                // Enzymes released by the cell digest the detritus outside.
                let size = 7 * CGFloat(1 - t * 0.8)
                let c = at(outside.x, outside.y)
                context.fill(Path(roundedRect: CGRect(x: c.x - size, y: c.y - size * 0.5, width: size * 2, height: size), cornerRadius: 2),
                             with: .color(Color(red: 0.90, green: 0.62, blue: 0.20).opacity(0.8)))
                for k in 0..<6 {
                    let e = Double(k) / 6 * 2 * .pi + time * 3
                    dot(CGPoint(x: outside.x + CGFloat(cos(e)) * 9, y: outside.y + CGFloat(sin(e)) * 9), 1.4,
                        Color(red: 0.30, green: 0.75, blue: 0.40))
                }
            } else if t < 2.5 {
                // Sugar is taken in and split into pyruvate (glycolysis).
                let u = CGFloat((t - 1) / 1.5)
                for k in 0..<3 {
                    let spot = CGPoint(x: (CGFloat(cellHash(seed + k, 1)) - 0.5) * half * 0.6,
                                       y: (CGFloat(cellHash(seed + k, 2)) - 0.5) * width * 0.3)
                    let q = lerp(wallPoint, spot, min(1, u * 1.6))
                    if u < 0.6 {
                        dot(q, 2.2, sugar)
                    } else {
                        dot(CGPoint(x: q.x - 2, y: q.y), 1.5, pyruvate)
                        dot(CGPoint(x: q.x + 2, y: q.y), 1.5, pyruvate)
                    }
                }
            } else {
                // Pyruvate reaches the membrane, where respiration makes ATP.
                let u = CGFloat((t - 2.5) / 1.5)
                for k in 0..<3 {
                    let spot = CGPoint(x: (CGFloat(cellHash(seed + k, 1)) - 0.5) * half * 0.6,
                                       y: (CGFloat(cellHash(seed + k, 2)) - 0.5) * width * 0.3)
                    let complex = complexes[(seed + k * 3) % complexes.count]
                    if u < 0.5 {
                        dot(lerp(spot, complex, u * 2), 1.5, pyruvate)
                    } else {
                        // ATP sparks fly off to the storage granules at the poles.
                        let pole = CGPoint(x: (k % 2 == 0 ? 1 : -1) * (half - 12), y: 0)
                        for j in 0..<3 {
                            let v = min(1, (u - 0.5) * 2 + CGFloat(j) * 0.12)
                            dot(lerp(complex, pole, v), 1.2, atp)
                        }
                    }
                }
            }
        case .toxin:
            let crystal = Color(red: 0.25, green: 0.18, blue: 0.12)
            if t < 1 {
                // A transport protein pulls the poison through the wall.
                dot(lerp(outside, inner, CGFloat(t)), 3.5, crystal)
            } else if t < 3 {
                // Enzymes (purple) break it into harmless pieces, spending ATP.
                let u = CGFloat((t - 1) / 2)
                for k in 0..<4 {
                    let d = 4 * u
                    let e = Double(k) / 4 * 2 * .pi
                    let tone = Color(red: 0.25 + 0.3 * Double(u), green: 0.18 + 0.4 * Double(u), blue: 0.12 + 0.25 * Double(u))
                    dot(CGPoint(x: inner.x + CGFloat(cos(e)) * d, y: inner.y + CGFloat(sin(e)) * d), 2.4 - 0.8 * u, tone)
                }
                for k in 0..<5 {
                    let e = Double(k) / 5 * 2 * .pi - time * 4
                    dot(CGPoint(x: inner.x + CGFloat(cos(e)) * 8, y: inner.y + CGFloat(sin(e)) * 8), 1.3,
                        Color(red: 0.65, green: 0.35, blue: 0.85))
                }
                let source = CGPoint(x: (seed % 2 == 0 ? 1 : -1) * (half - 12), y: 0)
                dot(lerp(source, inner, u.truncatingRemainder(dividingBy: 0.5) * 2), 1.2, atp)
            } else {
                // The harmless pieces are pushed back out.
                let u = CGFloat(t - 3)
                for k in 0..<4 {
                    let e = Double(k) / 4 * 2 * .pi
                    let from = CGPoint(x: inner.x + CGFloat(cos(e)) * 4, y: inner.y + CGFloat(sin(e)) * 4)
                    let to = CGPoint(x: outside.x + CGFloat(cos(e)) * 8, y: outside.y + CGFloat(sin(e)) * 8)
                    dot(lerp(from, to, u), 1.5, Color(red: 0.55, green: 0.62, blue: 0.45).opacity(Double(1 - u * 0.6)))
                }
            }
        case .export:
            // Nitrogen-rich compounds pumped out through the membrane.
            let u = CGFloat(t / 1.4)
            dot(lerp(.zero, CGPoint(x: wallPoint.x * 1.6, y: wallPoint.y * 1.6), u), 2, Color(red: 0.3, green: 0.85, blue: 0.95).opacity(Double(1 - u * 0.7)))
        }
    }
}

#Preview("Specimen gallery") {
    let world = MicrobeWorld()
    Canvas { context, size in
        MicroscopeRenderer(world: world, size: size).drawGallery(in: context, time: 1.3)
    }
    .frame(width: 1100, height: 1300)
}

extension MicrobeWorld {
    /// Colour of the water film: the layer's clean-water colour, turning a
    /// murky brown as poison builds up, slightly greener with nutrients.
    var waterRGB: SIMD3<Double> {
        let murky = SIMD3<Double>(0.60, 0.50, 0.28)
        let m = min(1, toxicity * 0.7)
        var rgb = stratum.cleanWaterRGB * (1 - m) + murky * m
        rgb.y = min(1, rgb.y + 0.03 * nutrients)
        return rgb
    }
}

/// Each body plan that species can vary: the original look first, then
/// looks after real genera that could share the drawing.
#Preview("Species looks") {
    let rows: [(BodyPlan, CGFloat, [(String, Look)])] = [
        (.centricDiatom, 55, [("Cyclotella", .standard),
                              ("Stephanodiscus", Look(tint: RGB(0.80, 0.78, 0.60), count: 36, spines: 36)),
                              ("Coscinodiscus", Look(tint: RGB(0.90, 0.84, 0.62), accent: RGB(0.85, 0.75, 0.50), count: 48))]),
        (.pennateDiatom, 60, [("Pinnularia", .standard),
                              ("Navicula", Look(count: 22, elongation: 1.3, taper: 0.9)),
                              ("Stauroneis", Look(accent: RGB(0.55, 0.50, 0.25), count: 18, elongation: 1.1, taper: 0.5))]),
        (.needleDiatom, 85, [("Ulnaria", .standard),
                             ("Nitzschia", Look(count: 30, elongation: 0.8, taper: 1)),
                             ("Asterionella arm", Look(count: 14, elongation: 1.3, taper: 0.3))]),
        (.chainDiatom, 70, [("Melosira", .standard),
                            ("Aulacoseira", Look(tint: RGB(0.88, 0.86, 0.74), count: 8, spines: 3, elongation: 1.5)),
                            ("Fragilaria", Look(accent: RGB(0.55, 0.52, 0.22), count: 10, elongation: 0.7))]),
        (.lobedDesmid, 60, [("Micrasterias", .standard),
                            ("Cosmarium", Look(count: 1, spines: 0, elongation: 0.8, depth: 0.25)),
                            ("Euastrum", Look(tint: RGB(0.50, 0.72, 0.36), count: 3, spines: 0, elongation: 1.3, depth: 0.6))]),
        (.heliozoan, 40, [("Actinophrys", .standard),
                          ("Actinosphaerium", Look(tint: RGB(0.90, 0.88, 0.84), count: 60, depth: 0.8)),
                          ("Raphidiophrys", Look(tint: RGB(0.85, 0.90, 0.75), count: 24, depth: 1.3))]),
        (.honeycombTest, 48, [("Arcella", .standard),
                              ("Centropyxis", Look(tint: RGB(0.70, 0.58, 0.38), count: 10, spines: 5, elongation: 1.15)),
                              ("Arcella (pale)", Look(tint: RGB(0.90, 0.78, 0.50), count: 22))]),
        (.sandTest, 46, [("Difflugia oblonga", .standard),
                         ("Difflugia corona", Look(count: 70, spines: 6, elongation: 0.85, depth: 0.4)),
                         ("Difflugia acuminata", Look(tint: RGB(0.80, 0.72, 0.58), count: 40, elongation: 1.3, depth: 1.3))]),
        (.scaleTest, 40, [("Euglypha tuberculata", .standard),
                          ("Euglypha strigosa", Look(spines: 16)),
                          ("Trinema", Look(tint: RGB(0.90, 0.92, 0.90), elongation: 1.4))]),
        (.loricateRotifer, 50, [("Keratella cochlearis", .standard),
                                ("Keratella quadrata", Look(tint: RGB(0.80, 0.70, 0.50), count: 4, depth: 0.5)),
                                ("Lepadella", Look(tint: RGB(0.90, 0.88, 0.80), count: 0, depth: 0))]),
        (.redCyst, 26, [("Haematococcus", .standard),
                        ("Chlorella", Look(accent: RGB(0.30, 0.62, 0.25))),
                        ("Desmococcus", Look(accent: RGB(0.35, 0.60, 0.22), count: 4))]),
    ]
    Canvas { context, size in
        context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Color(red: 0.90, green: 0.90, blue: 0.84)))
        let renderer = MicroscopeRenderer(world: MicrobeWorld(), size: size)
        let rowHeight = size.height / CGFloat(rows.count)
        for (row, (plan, radius, looks)) in rows.enumerated() {
            for (column, (name, look)) in looks.enumerated() {
                let species = Species(id: name, title: name, icon: "", plate: PlateTitle(name, "", "", ""), fact: "",
                                      body: plan, look: look, behaviour: .glider(pace: 0), radius: radius,
                                      abundance: .everywhere(0))
                let centre = CGPoint(x: size.width * (CGFloat(column) + 0.5) / 3, y: rowHeight * (CGFloat(row) + 0.42))
                var particle = Particle(kind: .organism(species), position: centre, radius: radius * 0.7, phase: 0.3)
                particle.meals = 2
                renderer.drawSpecimen(particle, in: context, time: 1)
                context.draw(Text(name).font(.caption).italic(), at: CGPoint(x: centre.x, y: rowHeight * (CGFloat(row) + 0.9)))
            }
        }
    }
    .frame(width: 900, height: 2000)
}

#Preview("Dive · Air") {
    MicrobeDiveView(stratum: .air) { _, _ in }
        .frame(width: 1100, height: 800)
}


extension Path {
    /// Bends the path through a (non-linear) `squash` in local coordinates, then applies `t`.
    func applying(_ t: CGAffineTransform, squash: (CGPoint) -> CGPoint) -> Path {
        var out = Path()
        forEach { element in
            switch element {
            case .move(let p): out.move(to: squash(p).applying(t))
            case .line(let p): out.addLine(to: squash(p).applying(t))
            case .quadCurve(let p, let c): out.addQuadCurve(to: squash(p).applying(t), control: squash(c).applying(t))
            case .curve(let p, let c1, let c2):
                out.addCurve(to: squash(p).applying(t), control1: squash(c1).applying(t), control2: squash(c2).applying(t))
            case .closeSubpath: out.closeSubpath()
            }
        }
        return out
    }
}

extension CGPoint {
    func applying(_ t: CGAffineTransform, squash: (CGPoint) -> CGPoint) -> CGPoint {
        squash(self).applying(t)
    }
}

// MARK: - Species looks

extension Particle {
    /// How this particle's species varies its body plan's drawing.
    var look: Look { kind.species?.look ?? .standard }
}

extension Color {
    init(_ rgb: RGB) { self.init(red: rgb.r, green: rgb.g, blue: rgb.b) }
}

extension Look {
    func tintColor(default color: Color) -> Color { tint.map(Color.init) ?? color }
    func accentColor(default color: Color) -> Color { accent.map(Color.init) ?? color }
}

//
//  CellLabView.swift
//  NewYear2026
//
//  A close look at your own bacterium: its parts explained with pencil
//  labels, food digested step by step when you feed it, and how it fights
//  off viruses – restriction enzymes that cut foreign DNA, and the CRISPR
//  memory that makes the next attack by the same virus harmless.
//  The lab runs its own little cell; nothing here changes your dives.
//

import SwiftUI

private let handFont = "Noteworthy-Light"
private let handFontBold = "Noteworthy-Bold"
private let labPaper = Color(red: 0.95, green: 0.92, blue: 0.84)
private let ink = Color(red: 0.27, green: 0.23, blue: 0.2)

/// A world for the renderer to consult when drawing the viruses.
private enum LabReference {
    static let world = MicrobeWorld()
}

// MARK: - Cell geometry

/// The cell in its own coordinates (the same as in a dive): x points to the
/// front pole, the flagellum trails from the rear.
private enum CellShape {
    static let length = MicrobeWorld.cellLength
    static let width = MicrobeWorld.cellWidth
    static let half = length / 2
    static let wall: CGFloat = 4

    /// A point on the outer surface, `angle` from the front (0) round the cell.
    static func surface(_ angle: Double) -> CGPoint {
        CGPoint(x: CGFloat(cos(angle)) * half, y: CGFloat(sin(angle)) * width / 2)
    }

    /// Unit vector pointing out of the cell at `angle`.
    static func outward(_ angle: Double) -> CGVector {
        let p = surface(angle)
        let d = max(0.001, hypot(p.x, p.y))
        return CGVector(dx: p.x / d, dy: p.y / d)
    }

    /// The angle of the surface point nearest the direction of `p`.
    static func angle(towards p: CGPoint) -> Double {
        atan2(Double(p.y / (width / 2)), Double(p.x / half))
    }

    static func isInside(_ p: CGPoint, margin: CGFloat = 1) -> Bool {
        let u = p.x / half, v = p.y / (width / 2)
        return u * u + v * v <= margin * margin
    }

    /// Surface proteins (receptors) round the cell, where viruses dock.
    static let receptorAngles: [Double] = [-2.25, -1.35, -0.55, 0.6, 1.45, 2.3]

    /// The knob at the end of surface protein `k`.
    static func receptorTip(_ k: Int) -> CGPoint {
        let p = surface(receptorAngles[k]), n = outward(receptorAngles[k])
        return CGPoint(x: p.x + n.dx * 3, y: p.y + n.dy * 3)
    }

    /// Ribosomes, scattered through the cytoplasm.
    static let ribosomes: [CGPoint] = (0..<50).map { k in
        CGPoint(x: (CGFloat(cellHash(k, 71)) - 0.5) * (length - 12), y: (CGFloat(cellHash(k, 72)) - 0.5) * (width - 10))
    }

    static let plasmids = [CGPoint(x: length * 0.28, y: -width * 0.15), CGPoint(x: -length * 0.3, y: width * 0.15)]

    /// Respiration complexes in the membrane.
    static let complexes: [CGPoint] = (0..<10).map { (k: Int) -> CGPoint in
        let x: CGFloat = -half * 0.6 + CGFloat(k / 2) * length * 0.15
        let side: CGFloat = k % 2 == 0 ? -1 : 1
        return CGPoint(x: x, y: side * (width / 2 - wall))
    }

    /// Where the storage granule `k` sits (they fill from the poles inwards).
    static func granule(_ k: Int) -> CGPoint {
        let side: CGFloat = k % 2 == 0 ? 1 : -1
        return CGPoint(x: side * (half - wall - 7 - CGFloat(k / 2) * 5), y: (CGFloat(cellHash(k, 73)) - 0.5) * width * 0.4)
    }

    /// The start of the CRISPR array; spacers are added to its right.
    static let crispr = CGPoint(x: -6, y: 8.5)
    static let spacerStep: CGFloat = 4.4

    static let flagellumLength: CGFloat = 34
}

// MARK: - Parts

/// A part of the bacterium that can be explained.
enum CellPart: String, CaseIterable, Identifiable {
    case wall, membrane, receptors, respiration, motor, flagellum, nucleoid, plasmids, ribosomes, granules, crispr

    var id: String { rawValue }

    var title: String {
        switch self {
        case .wall: "Cell wall"
        case .membrane: "Cell membrane"
        case .receptors: "Surface proteins"
        case .respiration: "Respiration proteins"
        case .motor: "Flagellar motor"
        case .flagellum: "Flagellum"
        case .nucleoid: "Nucleoid"
        case .plasmids: "Plasmids"
        case .ribosomes: "Ribosomes"
        case .granules: "Storage granules"
        case .crispr: "CRISPR array"
        }
    }

    /// The short pencil label on the drawing.
    var label: String {
        switch self {
        case .wall: "Cell wall – a tough mesh"
        case .membrane: "Membrane – the gatekeeper"
        case .receptors: "Surface proteins – doors in"
        case .respiration: "Respiration proteins make ATP"
        case .motor: "Flagellar motor, driven by protons"
        case .flagellum: "Flagellum – a spinning corkscrew"
        case .nucleoid: "Nucleoid – the chromosome"
        case .plasmids: "Plasmids – extra rings of DNA"
        case .ribosomes: "Ribosomes build proteins"
        case .granules: "Storage granules – energy reserve"
        case .crispr: "CRISPR array – the virus memory"
        }
    }

    var explanation: String {
        switch self {
        case .wall:
            "A tough mesh of sugar chains, cross-linked by short pieces of protein (peptidoglycan). It gives the cell its rod shape and stops it from bursting when water rushes in."
        case .membrane:
            "A thin, oily skin just two molecules thick. It decides what gets in and out: pumps and channels let food in and push waste and poison out."
        case .receptors:
            "Proteins in the surface that take up sugars, iron and other things the cell needs. Viruses misuse them as docking points – each kind of virus grips one particular protein."
        case .respiration:
            "Bacteria have no mitochondria – the membrane does that job. Chains of proteins pass electrons from food to oxygen and use the energy to pump protons out. As the protons flow back in, ATP synthase makes ATP: the cell's energy coins."
        case .motor:
            "A real rotary motor, about 45 millionths of a millimetre wide, anchored in the wall and membrane. Protons streaming in through it spin the rotor up to 300 times a second."
        case .flagellum:
            "A long, stiff corkscrew of protein. Spun by the motor, it screws the cell through the water. Reversing the motor makes the cell tumble and swim off in a new direction."
        case .nucleoid:
            "The chromosome: a single ring of DNA about a thousand times longer than the cell, folded into a tangle. There is no nucleus around it – that is what makes bacteria prokaryotes."
        case .plasmids:
            "Small extra rings of DNA with handy genes, for example for breaking down a poison. Bacteria pass copies of them to their neighbours."
        case .ribosomes:
            "Thousands of tiny machines that read copies of genes (messenger RNA) and string amino acids together into proteins. A virus that gets in tries to take them over."
        case .granules:
            "Energy stores such as glycogen (a kind of starch) and polyphosphate. When food is plentiful the cell builds them up; when food runs short it lives off them. Feed the cell and watch them fill."
        case .crispr:
            "The cell's virus memory: a row of DNA snippets (spacers) taken from viruses that attacked before, separated by short repeats. RNA copies of them guide Cas enzymes to find and cut the same virus the next time."
        }
    }

    /// Where the arrow points, in the cell's coordinates.
    var anchor: CGPoint {
        switch self {
        case .wall: CGPoint(x: -14, y: -CellShape.width / 2 + 1.5)
        case .membrane: CGPoint(x: -10, y: CellShape.width / 2 - CellShape.wall)
        case .receptors: CellShape.receptorTip(2)
        case .respiration: CellShape.complexes[7]
        case .motor: CGPoint(x: -CellShape.half + CellShape.wall, y: 0)
        case .flagellum: CGPoint(x: -CellShape.half - CellShape.flagellumLength * 0.75, y: 0)
        case .nucleoid: CGPoint(x: -CellShape.length * 0.2, y: 0)
        case .plasmids: CellShape.plasmids[0]
        case .ribosomes: CellShape.ribosomes.first { $0.x > 4 && $0.y < -6 } ?? CellShape.ribosomes[0]
        case .granules: CellShape.granule(0)
        case .crispr: CGPoint(x: CellShape.crispr.x + 4, y: CellShape.crispr.y)
        }
    }
}

// MARK: - Viruses

/// A virus you can set on the cell. Each carries a different kind of genome,
/// which decides which of the cell's defences work against it.
struct VirusStrain: Identifiable, Equatable {
    let id: String
    let name: String
    /// What its genes are made of.
    let genome: String
    let rgb: (Double, Double, Double)
    /// Restriction enzymes only cut (double-stranded) DNA.
    let restrictable: Bool
    /// Body radius, and how far the body sits off the surface (in radii).
    let radius: CGFloat
    let standoff: CGFloat
    let attach: String
    let inject: String
    let defence: String

    var species: Species? { Species.catalog.first { $0.id == id } }
    var colour: Color { Color(red: rgb.0, green: rgb.1, blue: rgb.2) }

    static func == (a: VirusStrain, b: VirusStrain) -> Bool { a.id == b.id }

    static let all: [VirusStrain] = [
        VirusStrain(id: "tailedPhage", name: "Phage T4", genome: "DNA", rgb: (0.85, 0.25, 0.20), restrictable: true,
                    radius: 9, standoff: 2.2,
                    attach: "Phage T4 lands. Its tail fibres grip a surface protein – the virus has found its door.",
                    inject: "The tail contracts like a syringe and shoots the virus DNA into the cell.",
                    defence: "Restriction enzymes – molecular scissors – cut the foreign DNA to pieces. The cell's own DNA is safe: it carries small chemical tags (methyl groups) that the scissors leave alone."),
        VirusStrain(id: "filamentousPhage", name: "Phage M13", genome: "single-stranded DNA", rgb: (0.80, 0.20, 0.60), restrictable: true,
                    radius: 12, standoff: 1.75,
                    attach: "Phage M13, a long thin thread, binds a surface protein with its tip.",
                    inject: "Its single strand of DNA slips into the cell.",
                    defence: "The cell copies the single strand into a double strand – and now restriction enzymes can cut it to pieces."),
        VirusStrain(id: "envelopedVirus", name: "Phage φ6", genome: "RNA", rgb: (0.15, 0.60, 0.65), restrictable: false,
                    radius: 8, standoff: 1.25,
                    attach: "Phage φ6, wrapped in a fatty envelope, sticks to the cell with its spikes.",
                    inject: "Its envelope fuses with the cell and its RNA genes slip inside.",
                    defence: "Restriction enzymes only cut DNA – the RNA slips past them. The virus hijacks the ribosomes to build new viruses, and that costs the cell energy and health."),
    ]
}

/// One virus attack, from drifting in to the empty coat drifting off.
struct Infection {
    enum Stage {
        case approach, attach, inject, casCut, restriction, takeover, saveSpacer, clearing
    }

    let strain: VirusStrain
    /// The surface protein it docks on.
    let angle: Double
    let start: CGPoint
    var stage = Stage.approach
    var t = 0.0
    /// Whether the CRISPR memory knew this virus when its genes came in.
    var remembered = false
    /// Restriction is slow without ATP.
    var lowEnergy = false

    var dock: CGPoint {
        let p = CellShape.surface(angle), n = CellShape.outward(angle)
        let off = strain.radius * strain.standoff
        return CGPoint(x: p.x + n.dx * off, y: p.y + n.dy * off)
    }

    var duration: Double {
        switch stage {
        case .approach: Double(hypot(dock.x - start.x, dock.y - start.y) / 32)
        case .attach: 1.6
        case .inject: 2.2
        case .casCut: 2.4
        case .restriction: lowEnergy ? 4.4 : 3
        case .takeover: 4.5
        case .saveSpacer: 2.4
        case .clearing: 2.4
        }
    }

    var position: CGPoint {
        switch stage {
        case .approach:
            let u = CGFloat(min(1, t / max(0.01, duration)))
            let e = u * u * (3 - 2 * u)
            return CGPoint(x: start.x + (dock.x - start.x) * e, y: start.y + (dock.y - start.y) * e)
        case .clearing:
            // The empty coat drifts off.
            let n = CellShape.outward(angle), d = CGFloat(t) * 14
            return CGPoint(x: dock.x + n.dx * d, y: dock.y + n.dy * d)
        default:
            return dock
        }
    }

    var caption: String {
        switch stage {
        case .approach: "\(strain.name) drifts in, looking for a way into the cell…"
        case .attach: strain.attach
        case .inject: strain.inject
        case .casCut: "CRISPR remembers this virus! A Cas enzyme carries an RNA copy of the matching spacer, finds the invader's genes and cuts them at once. No harm done."
        case .restriction: lowEnergy ? strain.defence + " Low on ATP, the cell's enzymes work slowly – the virus does more damage." : strain.defence
        case .takeover: strain.defence
        case .saveSpacer:
            strain.restrictable
                ? "Cas proteins build a snippet of the cut-up virus DNA into the CRISPR array – a new spacer. The cell now remembers \(strain.name)."
                : "A rare trick: an enzyme copies a piece of the virus RNA into DNA and stores it in the CRISPR array. RNA-cutting Cas enzymes now shred the virus genes."
        case .clearing: "The empty virus coat drifts away. Release the same virus again to see the CRISPR memory at work."
        }
    }
}

/// A crumb of food: it drifts to the cell, then is digested in stages.
struct Morsel {
    var position: CGPoint
    let angle: Double
    /// Seconds since it reached the cell (nil while drifting).
    var progress: Double?

    var target: CGPoint {
        let p = CellShape.surface(angle)
        return CGPoint(x: p.x * 1.3, y: p.y * 1.3)
    }

    var caption: String {
        guard let t = progress else { return "A crumb of dead leaf drifts towards the cell." }
        if t < 1 { return "Enzymes released into the water break the food down outside the cell – a bacterium cannot swallow lumps." }
        if t < 2.5 { return "Sugar from the food is pumped in and split in two (glycolysis). That makes a little ATP." }
        return "The pieces reach the respiration proteins in the membrane. Here most of the ATP is made – and the energy is put into the storage granules."
    }
}

// MARK: - Simulation

/// The lab's bacterium. Per-frame state is not observed: the canvas redraws
/// every frame anyway. The caption and the virus memory are observed for the sidebar.
@Observable
final class CellLab {
    private(set) var caption = "Tap a part of the cell to learn what it does – or feed it, or send in a virus."
    /// Viruses in the CRISPR array (strain ids), oldest first.
    private(set) var memory: [String] = []
    private(set) var infecting = false
    var selected: CellPart?

    @ObservationIgnored private(set) var energy = 0.45
    @ObservationIgnored private(set) var health = 1.0
    @ObservationIgnored private(set) var morsels: [Morsel] = []
    @ObservationIgnored private(set) var infection: Infection?
    @ObservationIgnored private var lastTime: Double?
    /// Hit areas of the last frame, on the screen.
    @ObservationIgnored var hitAreas: [(CellPart, CGRect)] = []
    @ObservationIgnored var layout = LabLayout(centre: .zero, scale: 1)

    /// Advances the cell to `now` (seconds).
    func step(to now: Double) {
        let dt = min(0.1, max(0, now - (lastTime ?? now)))
        lastTime = now
        guard dt > 0 else { return }

        // Food drifts in, then is digested: a little ATP from glycolysis, most from respiration.
        for k in morsels.indices {
            if let t = morsels[k].progress {
                morsels[k].progress = t + dt
                if t >= 1 && t < 2.5 { energy += 0.012 / 1.5 * dt }
                if t >= 2.5 && t < 4 { energy += 0.11 / 1.5 * dt }
            } else {
                let target = morsels[k].target, p = morsels[k].position
                let d = hypot(target.x - p.x, target.y - p.y)
                if d < 1 {
                    morsels[k].progress = 0
                } else {
                    let stepLength = min(d, CGFloat(40 * dt))
                    morsels[k].position = CGPoint(x: p.x + (target.x - p.x) / d * stepLength, y: p.y + (target.y - p.y) / d * stepLength)
                }
            }
        }
        morsels.removeAll { ($0.progress ?? 0) >= 4 }

        if var infection {
            infection.t += dt
            switch infection.stage {
            case .takeover:
                health -= 0.25 / infection.duration * dt
                energy -= 0.12 / infection.duration * dt
            case .restriction:
                energy -= 0.05 / infection.duration * dt
                health -= (infection.lowEnergy ? 0.15 : 0.04) / infection.duration * dt
            case .casCut:
                energy -= 0.01 / infection.duration * dt
            default:
                break
            }
            var finished = false
            if infection.t >= infection.duration {
                infection.t = 0
                finished = advance(&infection)
            }
            self.infection = finished ? nil : infection
        }

        // Living costs a little energy; a well-fed cell repairs itself.
        energy -= 0.002 * dt
        if energy > 0.2 && health < 1 {
            health += 0.03 * dt
            energy -= 0.006 * dt
        }
        energy = min(1, max(0, energy))
        health = min(1, max(0.05, health))

        let text = infection?.caption ?? morsels.max { ($0.progress ?? -1) < ($1.progress ?? -1) }?.caption
            ?? "Tap a part of the cell to learn what it does – or feed it, or send in a virus."
        if text != caption { caption = text }
        let busy = infection != nil
        if busy != infecting { infecting = busy }
    }

    /// Moves the infection on to its next stage; true once it is over.
    private func advance(_ infection: inout Infection) -> Bool {
        switch infection.stage {
        case .approach: infection.stage = .attach
        case .attach:
            infection.stage = .inject
            infection.remembered = memory.contains(infection.strain.id)
        case .inject:
            if infection.remembered {
                infection.stage = .casCut
            } else if infection.strain.restrictable {
                infection.lowEnergy = energy < 0.1
                infection.stage = .restriction
            } else {
                infection.stage = .takeover
            }
        case .restriction, .takeover: infection.stage = .saveSpacer
        case .saveSpacer:
            memory.append(infection.strain.id)
            infection.stage = .clearing
        case .casCut: infection.stage = .clearing
        case .clearing: return true
        }
        return false
    }

    /// Drops a crumb of food at `point` (cell coordinates), or somewhere near the cell.
    func feed(at point: CGPoint? = nil) {
        guard morsels.count < 6 else { return }
        let start: CGPoint
        let angle: Double
        if let point {
            start = point
            angle = CellShape.angle(towards: point)
        } else {
            // From the open water on the right, towards the front of the cell.
            angle = .random(in: -0.9...0.9)
            let p = CellShape.surface(angle)
            start = CGPoint(x: p.x * 1.3 + 70, y: p.y * 1.3 + CGFloat.random(in: -20...20))
        }
        morsels.append(Morsel(position: start, angle: angle))
    }

    /// Sends a virus towards one of the surface proteins.
    func release(_ strain: VirusStrain) {
        guard infection == nil else { return }
        let angle = CellShape.receptorAngles.randomElement() ?? -0.55
        let p = CellShape.surface(angle), n = CellShape.outward(angle)
        let start = CGPoint(x: p.x + n.dx * 90, y: p.y + n.dy * 90)
        infection = Infection(strain: strain, angle: angle, start: start)
        infecting = true
    }

    /// A tap on the screen: a part (or its label) is explained; open water gets a crumb of food.
    func tap(at point: CGPoint) {
        if let hit = hitAreas.first(where: { $0.1.contains(point) }) {
            selected = selected == hit.0 ? nil : hit.0
            return
        }
        let local = layout.toCell(point)
        if !CellShape.isInside(local, margin: 1.15) {
            feed(at: local)
        }
    }
}

/// Where the cell sits on the screen.
struct LabLayout {
    var centre: CGPoint
    var scale: CGFloat

    func toScreen(_ p: CGPoint) -> CGPoint {
        CGPoint(x: centre.x + p.x * scale, y: centre.y + p.y * scale)
    }

    func toCell(_ p: CGPoint) -> CGPoint {
        CGPoint(x: (p.x - centre.x) / scale, y: (p.y - centre.y) / scale)
    }
}

// MARK: - View

/// A zoomed-in view of the player's bacterium: its parts, how it digests
/// food, and how it copes with viruses.
struct CellLabView: View {
    let onClose: () -> Void

    @State private var lab: CellLab
    @State private var showLabels = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// - Parameter lab: the cell to show (previews pass one that is already busy).
    init(lab: CellLab = CellLab(), onClose: @escaping () -> Void) {
        _lab = State(initialValue: lab)
        self.onClose = onClose
    }

    var body: some View {
        HStack(spacing: 0) {
            TimelineView(.animation(minimumInterval: 1.0 / 30)) { timeline in
                let now = timeline.date.timeIntervalSinceReferenceDate
                Canvas { context, size in
                    lab.step(to: now)
                    draw(in: context, size: size, time: reduceMotion ? 0 : now.truncatingRemainder(dividingBy: 10_000))
                }
            }
            .contentShape(.rect)
            .gesture(SpatialTapGesture().onEnded { lab.tap(at: $0.location) })
            .accessibilityElement()
            .accessibilityLabel("Your bacterium, magnified. \(lab.caption)")

            sidebar
                .frame(width: 340)
                .background(Color(red: 0.2, green: 0.14, blue: 0.09))
        }
        .background(labPaper.ignoresSafeArea())
    }

    // MARK: Sidebar

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 0) {
                    Text("Your bacterium")
                        .font(.custom(handFontBold, size: 26))
                    Text("A soil bacterium, 2 thousandths of a millimetre long")
                        .font(.custom(handFont, size: 13))
                        .opacity(0.75)
                }
                Spacer()
                Button("Close", systemImage: "xmark.circle.fill", action: onClose)
                    .labelStyle(.iconOnly)
                    .font(.title)
                    .buttonStyle(.plain)
            }

            Text(lab.caption)
                .font(.custom(handFont, size: 16))
                .frame(maxWidth: .infinity, minHeight: 120, alignment: .topLeading)
                .padding(10)
                .background(.white.opacity(0.08), in: .rect(cornerRadius: 10))
                .animation(.easeInOut(duration: 0.2), value: lab.caption)
                .accessibilityAddTraits(.updatesFrequently)

            Button {
                lab.feed()
            } label: {
                Label("Feed it a crumb of leaf", systemImage: "leaf.fill")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .tint(Color(red: 0.55, green: 0.45, blue: 0.20))

            VStack(alignment: .leading, spacing: 6) {
                Text("Send in a virus")
                    .font(.custom(handFontBold, size: 17))
                ForEach(VirusStrain.all) { strain in
                    Button {
                        lab.release(strain)
                    } label: {
                        HStack {
                            Circle().fill(strain.colour).frame(width: 10, height: 10)
                            Text(strain.name)
                            Text("(\(strain.genome))").opacity(0.7)
                            Spacer()
                            if lab.memory.contains(strain.id) {
                                Label("remembered", systemImage: "checkmark.seal.fill")
                                    .labelStyle(.titleAndIcon)
                                    .font(.caption)
                            }
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .disabled(lab.infecting)
                }
            }

            Toggle("Labels", isOn: $showLabels)
                .font(.custom(handFont, size: 16))

            Text("Parts of the cell")
                .font(.custom(handFontBold, size: 17))
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 4) {
                        ForEach(CellPart.allCases) { part in
                            partRow(part)
                                .id(part)
                        }
                    }
                }
                .onChange(of: lab.selected) { _, part in
                    if let part { withAnimation { proxy.scrollTo(part, anchor: .top) } }
                }
            }
        }
        .font(.custom(handFont, size: 15))
        .foregroundStyle(Color(red: 0.95, green: 0.90, blue: 0.80))
        .padding(16)
    }

    private func partRow(_ part: CellPart) -> some View {
        let open = lab.selected == part
        return VStack(alignment: .leading, spacing: 4) {
            Button {
                withAnimation(.easeInOut(duration: 0.2)) { lab.selected = open ? nil : part }
            } label: {
                HStack {
                    Text(part.title).font(.custom(open ? handFontBold : handFont, size: 16))
                    Spacer()
                    Image(systemName: open ? "chevron.up" : "chevron.down").font(.caption)
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            if open {
                Text(part.explanation)
                    .font(.custom(handFont, size: 14))
                    .opacity(0.9)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.vertical, 5)
        .padding(.horizontal, 8)
        .background(open ? Color.white.opacity(0.1) : .clear, in: .rect(cornerRadius: 8))
    }

    // MARK: Drawing

    /// The share of the canvas (from the left) used by the cell and its labels.
    private static let drawingShare: CGFloat = 0.7

    private func draw(in context: GraphicsContext, size: CGSize, time: Double) {
        // The cell (with its flagellum and room for visitors) between two label columns.
        // The cell sits to the left, its labels above and below; open water to the right.
        let left = -CellShape.half - CellShape.flagellumLength - 4, right = CellShape.half + 6
        let scale = min(size.width * (Self.drawingShare - 0.06) / (right - left), size.height * 0.26 / CellShape.width)
        let layout = LabLayout(centre: CGPoint(x: size.width * 0.04 - left * scale, y: size.height * 0.46), scale: scale)
        lab.layout = layout

        var cell = context
        cell.translateBy(x: layout.centre.x, y: layout.centre.y)
        cell.scaleBy(x: scale, y: scale)
        let renderer = MicroscopeRenderer(world: LabReference.world, size: size)

        drawBody(in: cell, scale: scale, time: time)
        for morsel in lab.morsels {
            drawMorsel(morsel, in: cell, time: time)
        }
        if let infection = lab.infection {
            drawInfection(infection, in: cell, scale: scale, renderer: renderer, time: time)
        }

        var hits: [(CellPart, CGRect)] = CellPart.allCases.map { part in
            let p = layout.toScreen(part.anchor)
            return (part, CGRect(x: p.x - 22, y: p.y - 22, width: 44, height: 44))
        }
        if showLabels {
            hits = drawLabels(in: context, size: size, layout: layout) + hits
        }
        lab.hitAreas = hits
        if let part = lab.selected {
            // A soft ring round the part being explained.
            let p = layout.toScreen(part.anchor)
            let r = 14 + 3 * sin(time * 4)
            context.stroke(Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2)),
                           with: .color(Color.orange.opacity(0.9)), lineWidth: 2.5)
        }

        drawMeters(in: context, size: size)
        context.draw(Text("Tap the water on the right to drop food · tap a part to learn about it")
                        .font(.custom(handFont, size: 15)).foregroundStyle(ink.opacity(0.7)),
                     at: CGPoint(x: size.width / 2, y: size.height - 18), anchor: .bottom)
    }

    /// The bacterium, as in a dive but large: cell wall, membrane, surface
    /// proteins, nucleoid, plasmids, ribosomes, granules, CRISPR array and the
    /// flagellar motor.
    private func drawBody(in c: GraphicsContext, scale: CGFloat, time: Double) {
        let length = CellShape.length, width = CellShape.width, half = CellShape.half, wall = CellShape.wall
        let px = 1 / scale
        let swimming = 0.35

        // Flagellum: a helical wave from the rear pole.
        var flagellum = Path()
        let wave = time * 9
        for k in 0...30 {
            let s = CGFloat(k) / 30 * CellShape.flagellumLength
            let amp = 6 * CGFloat(k) / 30
            let point = CGPoint(x: -half - s, y: CGFloat(sin(wave - Double(k) * 0.5)) * amp)
            if k == 0 { flagellum.move(to: point) } else { flagellum.addLine(to: point) }
        }
        c.stroke(flagellum, with: .color(.black.opacity(0.55)), lineWidth: 2.2 * px)

        // Surface proteins: little knobs sticking out of the wall.
        for a in CellShape.receptorAngles {
            let p = CellShape.surface(a), n = CellShape.outward(a)
            var stem = Path()
            stem.move(to: p)
            stem.addLine(to: CGPoint(x: p.x + n.dx * 2.4, y: p.y + n.dy * 2.4))
            c.stroke(stem, with: .color(Color(red: 0.25, green: 0.45, blue: 0.50)), lineWidth: 2 * px)
            let tip = CGPoint(x: p.x + n.dx * 3, y: p.y + n.dy * 3)
            c.fill(Path(ellipseIn: CGRect(x: tip.x - 1.3, y: tip.y - 1.3, width: 2.6, height: 2.6)),
                   with: .color(Color(red: 0.35, green: 0.65, blue: 0.70)))
        }

        // Cell wall around the membrane.
        let outer = Path(roundedRect: CGRect(x: -half, y: -width / 2, width: length, height: width), cornerRadius: width / 2)
        let middle = Path(roundedRect: CGRect(x: -half + wall / 2, y: -width / 2 + wall / 2, width: length - wall, height: width - wall),
                          cornerRadius: width / 2 - wall / 2)
        let membrane = Path(roundedRect: CGRect(x: -half + wall, y: -width / 2 + wall, width: length - wall * 2, height: width - wall * 2),
                            cornerRadius: width / 2 - wall)
        c.fill(outer, with: .color(Color(red: 0.62, green: 0.70, blue: 0.45).opacity(0.6)))
        c.stroke(middle, with: .color(Color(red: 0.35, green: 0.42, blue: 0.20).opacity(0.65)), style: StrokeStyle(lineWidth: wall, dash: [1.2, 1.6]))
        c.stroke(outer, with: .color(.black.opacity(0.75)), lineWidth: 2 * px)
        let health = lab.health
        c.fill(membrane, with: .color(Color(red: 0.84 - 0.12 * health, green: 0.90 - 0.15 * (1 - health), blue: 0.78).opacity(0.9)))
        c.stroke(membrane, with: .color(Color(red: 0.25, green: 0.30, blue: 0.40).opacity(0.8)), lineWidth: 1.5 * px)

        let infection = lab.infection
        // Ribosomes turn to the virus's colour while it has taken them over.
        var hijack = 0.0
        if let infection {
            switch infection.stage {
            case .takeover: hijack = min(1, infection.t / 1.5)
            case .saveSpacer where !infection.strain.restrictable: hijack = 1 - infection.t / infection.duration
            default: break
            }
        }

        c.drawLayer { inside in
            inside.clip(to: membrane)
            var ribosomes = Path()
            for (k, p) in CellShape.ribosomes.enumerated() {
                let x = p.x + CGFloat(sin(time * 3 + Double(k))) * 0.6
                let y = p.y + CGFloat(cos(time * 2.6 + Double(k))) * 0.6
                ribosomes.addEllipse(in: CGRect(x: x - 1.1, y: y - 1.1, width: 2.2, height: 2.2))
            }
            let normal = (0.45, 0.30, 0.50)
            let rgb = infection?.strain.rgb ?? normal
            let mix = { (a: Double, b: Double) in a + (b - a) * hijack }
            inside.fill(ribosomes, with: .color(Color(red: mix(normal.0, rgb.0), green: mix(normal.1, rgb.1), blue: mix(normal.2, rgb.2)).opacity(0.65)))

            // Nucleoid: one long, tangled loop of DNA.
            var dna = Path()
            for k in 0...160 {
                let a = Double(k) / 160 * 2 * .pi
                let wobble = 1 + 0.35 * sin(7 * a + time * 0.4) + 0.2 * sin(13 * a - time * 0.3)
                let q = CGPoint(x: CGFloat(cos(a) * wobble) * length * 0.2,
                                y: CGFloat(sin(a) * wobble) * width * 0.18 + CGFloat(sin(a * 11 + time * 0.5)) * 2)
                if k == 0 { dna.move(to: q) } else { dna.addLine(to: q) }
            }
            inside.stroke(dna, with: .color(Color(red: 0.30, green: 0.30, blue: 0.78).opacity(0.75)), lineWidth: 1.4 * px)

            for p in CellShape.plasmids {
                inside.stroke(Path(ellipseIn: CGRect(x: p.x - 3, y: p.y - 2.2, width: 6, height: 4.4)),
                              with: .color(Color(red: 0.55, green: 0.40, blue: 0.85).opacity(0.85)), lineWidth: 1.3 * px)
            }

            // Storage granules: the energy reserve, packed towards both poles.
            var stores = Path()
            for k in 0..<Int((lab.energy * 8).rounded()) {
                let p = CellShape.granule(k)
                stores.addEllipse(in: CGRect(x: p.x - 2.6, y: p.y - 2.6, width: 5.2, height: 5.2))
            }
            inside.fill(stores, with: .color(Color(red: 0.90, green: 0.62, blue: 0.20).opacity(0.85)))
            inside.stroke(stores, with: .color(.black.opacity(0.35)), lineWidth: px)

            // New virus parts assembling while the virus is in charge.
            if hijack > 0, let infection {
                for k in 0..<Int(hijack * 7) {
                    let p = CGPoint(x: (CGFloat(cellHash(k, 91)) - 0.5) * (length - 24), y: (CGFloat(cellHash(k, 92)) - 0.5) * (width - 14))
                    inside.stroke(Self.hexagon(at: p, radius: 2.2), with: .color(infection.strain.colour.opacity(hijack)), lineWidth: 1.4 * px)
                }
            }
        }

        drawCRISPR(in: c, scale: scale)

        // Respiration proteins in the membrane glow while making ATP.
        let respiring = lab.morsels.contains { ($0.progress ?? 0) >= 2.5 }
        for (k, p) in CellShape.complexes.enumerated() {
            let lit = respiring ? 0.6 + 0.4 * sin(time * 8 + Double(k)) : 0
            if lit > 0 {
                c.fill(Path(ellipseIn: CGRect(x: p.x - 6, y: p.y - 6, width: 12, height: 12)), with: .color(Color.yellow.opacity(0.45 * lit)))
            }
            let box = Path(roundedRect: CGRect(x: p.x - 3, y: p.y - 2, width: 6, height: 4), cornerRadius: 1.2)
            c.fill(box, with: .color(lit > 0 ? Color(red: 1, green: 0.85, blue: 0.25) : Color(red: 0.45, green: 0.50, blue: 0.62)))
            c.stroke(box, with: .color(.black.opacity(0.5)), lineWidth: px)
        }

        // Flagellar motor at the rear pole, with protons streaming in.
        let motor = CGPoint(x: -half + wall, y: 0)
        for (radius, alpha) in [(4.0, 0.7), (2.2, 0.9)] {
            c.stroke(Path(ellipseIn: CGRect(x: motor.x - radius, y: motor.y - radius, width: radius * 2, height: radius * 2)),
                     with: .color(Color.red.opacity(alpha)), lineWidth: 1.4 * px)
        }
        let spin = time * (2 + 25 * swimming)
        var spoke = Path()
        spoke.move(to: CGPoint(x: motor.x + cos(spin) * 3.6, y: motor.y + sin(spin) * 3.6))
        spoke.addLine(to: CGPoint(x: motor.x - cos(spin) * 3.6, y: motor.y - sin(spin) * 3.6))
        c.stroke(spoke, with: .color(.red), lineWidth: 1.4 * px)
        for k in 0..<4 {
            let u = CGFloat((time * 1.5 + Double(k) / 4).truncatingRemainder(dividingBy: 1))
            let q = CGPoint(x: -half - 10 + 14 * u, y: (CGFloat(k) - 1.5) * 4 * (1 - u))
            c.fill(Path(ellipseIn: CGRect(x: q.x - 1, y: q.y - 1, width: 2, height: 2)), with: .color(.red.opacity(0.8)))
        }
    }

    /// The CRISPR array: a leader, then repeats (grey) and spacers (one per
    /// remembered virus, in its colour). It starts with one old spacer.
    private func drawCRISPR(in c: GraphicsContext, scale: CGFloat) {
        let px = 1 / scale
        let origin = CellShape.crispr
        c.fill(Path(roundedRect: CGRect(x: origin.x - 3, y: origin.y - 1.4, width: 3, height: 2.8), cornerRadius: 0.6),
               with: .color(Color(red: 0.30, green: 0.30, blue: 0.78)))
        let spacers: [Color] = [Color(red: 0.55, green: 0.55, blue: 0.60)] + lab.memory.compactMap { id in
            VirusStrain.all.first { $0.id == id }?.colour
        }
        var x = origin.x + 0.6
        for colour in spacers {
            var repeatMark = Path()
            repeatMark.move(to: CGPoint(x: x, y: origin.y))
            repeatMark.addLine(to: CGPoint(x: x + 0.8, y: origin.y - 1.2))
            repeatMark.addLine(to: CGPoint(x: x + 1.6, y: origin.y))
            repeatMark.addLine(to: CGPoint(x: x + 0.8, y: origin.y + 1.2))
            repeatMark.closeSubpath()
            c.fill(repeatMark, with: .color(Color(red: 0.40, green: 0.40, blue: 0.45)))
            c.fill(Path(roundedRect: CGRect(x: x + 1.9, y: origin.y - 1.1, width: 2.2, height: 2.2), cornerRadius: 0.4), with: .color(colour))
            c.stroke(Path(roundedRect: CGRect(x: x + 1.9, y: origin.y - 1.1, width: 2.2, height: 2.2), cornerRadius: 0.4),
                     with: .color(.black.opacity(0.4)), lineWidth: px)
            x += CellShape.spacerStep
        }
    }

    /// The end of the CRISPR array, where the next spacer goes.
    private var crisprEnd: CGPoint {
        CGPoint(x: CellShape.crispr.x + 0.6 + CGFloat(lab.memory.count + 1) * CellShape.spacerStep + 2, y: CellShape.crispr.y)
    }

    private func drawMorsel(_ morsel: Morsel, in c: GraphicsContext, time: Double) {
        func lerp(_ a: CGPoint, _ b: CGPoint, _ u: CGFloat) -> CGPoint {
            CGPoint(x: a.x + (b.x - a.x) * u, y: a.y + (b.y - a.y) * u)
        }
        func dot(_ q: CGPoint, _ r: CGFloat, _ color: Color) {
            c.fill(Path(ellipseIn: CGRect(x: q.x - r, y: q.y - r, width: r * 2, height: r * 2)), with: .color(color))
        }
        let crumb = Color(red: 0.70, green: 0.48, blue: 0.22)
        guard let t = morsel.progress else {
            // Drifting in.
            let p = morsel.position
            c.fill(Path(roundedRect: CGRect(x: p.x - 7, y: p.y - 3.5, width: 14, height: 7), cornerRadius: 2), with: .color(crumb.opacity(0.9)))
            return
        }
        let wallPoint = CellShape.surface(morsel.angle)
        let outside = morsel.target
        let seed = abs(Int(morsel.angle * 1000))
        let half = CellShape.half, width = CellShape.width
        let sugar = Color(red: 0.95, green: 0.70, blue: 0.20)
        let pyruvate = Color(red: 0.95, green: 0.45, blue: 0.15)
        let atp = Color(red: 1, green: 0.95, blue: 0.30)
        if t < 1 {
            // Enzymes released by the cell digest the food outside.
            let size = 7 * CGFloat(1 - t * 0.8)
            c.fill(Path(roundedRect: CGRect(x: outside.x - size, y: outside.y - size * 0.5, width: size * 2, height: size), cornerRadius: 2),
                   with: .color(crumb.opacity(0.9)))
            for k in 0..<6 {
                let e = Double(k) / 6 * 2 * .pi + time * 3
                dot(CGPoint(x: outside.x + CGFloat(cos(e)) * 9, y: outside.y + CGFloat(sin(e)) * 9), 1.4, Color(red: 0.30, green: 0.75, blue: 0.40))
            }
        } else if t < 2.5 {
            // Sugar is taken in and split into pyruvate (glycolysis).
            let u = CGFloat((t - 1) / 1.5)
            for k in 0..<3 {
                let spot = CGPoint(x: (CGFloat(cellHash(seed + k, 1)) - 0.5) * half * 0.6, y: (CGFloat(cellHash(seed + k, 2)) - 0.5) * width * 0.3)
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
                let spot = CGPoint(x: (CGFloat(cellHash(seed + k, 1)) - 0.5) * half * 0.6, y: (CGFloat(cellHash(seed + k, 2)) - 0.5) * width * 0.3)
                let complex = CellShape.complexes[(seed + k * 3) % CellShape.complexes.count]
                if u < 0.5 {
                    dot(lerp(spot, complex, u * 2), 1.5, pyruvate)
                } else {
                    // ATP sparks fly off to the storage granules at the poles.
                    let pole = CGPoint(x: (k % 2 == 0 ? 1 : -1) * (half - 12), y: 0)
                    for j in 0..<3 {
                        dot(lerp(complex, pole, min(1, (u - 0.5) * 2 + CGFloat(j) * 0.12)), 1.2, atp)
                    }
                }
            }
        }
    }

    // MARK: Viruses

    private func drawInfection(_ infection: Infection, in c: GraphicsContext, scale: CGFloat, renderer: MicroscopeRenderer, time: Double) {
        let strain = infection.strain
        let n = CellShape.outward(infection.angle)
        let inward = atan2(-Double(n.dy), -Double(n.dx))
        let u = infection.t / max(0.01, infection.duration)

        // The virus body (or, once its genes are in, its empty coat).
        var coat = c
        switch infection.stage {
        case .clearing: coat.opacity = max(0, 1 - u)
        case .inject where strain.id == "envelopedVirus": coat.opacity = 1 - 0.6 * u
        default: break
        }
        if let species = strain.species {
            var particle = Particle(kind: .organism(species), position: infection.position, radius: strain.radius,
                                    phase: strain.id == "tailedPhage" ? inward - .pi / 2 + 2 * .pi : inward + 2 * .pi)
            particle.heading = 0
            // The tailed phage's drawing sways with time; hold it still while docked.
            renderer.drawSpecimen(particle, in: coat, time: strain.id == "tailedPhage" ? -particle.phase : time)
        } else {
            let p = infection.position
            coat.fill(Path(ellipseIn: CGRect(x: p.x - strain.radius, y: p.y - strain.radius, width: strain.radius * 2, height: strain.radius * 2)),
                      with: .color(strain.colour))
        }

        // The virus genes inside the cell.
        let strand = genome(of: infection)
        let px = 1 / scale
        switch infection.stage {
        case .approach, .attach:
            break
        case .inject:
            drawStrand(strand, upTo: u, colour: strain.colour, in: c, px: px)
        case .takeover:
            drawStrand(strand, upTo: 1, colour: strain.colour, in: c, px: px, wiggle: time)
        case .restriction:
            // Purple scissors run along the strand and cut it in three places.
            drawPieces(strand, gap: 0.03 * min(1, u * 1.4), drift: 0, colour: strain.colour, in: c, px: px)
            for k in 0..<3 {
                let f = (Double(k) / 3 + infection.t * 0.35).truncatingRemainder(dividingBy: 1)
                let q = strand[min(strand.count - 1, Int(f * Double(strand.count - 1)))]
                drawScissors(at: q, time: time + Double(k), in: c, px: px)
            }
        case .casCut:
            // A Cas enzyme with its guide RNA travels from the CRISPR array to the invader and cuts it.
            let mid = strand[strand.count / 2]
            if u < 0.55 {
                drawStrand(strand, upTo: 1, colour: strain.colour, in: c, px: px)
                let v = CGFloat(u / 0.55)
                let from = CGPoint(x: CellShape.crispr.x + 4, y: CellShape.crispr.y)
                drawCas(at: CGPoint(x: from.x + (mid.x - from.x) * v, y: from.y + (mid.y - from.y) * v), colour: strain.colour, in: c, px: px)
            } else {
                let v = (u - 0.55) / 0.45
                drawPieces(strand, gap: 0.03, drift: CGFloat(v) * 3, colour: strain.colour, in: c, px: px)
                drawCas(at: mid, colour: strain.colour, in: c, px: px)
            }
        case .saveSpacer:
            // A snippet travels to the CRISPR array and becomes a new spacer.
            if strain.restrictable {
                drawPieces(strand, gap: 0.03, drift: 0, colour: strain.colour, in: c, px: px)
            } else {
                drawStrand(strand, upTo: 1, colour: strain.colour, in: c, px: px)
            }
            let from = strand[strand.count / 2], to = crisprEnd
            let v = CGFloat(min(1, u * 1.3))
            let q = CGPoint(x: from.x + (to.x - from.x) * v, y: from.y + (to.y - from.y) * v)
            c.fill(Path(roundedRect: CGRect(x: q.x - 1.1, y: q.y - 1.1, width: 2.2, height: 2.2), cornerRadius: 0.4), with: .color(strain.colour))
            drawCas(at: CGPoint(x: q.x + 1.6, y: q.y - 1.6), colour: nil, in: c, px: px)
        case .clearing:
            // The cut-up genes fall apart and are recycled.
            var faded = c
            faded.opacity = max(0, 1 - u)
            drawPieces(strand, gap: 0.03, drift: 3 + CGFloat(u) * 8, colour: strain.colour, in: faded, px: px)
        }
    }

    /// The virus genome as a wavy strand from the docking point into the cell.
    private func genome(of infection: Infection) -> [CGPoint] {
        let wall = CellShape.surface(infection.angle)
        let inner = CGPoint(x: wall.x * 0.25, y: wall.y * 0.05)
        let dx = inner.x - wall.x, dy = inner.y - wall.y
        let d = max(0.001, hypot(dx, dy))
        let perp = CGVector(dx: -dy / d, dy: dx / d)
        return (0...40).map { k in
            let f = CGFloat(k) / 40
            let w = CGFloat(sin(Double(f) * 22)) * 1.6
            return CGPoint(x: wall.x + dx * f + perp.dx * w, y: wall.y + dy * f + perp.dy * w)
        }
    }

    private func drawStrand(_ points: [CGPoint], upTo fraction: Double, colour: Color, in c: GraphicsContext, px: CGFloat,
                            wiggle: Double? = nil) {
        let count = max(2, Int(Double(points.count) * min(1, max(0, fraction))))
        var path = Path()
        for (k, p) in points.prefix(count).enumerated() {
            var q = p
            if let wiggle { q.y += CGFloat(sin(wiggle * 3 + Double(k) * 0.4)) * 0.6 }
            if k == 0 { path.move(to: q) } else { path.addLine(to: q) }
        }
        c.stroke(path, with: .color(colour), style: StrokeStyle(lineWidth: 2.4 * px, lineCap: .round, lineJoin: .round))
    }

    /// The strand cut into four pieces, `gap` (as a fraction) apart, drifting apart by `drift`.
    private func drawPieces(_ points: [CGPoint], gap: Double, drift: CGFloat, colour: Color, in c: GraphicsContext, px: CGFloat) {
        let n = points.count - 1
        for piece in 0..<4 {
            let a = Int((Double(piece) / 4 + (piece == 0 ? 0 : gap)) * Double(n))
            let b = Int((Double(piece + 1) / 4 - (piece == 3 ? 0 : gap)) * Double(n))
            guard b > a else { continue }
            let angle = Double(piece) * 1.9 + 0.4
            let offset = CGVector(dx: CGFloat(cos(angle)) * drift, dy: CGFloat(sin(angle)) * drift)
            var path = Path()
            for k in a...b {
                let q = CGPoint(x: points[k].x + offset.dx, y: points[k].y + offset.dy)
                if k == a { path.move(to: q) } else { path.addLine(to: q) }
            }
            c.stroke(path, with: .color(colour), style: StrokeStyle(lineWidth: 2.4 * px, lineCap: .round, lineJoin: .round))
        }
    }

    /// A restriction enzyme: a small purple pair of blades.
    private func drawScissors(at p: CGPoint, time: Double, in c: GraphicsContext, px: CGFloat) {
        let open = 0.35 + 0.3 * sin(time * 10)
        var blades = Path()
        for side in [-1.0, 1.0] {
            blades.move(to: CGPoint(x: p.x - 2.2, y: p.y + CGFloat(side * open) * 2))
            blades.addLine(to: CGPoint(x: p.x + 1.4, y: p.y - CGFloat(side * open) * 0.6))
        }
        c.stroke(blades, with: .color(Color(red: 0.55, green: 0.25, blue: 0.75)), style: StrokeStyle(lineWidth: 1.8 * px, lineCap: .round))
        for side in [-1.0, 1.0] {
            let q = CGPoint(x: p.x - 2.6, y: p.y + CGFloat(side * open) * 2.3)
            c.stroke(Path(ellipseIn: CGRect(x: q.x - 0.8, y: q.y - 0.8, width: 1.6, height: 1.6)),
                     with: .color(Color(red: 0.55, green: 0.25, blue: 0.75)), lineWidth: 1.4 * px)
        }
    }

    /// A Cas enzyme (green), carrying a guide RNA in the virus's colour.
    private func drawCas(at p: CGPoint, colour: Color?, in c: GraphicsContext, px: CGFloat) {
        c.fill(Path(ellipseIn: CGRect(x: p.x - 2.4, y: p.y - 1.8, width: 4.8, height: 3.6)), with: .color(Color(red: 0.30, green: 0.70, blue: 0.35)))
        c.stroke(Path(ellipseIn: CGRect(x: p.x - 2.4, y: p.y - 1.8, width: 4.8, height: 3.6)), with: .color(.black.opacity(0.5)), lineWidth: px)
        if let colour {
            var guide = Path()
            guide.move(to: CGPoint(x: p.x - 1.6, y: p.y))
            guide.addQuadCurve(to: CGPoint(x: p.x + 1.6, y: p.y), control: CGPoint(x: p.x, y: p.y + 1.6))
            c.stroke(guide, with: .color(colour), lineWidth: 1.4 * px)
        }
    }

    private static func hexagon(at p: CGPoint, radius r: CGFloat) -> Path {
        var path = Path()
        for k in 0..<6 {
            let a = Double(k) / 6 * 2 * .pi
            let q = CGPoint(x: p.x + CGFloat(cos(a)) * r, y: p.y + CGFloat(sin(a)) * r)
            if k == 0 { path.move(to: q) } else { path.addLine(to: q) }
        }
        path.closeSubpath()
        return path
    }

    // MARK: Labels and meters

    /// Hand-lettered labels in a row above and a row below the cell, with
    /// pencil arrows to the parts, as on an album plate; the water to the
    /// right of the cell stays free for feeding. Returns the label areas, for tapping.
    private func drawLabels(in context: GraphicsContext, size: CGSize, layout: LabLayout) -> [(CellPart, CGRect)] {
        let font = Font.custom(handFont, size: 15)
        let bold = Font.custom(handFontBold, size: 15)
        let marks = CellPart.allCases.map { ($0, layout.toScreen($0.anchor)) }
        // Parts in the upper half are labelled above, the rest below; keep the rows even.
        var above = marks.filter { $0.0.anchor.y < 0 }
        var below = marks.filter { $0.0.anchor.y >= 0 }
        while below.count > above.count + 1, let k = below.indices.min(by: { below[$0].0.anchor.y < below[$1].0.anchor.y }) {
            above.append(below.remove(at: k))
        }
        while above.count > below.count + 1, let k = above.indices.max(by: { above[$0].0.anchor.y < above[$1].0.anchor.y }) {
            below.append(above.remove(at: k))
        }

        let cellTop = layout.toScreen(CGPoint(x: 0, y: -CellShape.width / 2)).y
        let cellBottom = layout.toScreen(CGPoint(x: 0, y: CellShape.width / 2)).y
        let rowStart = size.width * 0.02, rowEnd = size.width * 0.98
        var hits: [(CellPart, CGRect)] = []
        for (isAbove, row) in [(true, above), (false, below)] {
            // Evenly spaced in the order of what they point at, so arrows don't cross.
            let sorted = row.sorted { $0.1.x < $1.1.x }
            let slot = (rowEnd - rowStart) / CGFloat(max(1, sorted.count))
            let labelWidth = slot - 14
            for (index, (part, point)) in sorted.enumerated() {
                let chosen = lab.selected == part
                let text = context.resolve(Text(part.label).font(chosen ? bold : font).foregroundStyle(chosen ? Color.orange : graphite))
                let measured = text.measure(in: CGSize(width: labelWidth, height: 400))
                let centreX = rowStart + slot * (CGFloat(index) + 0.5)
                let x = min(max(centreX - measured.width / 2, 8), size.width - measured.width - 8)
                let rect = isAbove
                    ? CGRect(x: x, y: cellTop - 90 - measured.height, width: measured.width, height: measured.height)
                    : CGRect(x: x, y: cellBottom + 90, width: measured.width, height: measured.height)
                context.draw(text, in: rect)
                let start = CGPoint(x: rect.midX, y: isAbove ? rect.maxY + 4 : rect.minY - 4)
                drawPencilArrow(from: start, to: point, bend: index % 2 == 0 ? 1 : -1, in: context)
                hits.append((part, rect.insetBy(dx: -4, dy: -4)))
            }
        }
        return hits
    }

    /// The energy reserve and health, as two pencil gauges.
    private func drawMeters(in context: GraphicsContext, size: CGSize) {
        let gauges: [(String, Double, Color)] = [
            ("Energy (ATP reserve)", lab.energy, Color(red: 0.90, green: 0.62, blue: 0.20)),
            ("Health", lab.health, Color(red: 0.40, green: 0.65, blue: 0.35)),
        ]
        for (k, (title, value, colour)) in gauges.enumerated() {
            let x = 24 + CGFloat(k) * 230, y = size.height - 74
            context.draw(Text(title).font(.custom(handFont, size: 15)).foregroundStyle(ink), at: CGPoint(x: x, y: y), anchor: .bottomLeading)
            let bar = CGRect(x: x, y: y + 4, width: 200, height: 12)
            context.fill(Path(roundedRect: CGRect(x: bar.minX, y: bar.minY, width: bar.width * value, height: bar.height), cornerRadius: 4),
                         with: .color(colour))
            context.stroke(Path(roundedRect: bar, cornerRadius: 4), with: .color(ink.opacity(0.7)), lineWidth: 1.2)
        }
    }
}

#Preview("Cell lab") {
    CellLabView {}
        .frame(width: 1366, height: 1024)
}

#Preview("Virus attack and a meal") {
    let lab = CellLab()
    lab.release(VirusStrain.all[0])
    lab.feed()
    lab.selected = .crispr
    return CellLabView(lab: lab) {}
        .frame(width: 1366, height: 1024)
}

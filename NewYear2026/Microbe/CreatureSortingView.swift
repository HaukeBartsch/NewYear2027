//
//  CreatureSortingView.swift
//  NewYear2026
//
//  A sorting table for the field album: one live creature for every page,
//  roaming freely until you pick how to sort them. Then each creature swims
//  purposefully to its place in a grid – left to right and top to bottom for
//  one property, or columns by one property and rows by a second – turns to
//  face up, and once the last one has arrived they all turn round and back.
//

import SwiftUI

private let paper = Color(red: 0.95, green: 0.92, blue: 0.84)
private let ink = Color(red: 0.27, green: 0.23, blue: 0.2)
private let handFont = "Noteworthy-Light"
private let handFontBold = "Noteworthy-Bold"

/// A world for the renderer to consult (e.g. water quality for algae colour).
private enum SortingReference {
    static let world = MicrobeWorld()
}

// MARK: - Sort keys

/// A property the creatures can be sorted by.
enum CreatureSortKey: String, CaseIterable, Identifiable {
    case name, family, group, size, rarity, layer, found, finder

    var id: String { rawValue }

    var title: String {
        switch self {
        case .name: "Name"
        case .family: "Family"
        case .group: "Group"
        case .size: "Size"
        case .rarity: "Rarity"
        case .layer: "Layer found in"
        case .found: "Date found"
        case .finder: "Finder"
        }
    }

    var symbol: String {
        switch self {
        case .name: "textformat"
        case .family: "list.bullet.indent"
        case .group: "square.stack.3d.up"
        case .size: "arrow.up.left.and.arrow.down.right"
        case .rarity: "sparkles"
        case .layer: "square.3.layers.3d"
        case .found: "calendar"
        case .finder: "person.2"
        }
    }
}

/// How one sort key divides the creatures: a sort value for each creature,
/// and the category (column or row) it falls in.
private struct SortAxis {
    var labels: [String]
    /// Category of each creature (index into `labels`).
    var bin: [Int]
    /// Sort value of each creature; ties are broken by Latin name.
    var order: [Double]

    init(_ key: CreatureSortKey, creatures: [SortingSwarm.Creature]) {
        let n = creatures.count
        switch key {
        case .name:
            let latin = creatures.map { PlateTitle($0.sketch).latin }
            order = Self.ranks(of: latin)
            (labels, bin) = Self.letterRanges(latin)
        case .family:
            // Alphabetical by family, and by Latin name within a family.
            let titles = creatures.map { PlateTitle($0.sketch) }
            order = Self.ranks(of: titles.map { "\($0.family)\u{1}\($0.latin)" })
            (labels, bin) = Self.letterRanges(titles.map(\.family))
        case .group:
            let all = SpeciesGroup.allCases
            let values = creatures.map { all.firstIndex(of: $0.species.group) ?? all.count - 1 }
            order = values.map(Double.init)
            (labels, bin) = Self.categories(values, label: { "\(all[$0].icon) \(all[$0].title)" })
        case .size:
            order = creatures.map { Double($0.species.radius) }
            (labels, bin) = Self.quantiles(order, names: ["Tiny", "Small", "Medium", "Large", "Giant"])
        case .rarity:
            let all = Rarity.allCases
            let values = creatures.map { all.firstIndex(of: $0.species.rarity) ?? 0 }
            order = values.map(Double.init)
            let names = ["Common", "Uncommon", "Rare", "Very rare"]
            (labels, bin) = Self.categories(values, label: { names[$0] })
        case .layer:
            let values = creatures.map(\.sketch.stratum.rawValue)
            order = values.map(Double.init)
            (labels, bin) = Self.categories(values, label: { Stratum(rawValue: $0)?.title ?? "" })
        case .found:
            let dates = creatures.map(\.sketch.date)
            order = dates.map(\.timeIntervalSinceReferenceDate)
            let bins = Self.quantiles(order, names: Array(repeating: "", count: 5)).1
            let count = (bins.max() ?? 0) + 1
            labels = (0..<count).map { b in
                let inBin = zip(bins, dates).filter { $0.0 == b }.map(\.1)
                let style = Date.FormatStyle.dateTime.month(.abbreviated).day()
                guard let first = inBin.min(), let last = inBin.max() else { return "" }
                let a = first.formatted(style), z = last.formatted(style)
                return a == z ? a : "\(a) – \(z)"
            }
            bin = bins
        case .finder:
            let finders = creatures.map(\.sketch.finder)
            let names = Array(Set(finders)).sorted()
            let values = finders.map { names.firstIndex(of: $0) ?? 0 }
            order = values.map(Double.init)
            (labels, bin) = Self.categories(values, label: { names[$0] })
        }
    }

    /// Initial letters of `names`, merged into about six evenly filled ranges ("A–C").
    private static func letterRanges(_ names: [String]) -> ([String], [Int]) {
        let initials = names.map { String($0.prefix(1)).uppercased() }
        let letters = Array(Set(initials)).sorted()
        let counts = letters.map { letter in initials.count { $0 == letter } }
        var groups: [[String]] = [[]]
        var filled = 0
        let target = max(1, names.count / 6)
        for (letter, count) in zip(letters, counts) {
            if filled >= target, !(groups.last?.isEmpty ?? true) {
                groups.append([])
                filled = 0
            }
            groups[groups.count - 1].append(letter)
            filled += count
        }
        let labels = groups.map { $0.count > 1 ? "\($0.first ?? "")–\($0.last ?? "")" : ($0.first ?? "") }
        return (labels, initials.map { letter in groups.firstIndex { $0.contains(letter) } ?? 0 })
    }

    /// Rank of each string in alphabetical order.
    private static func ranks(of names: [String]) -> [Double] {
        let sorted = names.indices.sorted { names[$0].localizedStandardCompare(names[$1]) == .orderedAscending }
        var rank = Array(repeating: 0.0, count: names.count)
        for (r, i) in sorted.enumerated() { rank[i] = Double(r) }
        return rank
    }

    /// Distinct values as categories, in their natural order; unused ones are left out.
    private static func categories(_ values: [Int], label: (Int) -> String) -> ([String], [Int]) {
        let used = Array(Set(values)).sorted()
        return (used.map(label), values.map { used.firstIndex(of: $0) ?? 0 })
    }

    /// Splits continuous values into up to `names.count` equally filled bins;
    /// equal values always share a bin.
    private static func quantiles(_ values: [Double], names: [String]) -> ([String], [Int]) {
        let n = values.count
        let count = max(1, min(names.count, n))
        let sorted = values.sorted()
        // Upper edge of each bin.
        let edges = (1..<count).map { k in sorted[min(n - 1, k * n / count)] }
        let raw = values.map { v in edges.count { v >= $0 } }
        let used = Array(Set(raw)).sorted()
        let labelled = count == names.count ? names : Array(names.prefix(count))
        return (used.map { labelled[$0] }, raw.map { used.firstIndex(of: $0) ?? 0 })
    }
}

// MARK: - Layout

/// Where every creature belongs, and the headings of the table.
private struct SortLayout {
    var targets: [CGPoint]
    var size: CGSize
    var columnLabels: [(String, CGRect)] = []
    var rowLabels: [(String, CGRect)] = []
    var cells: [CGRect] = []

    static let slot: CGFloat = 110

    /// Columns for `n` creatures that fill a view of `aspect` (width / height).
    static func columns(for n: Int, aspect: CGFloat) -> Int {
        max(1, Int((Double(n) * Double(aspect)).squareRoot().rounded(.up)))
    }

    /// The free-roaming area: as big as the single-key grid.
    static func freeArea(for n: Int, aspect: CGFloat) -> CGSize {
        let columns = columns(for: n, aspect: aspect)
        let rows = max(1, (n + columns - 1) / columns)
        return CGSize(width: CGFloat(columns + 1) * slot, height: CGFloat(rows + 1) * slot)
    }

    /// One key: in order, left to right and top to bottom.
    init(single axis: SortAxis, latin: [String], aspect: CGFloat) {
        let n = latin.count
        let order = latin.indices.sorted { a, b in
            axis.order[a] != axis.order[b] ? axis.order[a] < axis.order[b]
                : latin[a].localizedStandardCompare(latin[b]) == .orderedAscending
        }
        let columns = Self.columns(for: n, aspect: aspect)
        let rows = max(1, (n + columns - 1) / columns)
        let margin = Self.slot / 2
        targets = Array(repeating: .zero, count: n)
        for (k, i) in order.enumerated() {
            targets[i] = CGPoint(x: margin + (CGFloat(k % columns) + 0.5) * Self.slot,
                                 y: margin + (CGFloat(k / columns) + 0.5) * Self.slot)
        }
        size = CGSize(width: CGFloat(columns) * Self.slot + margin * 2, height: CGFloat(rows) * Self.slot + margin * 2)
    }

    /// Two keys: columns by the first, rows by the second.
    init(columns x: SortAxis, rows y: SortAxis, latin: [String]) {
        let n = latin.count
        let nx = x.labels.count, ny = y.labels.count
        var members = Array(repeating: Array(repeating: [Int](), count: ny), count: nx)
        for i in 0..<n { members[x.bin[i]][y.bin[i]].append(i) }
        // Each column is as wide as its fullest cell needs; each row as tall as its fullest cell.
        let widths = (0..<nx).map { c in
            max(1, Int(Double(members[c].map(\.count).max() ?? 1).squareRoot().rounded(.up)))
        }
        let heights = (0..<ny).map { r in
            max(1, (0..<nx).map { c in (members[c][r].count + widths[c] - 1) / widths[c] }.max() ?? 1)
        }
        let slot = Self.slot, gap = slot * 0.35
        let left: CGFloat = 260, top: CGFloat = 90
        var xs: [CGFloat] = [], ys: [CGFloat] = []
        var cursor = left
        for w in widths {
            xs.append(cursor)
            cursor += CGFloat(w) * slot + gap
        }
        let width = cursor + slot * 0.3
        cursor = top
        for h in heights {
            ys.append(cursor)
            cursor += CGFloat(h) * slot + gap
        }
        let height = cursor + slot * 0.3

        targets = Array(repeating: .zero, count: n)
        for c in 0..<nx {
            columnLabels.append((x.labels[c], CGRect(x: xs[c] - gap / 2, y: 10, width: CGFloat(widths[c]) * slot + gap, height: top - 20)))
            for r in 0..<ny {
                let cell = CGRect(x: xs[c], y: ys[r], width: CGFloat(widths[c]) * slot, height: CGFloat(heights[r]) * slot)
                cells.append(cell)
                let sorted = members[c][r].sorted { latin[$0].localizedStandardCompare(latin[$1]) == .orderedAscending }
                for (k, i) in sorted.enumerated() {
                    targets[i] = CGPoint(x: cell.minX + (CGFloat(k % widths[c]) + 0.5) * slot,
                                         y: cell.minY + (CGFloat(k / widths[c]) + 0.5) * slot)
                }
            }
        }
        for r in 0..<ny {
            rowLabels.append((y.labels[r], CGRect(x: 16, y: ys[r], width: left - 40, height: CGFloat(heights[r]) * slot)))
        }
        size = CGSize(width: width, height: height)
    }
}

// MARK: - Simulation

/// The creatures on the sorting table and the camera looking at them. Not
/// observed: the table is redrawn every frame anyway.
final class SortingSwarm {
    struct Creature {
        let sketch: SpecimenSketch
        let species: Species
        var position: CGPoint
        /// Direction the creature faces (radians; −π/2 is up).
        var angle: Double
        var speed: Double = 0
        var turn: Double = 0
        var target: CGPoint?
        var arrived = false
        let maxSpeed: Double
        let drawRadius: CGFloat
        /// Shifts its animation so neighbours don't move in step.
        let timeOffset: Double
    }

    private(set) var creatures: [Creature]
    fileprivate private(set) var layout: SortLayout?
    private(set) var area: CGSize
    private(set) var celebrationStart: Double?
    private var lastTime: Double?
    private var aspect: CGFloat

    // Camera: screen = world × zoom + pan.
    var zoom: CGFloat = 1
    var pan: CGPoint = .zero
    private var cameraGoal: (zoom: CGFloat, pan: CGPoint)?
    var gestureZoom: CGFloat?
    var gesturePan: CGPoint?

    var arrivedCount: Int { creatures.count { $0.arrived } }

    /// The creature zoomed in on (index into `creatures`): it stops without
    /// turning, and is labelled like an album plate. Set by the view every frame.
    var focused: Int?

    init(pages: [SpecimenSketch], aspect: CGFloat) {
        self.aspect = aspect
        let area = SortLayout.freeArea(for: pages.count, aspect: aspect)
        self.area = area
        creatures = pages.map { sketch in
            let species = Species.of(sketch)
            return Creature(sketch: sketch, species: species,
                            position: CGPoint(x: .random(in: 40...max(41, area.width - 40)), y: .random(in: 40...max(41, area.height - 40))),
                            angle: .random(in: -.pi ... .pi),
                            maxSpeed: .random(in: 170...260),
                            drawRadius: 14 + 22 * CGFloat((min(Double(species.radius), 150) / 150).squareRoot()),
                            timeOffset: .random(in: 0...100))
        }
    }

    /// Shapes the roaming area (and single-key grids) to a view of `aspect`
    /// (width / height). The first time, the creatures are scattered over it.
    func adapt(to aspect: CGFloat) {
        guard aspect.isFinite, aspect > 0 else { return }
        let first = !hasAdapted
        hasAdapted = true
        guard first || abs(aspect - self.aspect) > 0.01 else { return }
        self.aspect = aspect
        if layout == nil {
            area = SortLayout.freeArea(for: creatures.count, aspect: aspect)
        } else {
            // Re-lay the grid for the new shape.
            sort(by: keys.primary, then: keys.secondary)
        }
        if first {
            for k in creatures.indices {
                creatures[k].position = CGPoint(x: .random(in: 40...max(41, area.width - 40)),
                                                y: .random(in: 40...max(41, area.height - 40)))
            }
        }
    }
    private var hasAdapted = false
    private var keys: (primary: CreatureSortKey?, secondary: CreatureSortKey?) = (nil, nil)

    /// Sends every creature to its place for `primary` (and `secondary`), or lets them roam.
    func sort(by primary: CreatureSortKey?, then secondary: CreatureSortKey?) {
        celebrationStart = nil
        keys = (primary, secondary)
        guard let primary else {
            layout = nil
            area = SortLayout.freeArea(for: creatures.count, aspect: aspect)
            for k in creatures.indices {
                creatures[k].target = nil
                creatures[k].arrived = false
            }
            return
        }
        let latin = creatures.map { PlateTitle($0.sketch).latin }
        let x = SortAxis(primary, creatures: creatures)
        let layout = if let secondary, secondary != primary {
            SortLayout(columns: x, rows: SortAxis(secondary, creatures: creatures), latin: latin)
        } else {
            SortLayout(single: x, latin: latin, aspect: aspect)
        }
        self.layout = layout
        area = layout.size
        for k in creatures.indices {
            creatures[k].target = layout.targets[k]
            creatures[k].arrived = false
        }
    }

    /// Moves the camera smoothly so the whole table fits a view of `size`.
    func fit(in size: CGSize, animated: Bool = true) {
        guard size.width > 0, size.height > 0 else { return }
        let z = min(size.width / area.width, size.height / area.height) * 0.96
        let goal = (zoom: z, pan: CGPoint(x: (size.width - area.width * z) / 2, y: (size.height - area.height * z) / 2))
        if animated {
            cameraGoal = goal
        } else {
            (zoom, pan) = (goal.zoom, goal.pan)
        }
    }

    func cancelCameraMove() { cameraGoal = nil }

    /// Zooms by `factor` around a point on the screen.
    func zoom(by factor: CGFloat, around point: CGPoint, from base: (zoom: CGFloat, pan: CGPoint)) {
        let z = min(12, max(0.05, base.zoom * factor))
        let s = z / base.zoom
        zoom = z
        pan = CGPoint(x: point.x - (point.x - base.pan.x) * s, y: point.y - (point.y - base.pan.y) * s)
    }

    /// Advances the creatures to `now` (seconds).
    func step(to now: Double) {
        let dt = min(0.1, max(0, now - (lastTime ?? now)))
        lastTime = now
        if let goal = cameraGoal {
            let f = min(1, dt * 5)
            zoom += (goal.zoom - zoom) * f
            pan = CGPoint(x: pan.x + (goal.pan.x - pan.x) * f, y: pan.y + (goal.pan.y - pan.y) * f)
            if abs(goal.zoom - zoom) < 0.0005 * goal.zoom { cameraGoal = nil }
        }
        guard dt > 0 else { return }

        let up = -Double.pi / 2
        for k in creatures.indices {
            var c = creatures[k]
            if k == focused, c.target == nil || c.arrived {
                // Looked at closely: hold still, keeping the angle it has, so
                // the labels appear straight away.
                c.speed *= 1 - min(1, dt * 4)
                c.position.x += cos(c.angle) * c.speed * dt
                c.position.y += sin(c.angle) * c.speed * dt
            } else if let target = c.target {
                if c.arrived {
                    // In place: turn to face up.
                    let diff = Self.difference(up, c.angle)
                    c.angle += max(-3 * dt, min(3 * dt, diff))
                } else {
                    seek(&c, target, dt: dt)
                }
            } else {
                roam(&c, dt: dt, time: now)
            }
            creatures[k] = c
        }

        // When the last creature stands upright in its place, they all turn round and back.
        // The one being looked at keeps its angle and catches up afterwards.
        if layout != nil, celebrationStart == nil,
           creatures.indices.allSatisfy({ k in
               creatures[k].arrived && (k == focused || abs(Self.difference(up, creatures[k].angle)) < 0.01)
           }) {
            celebrationStart = now
        }
        if let start = celebrationStart {
            let swing = Self.celebrationTurn(at: now - start)
            for k in creatures.indices where k != focused {
                // Catch up smoothly with the others after being looked at.
                let diff = Self.difference(up + swing, creatures[k].angle)
                creatures[k].angle += max(-6 * dt, min(6 * dt, diff))
            }
        }
    }

    /// Swims purposefully towards `target`, slowing down to arrive.
    private func seek(_ c: inout Creature, _ target: CGPoint, dt: Double) {
        let dx = Double(target.x - c.position.x), dy = Double(target.y - c.position.y)
        let distance = hypot(dx, dy)
        if distance < 1 {
            c.position = target
            c.arrived = true
            c.speed = 0
            return
        }
        let diff = Self.difference(atan2(dy, dx), c.angle)
        c.angle += max(-4 * dt, min(4 * dt, diff))
        let wanted = min(c.maxSpeed, distance * 2.2 + 8)
        c.speed += (wanted - c.speed) * min(1, dt * 3)
        if distance < 30 {
            // Close in directly so it doesn't circle its place.
            let stepLength = min(distance, c.speed * dt)
            c.position.x += dx / distance * stepLength
            c.position.y += dy / distance * stepLength
        } else {
            let stepLength = c.speed * dt * max(0.15, cos(diff))
            c.position.x += cos(c.angle) * stepLength
            c.position.y += sin(c.angle) * stepLength
        }
    }

    /// Wanders about, turning back from the edges of the table.
    private func roam(_ c: inout Creature, dt: Double, time: Double) {
        c.turn += Double.random(in: -1...1) * dt * 2
        c.turn *= 1 - min(1, dt * 0.8)
        c.angle += (c.turn + 0.35 * sin(time * 0.4 + c.timeOffset)) * dt
        let edge: CGFloat = 70
        let p = c.position
        if p.x < edge || p.y < edge || p.x > area.width - edge || p.y > area.height - edge {
            let home = atan2(Double(area.height / 2 - p.y), Double(area.width / 2 - p.x))
            let diff = Self.difference(home, c.angle)
            c.angle += max(-2 * dt, min(2 * dt, diff))
        }
        c.speed += (c.maxSpeed * 0.22 - c.speed) * min(1, dt)
        c.position.x += cos(c.angle) * c.speed * dt
        c.position.y += sin(c.angle) * c.speed * dt
    }

    /// How far (radians) the creatures have turned from up, `t` seconds into
    /// the celebration: once round by 180°, then halfway back, and they stay at 90°.
    static func celebrationTurn(at t: Double) -> Double {
        func ease(_ u: Double) -> Double { 0.5 - 0.5 * cos(.pi * min(1, max(0, u))) }
        if t < 2 { return .pi * ease(t / 2) }
        return .pi - .pi / 2 * ease((t - 2) / 1.5)
    }

    /// Signed angle from `b` to `a`, in −π…π.
    static func difference(_ a: Double, _ b: Double) -> Double {
        atan2(sin(a - b), cos(a - b))
    }
}

// MARK: - View

struct CreatureSortingView: View {
    let album: FieldAlbum
    let onClose: () -> Void

    @State private var swarm: SortingSwarm
    @State private var primary: CreatureSortKey?
    @State private var secondary: CreatureSortKey?
    @State private var viewSize: CGSize = .zero
    private let closeUp: Int?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// - Parameters:
    ///   - primary, secondary: how the creatures start out sorted (`nil`: roaming).
    ///   - closeUp: start zoomed in on the creature for this album page (for previews).
    init(album: FieldAlbum, primary: CreatureSortKey? = nil, secondary: CreatureSortKey? = nil, closeUp: Int? = nil,
         onClose: @escaping () -> Void) {
        self.album = album
        self.onClose = onClose
        self.closeUp = closeUp
        let swarm = SortingSwarm(pages: album.pages, aspect: 1.4)
        swarm.sort(by: primary, then: secondary)
        _swarm = State(initialValue: swarm)
        _primary = State(initialValue: primary)
        _secondary = State(initialValue: secondary)
    }

    var body: some View {
        VStack(spacing: 0) {
            controls
            GeometryReader { proxy in
                table
                    .onChange(of: proxy.size, initial: true) { _, size in
                        guard size.width > 0, size.height > 0 else { return }
                        let first = viewSize == .zero
                        viewSize = size
                        swarm.adapt(to: size.width / size.height)
                        swarm.fit(in: size, animated: !first)
                        if first, let closeUp, swarm.creatures.indices.contains(closeUp) {
                            let creature = swarm.creatures[closeUp]
                            let spot = creature.target ?? creature.position
                            swarm.zoom = min(size.width, size.height) * 0.16 / creature.drawRadius
                            swarm.pan = CGPoint(x: size.width / 2 - spot.x * swarm.zoom, y: size.height / 2 - spot.y * swarm.zoom)
                        }
                    }
            }
            .clipped()
        }
        .background(paper.ignoresSafeArea())
        .onChange(of: primary) { _, key in
            if key == nil || key == secondary { secondary = nil }
            resort()
        }
        .onChange(of: secondary) { resort() }
    }

    private func resort() {
        swarm.sort(by: primary, then: secondary)
        swarm.fit(in: viewSize)
    }

    // MARK: Controls

    private var controls: some View {
        HStack(spacing: 16) {
            Text("Sorting Table")
                .font(.custom(handFontBold, size: 26))
            Text("\(album.pages.count) creatures")
                .font(.custom(handFont, size: 16))
                .opacity(0.75)
            Spacer()
            keyMenu("Sort by", selection: $primary, excluding: nil)
            Image(systemName: "arrow.right")
                .opacity(primary == nil ? 0.3 : 0.7)
                .accessibilityHidden(true)
            keyMenu("then rows by", selection: $secondary, excluding: primary)
                .disabled(primary == nil)
            Button("Let them roam", systemImage: "shuffle") {
                primary = nil
                secondary = nil
            }
            .disabled(primary == nil)
            Divider().frame(height: 28)
            Button("Zoom out", systemImage: "minus.magnifyingglass") { zoomStep(1 / 1.5) }
            Button("Zoom in", systemImage: "plus.magnifyingglass") { zoomStep(1.5) }
            Button("Fit all", systemImage: "arrow.up.left.and.down.right.magnifyingglass") { swarm.fit(in: viewSize) }
            Button("Close", systemImage: "xmark.circle.fill", action: onClose)
                .font(.title)
        }
        .labelStyle(.iconOnly)
        .buttonStyle(.bordered)
        .foregroundStyle(Color(red: 0.95, green: 0.90, blue: 0.80))
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .background(Color(red: 0.2, green: 0.14, blue: 0.09))
    }

    private func keyMenu(_ title: String, selection: Binding<CreatureSortKey?>, excluding: CreatureSortKey?) -> some View {
        Menu {
            Picker(title, selection: selection) {
                Text("Nothing").tag(CreatureSortKey?.none)
                ForEach(CreatureSortKey.allCases.filter { $0 != excluding }) { key in
                    Label(key.title, systemImage: key.symbol).tag(Optional(key))
                }
            }
        } label: {
            Label("\(title): \(selection.wrappedValue?.title ?? "–")", systemImage: selection.wrappedValue?.symbol ?? "line.3.horizontal.decrease")
                .labelStyle(.titleAndIcon)
                .font(.custom(handFont, size: 17))
        }
        .menuStyle(.button)
    }

    private func zoomStep(_ factor: CGFloat) {
        swarm.cancelCameraMove()
        let centre = CGPoint(x: viewSize.width / 2, y: viewSize.height / 2)
        swarm.zoom(by: factor, around: centre, from: (swarm.zoom, swarm.pan))
    }

    // MARK: Table

    private var table: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30)) { timeline in
            let now = timeline.date.timeIntervalSinceReferenceDate
            Canvas { context, size in
                swarm.step(to: now)
                draw(swarm, in: context, size: size, clock: reduceMotion ? 0 : now.truncatingRemainder(dividingBy: 10_000))
            }
        }
        .contentShape(.rect)
        .gesture(SimultaneousGesture(panGesture, zoomGesture))
        .onTapGesture(count: 2) { swarm.fit(in: viewSize) }
        .accessibilityElement()
        .accessibilityLabel(accessibilitySummary)
    }

    private var accessibilitySummary: String {
        let count = album.pages.count
        guard let primary else { return "\(count) creatures roaming freely" }
        if let secondary { return "\(count) creatures sorted into columns by \(primary.title) and rows by \(secondary.title)" }
        return "\(count) creatures sorted by \(primary.title)"
    }

    private var panGesture: some Gesture {
        DragGesture(minimumDistance: 2)
            .onChanged { value in
                swarm.cancelCameraMove()
                let base = swarm.gesturePan ?? swarm.pan
                swarm.gesturePan = base
                swarm.pan = CGPoint(x: base.x + value.translation.width, y: base.y + value.translation.height)
            }
            .onEnded { _ in swarm.gesturePan = nil }
    }

    private var zoomGesture: some Gesture {
        MagnifyGesture()
            .onChanged { value in
                swarm.cancelCameraMove()
                if swarm.gestureZoom == nil {
                    swarm.gestureZoom = swarm.zoom
                    swarm.gesturePan = swarm.pan
                }
                swarm.zoom(by: value.magnification, around: value.startLocation,
                           from: (swarm.gestureZoom ?? swarm.zoom, swarm.gesturePan ?? swarm.pan))
            }
            .onEnded { _ in
                swarm.gestureZoom = nil
                swarm.gesturePan = nil
            }
    }

    private func draw(_ swarm: SortingSwarm, in context: GraphicsContext, size: CGSize, clock: Double) {
        var world = context
        world.translateBy(x: swarm.pan.x, y: swarm.pan.y)
        world.scaleBy(x: swarm.zoom, y: swarm.zoom)

        // The table top and, when sorted, the table's cells and headings.
        let area = CGRect(origin: .zero, size: swarm.area)
        world.fill(Path(roundedRect: area, cornerRadius: 24), with: .color(.white.opacity(0.35)))
        world.stroke(Path(roundedRect: area, cornerRadius: 24), with: .color(ink.opacity(0.25)), lineWidth: 2)
        if let layout = swarm.layout {
            for cell in layout.cells {
                world.stroke(Path(roundedRect: cell.insetBy(dx: -6, dy: -6), cornerRadius: 14),
                             with: .color(ink.opacity(0.2)), style: StrokeStyle(lineWidth: 1.5, dash: [6, 5]))
            }
            for (label, rect) in layout.columnLabels {
                world.draw(Text(label).font(.custom(handFontBold, size: 26)).foregroundStyle(ink), in: rect)
            }
            for (label, rect) in layout.rowLabels {
                let text = world.resolve(Text(label).font(.custom(handFontBold, size: 26)).foregroundStyle(ink))
                world.draw(text, at: CGPoint(x: rect.maxX, y: rect.midY), anchor: .trailing)
            }
        }

        // Only draw what is on screen; tiny creatures become simple specks.
        let visible = CGRect(x: -swarm.pan.x / swarm.zoom, y: -swarm.pan.y / swarm.zoom,
                             width: size.width / swarm.zoom, height: size.height / swarm.zoom)
        let renderer = MicroscopeRenderer(world: SortingReference.world, size: size)
        let focus = focusedCreature(in: swarm, size: size)
        swarm.focused = focus?.index
        for (index, creature) in swarm.creatures.enumerated() where index != focus?.index {
            let reach = creature.drawRadius * 3
            guard visible.insetBy(dx: -reach, dy: -reach).contains(creature.position) else { continue }
            var local = world
            local.translateBy(x: creature.position.x, y: creature.position.y)
            local.rotate(by: .radians(creature.angle))
            if creature.drawRadius * swarm.zoom < 4 {
                let r = creature.drawRadius
                local.fill(Path(ellipseIn: CGRect(x: -r, y: -r * 0.6, width: r * 2, height: r * 1.2)), with: .color(ink.opacity(0.45)))
                continue
            }
            drawCreature(creature, in: local, renderer: renderer, time: clock + creature.timeOffset)
        }
        if let focus {
            drawPlate(of: focus.index, fade: focus.fade, swarm: swarm, in: context, world: world, size: size,
                      renderer: renderer, time: clock + swarm.creatures[focus.index].timeOffset)
        }

        // Progress, in the corner of the screen.
        let status: String
        if swarm.layout == nil {
            status = "Roaming freely – choose how to sort them"
        } else if swarm.celebrationStart != nil {
            status = "All \(swarm.creatures.count) in place!"
        } else {
            status = "\(swarm.arrivedCount) of \(swarm.creatures.count) in place"
        }
        context.draw(Text(status).font(.custom(handFont, size: 18)).foregroundStyle(ink.opacity(0.8)),
                     at: CGPoint(x: 20, y: size.height - 16), anchor: .bottomLeading)
    }

    // MARK: Close-up

    /// The creature nearest the middle of the screen once it is drawn large
    /// enough to label, and how far its labels have faded in (0…1).
    private func focusedCreature(in swarm: SortingSwarm, size: CGSize) -> (index: Int, fade: Double)? {
        let short = min(size.width, size.height)
        guard short > 0 else { return nil }
        let centre = CGPoint(x: size.width / 2, y: size.height / 2)
        var best: (index: Int, distance: CGFloat, fade: Double)?
        for (index, creature) in swarm.creatures.enumerated() {
            let radius = creature.drawRadius * swarm.zoom
            let fade = Double((radius / short - 0.09) / 0.04)
            guard fade > 0 else { continue }
            let p = CGPoint(x: swarm.pan.x + creature.position.x * swarm.zoom, y: swarm.pan.y + creature.position.y * swarm.zoom)
            let distance = hypot(p.x - centre.x, p.y - centre.y)
            // Only one roughly in the middle of the screen.
            guard distance < short * 0.3, distance < best?.distance ?? .infinity else { continue }
            best = (index, distance, min(1, fade))
        }
        return best.map { ($0.index, $0.fade) }
    }

    /// The focused creature on a patch of paper, with hand-lettered labels and
    /// pencil arrows to its anatomy, its names and its field note – as in the album.
    private func drawPlate(of index: Int, fade: Double, swarm: SortingSwarm, in context: GraphicsContext, world: GraphicsContext,
                           size: CGSize, renderer: MicroscopeRenderer, time: Double) {
        let creature = swarm.creatures[index]
        let species = creature.species
        let title = PlateTitle(creature.sketch)
        let centre = CGPoint(x: swarm.pan.x + creature.position.x * swarm.zoom, y: swarm.pan.y + creature.position.y * swarm.zoom)
        // Anatomy marks on the screen; the plate leaves room for all of them.
        let cosA = cos(creature.angle), sinA = sin(creature.angle)
        let points = anatomyMarks(of: creature, time: time).map { mark in
            AnatomyMark(label: mark.label, point: CGPoint(x: centre.x + (mark.point.x * cosA - mark.point.y * sinA) * swarm.zoom,
                                                          y: centre.y + (mark.point.x * sinA + mark.point.y * cosA) * swarm.zoom))
        }
        let body = creature.drawRadius * swarm.zoom * 1.3
        let reach = max(body, (points.map { abs($0.point.x - centre.x) }.max() ?? 0) + 30)
        let above = max(body, (points.map { centre.y - $0.point.y }.max() ?? 0) + 20)
        let below = max(body, (points.map { $0.point.y - centre.y }.max() ?? 0) + 20)
        let columnWidth: CGFloat = 200, gap: CGFloat = 40
        let factWidth = min(560, reach * 2 + (gap + columnWidth) * 2)

        let labelFont = Font.custom(handFont, size: 16)
        // Latin name, family, and common name with group and size, as on a plate.
        let latin = Text(title.latin).font(.custom(handFontBold, size: 26))
        let family = Text("Fam. \(title.family)").font(.custom(handFont, size: 18))
        let common = Text("\(species.title) · \(title.group) · \(title.size)").font(.custom(handFont, size: 15))
        let headingText = context.resolve(Text("\(latin)\n\(family)\n\(common)").foregroundStyle(graphite))
        let headingSize = headingText.measure(in: CGSize(width: factWidth + 200, height: 400))
        let factText = context.resolve(Text(species.fact).font(.custom(handFont, size: 15)).foregroundStyle(graphite))
        let factSize = factText.measure(in: CGSize(width: factWidth, height: 400))

        // A soft wash of paper, without any edge, that quiets the neighbours.
        let card = CGRect(x: centre.x - reach - gap - columnWidth - 20, y: centre.y - above - headingSize.height - 40,
                          width: (reach + gap + columnWidth + 20) * 2, height: above + below + headingSize.height + factSize.height + 80)
        var faded = context
        faded.opacity = fade
        let rx = card.width * 0.62, ry = card.height * 0.62
        var wash = faded
        wash.translateBy(x: card.midX, y: card.midY)
        wash.scaleBy(x: rx / ry, y: 1)
        wash.fill(Path(ellipseIn: CGRect(x: -ry, y: -ry, width: ry * 2, height: ry * 2)),
                  with: .radialGradient(Gradient(stops: [.init(color: paper.opacity(0.92), location: 0),
                                                         .init(color: paper.opacity(0.85), location: 0.7),
                                                         .init(color: paper.opacity(0), location: 1)]),
                                        center: .zero, startRadius: 0, endRadius: ry))

        // The creature itself, on top.
        var local = world
        local.translateBy(x: creature.position.x, y: creature.position.y)
        local.rotate(by: .radians(creature.angle))
        drawCreature(creature, in: local, renderer: renderer, time: time)

        faded.draw(headingText, at: CGPoint(x: centre.x, y: centre.y - above - 24), anchor: .bottom)
        faded.draw(factText, in: CGRect(x: centre.x - factWidth / 2, y: centre.y + below + 24, width: factWidth, height: factSize.height))

        var left = points.filter { $0.point.x < centre.x }
        var right = points.filter { $0.point.x >= centre.x }
        // Keep the two sides balanced.
        while left.count > right.count + 2, let k = left.indices.max(by: { left[$0].point.x < left[$1].point.x }) {
            right.append(left.remove(at: k))
        }
        while right.count > left.count + 2, let k = right.indices.min(by: { right[$0].point.x < right[$1].point.x }) {
            left.append(right.remove(at: k))
        }
        for (onLeft, side) in [(true, left), (false, right)] {
            // Stack the labels near the height of what they point at, without overlapping.
            var y = centre.y - above
            for (k, mark) in side.sorted(by: { $0.point.y < $1.point.y }).enumerated() {
                let text = faded.resolve(Text(mark.label).font(labelFont).foregroundStyle(graphite))
                let measured = text.measure(in: CGSize(width: columnWidth, height: 400))
                y = max(y, mark.point.y - measured.height / 2)
                let x = onLeft ? centre.x - reach - gap - columnWidth : centre.x + reach + gap
                let rect = CGRect(x: x, y: y, width: columnWidth, height: measured.height)
                faded.draw(text, in: rect)
                let start = CGPoint(x: onLeft ? rect.minX + measured.width + 5 : rect.minX - 5, y: rect.minY + 9)
                drawPencilArrow(from: start, to: mark.point, bend: k % 2 == 0 ? 1 : -1, in: faded)
                y += measured.height + 10
            }
        }
    }

    /// Draws a creature at the origin, facing +x.
    private func drawCreature(_ creature: SortingSwarm.Creature, in context: GraphicsContext, renderer: MicroscopeRenderer, time: Double) {
        let r = creature.drawRadius
        switch creature.species.bodyPlan {
        case .amoeba:
            renderer.drawSpecimen(amoeba(for: creature), in: context, time: time)
        case .mycelium:
            // A few branching fungal threads.
            var path = Path()
            path.move(to: CGPoint(x: -r * 1.4, y: 0))
            path.addQuadCurve(to: CGPoint(x: r * 1.4, y: 0), control: CGPoint(x: 0, y: r * 0.3 * sin(time)))
            for k in 0..<3 {
                let x = -r + CGFloat(k) * r * 0.9
                path.move(to: CGPoint(x: x, y: 0))
                path.addLine(to: CGPoint(x: x + r * 0.5, y: (k.isMultiple(of: 2) ? -1 : 1) * r * 0.7))
            }
            context.stroke(path, with: .color(Color(red: 0.75, green: 0.72, blue: 0.62)), style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
        default:
            var turned = context
            turned.rotate(by: .radians(Self.drawingTurn(of: creature.species)))
            renderer.drawSpecimen(particle(for: creature), in: turned, time: time)
        }
    }

    /// The labelled anatomy of a creature drawn by `drawCreature`, in the same coordinates.
    private func anatomyMarks(of creature: SortingSwarm.Creature, time: Double) -> [AnatomyMark] {
        let r = creature.drawRadius
        switch creature.species.bodyPlan {
        case .amoeba:
            return PlateLayout.marks(of: amoeba(for: creature))
        case .mycelium:
            return [AnatomyMark(label: "Hyphae – threads one cell wide", point: CGPoint(x: r * 0.7, y: r * 0.08))]
        default:
            let turn = Self.drawingTurn(of: creature.species)
            return PlateLayout.marks(of: particle(for: creature), time: time).map { mark in
                let p = mark.point
                return AnatomyMark(label: mark.label, point: CGPoint(x: p.x * cos(turn) - p.y * sin(turn),
                                                                     y: p.x * sin(turn) + p.y * cos(turn)))
            }
        }
    }

    /// Most drawings face +x; a tailed phage is drawn head up (−y), so it is
    /// turned a quarter to lead with its head.
    private static func drawingTurn(of species: Species) -> Double {
        species.bodyPlan == .tailedPhage ? .pi / 2 : 0
    }

    private func amoeba(for creature: SortingSwarm.Creature) -> Amoeba {
        Amoeba(position: .zero, radius: creature.drawRadius, heading: 0, phase: creature.timeOffset,
               pods: [-0.9, 0, 0.9], vacuoles: creature.sketch.vacuoles)
    }

    private func particle(for creature: SortingSwarm.Creature) -> Particle {
        let species = creature.species
        var particle = Particle(kind: .organism(species), position: .zero, radius: creature.drawRadius,
                                phase: species.movesByHeading ? creature.timeOffset : 0)
        particle.heading = 0
        particle.age = creature.sketch.age
        particle.meals = creature.sketch.meals
        particle.digest = creature.sketch.digest
        if species.bodyPlan == .pollen { particle.phase = creature.sketch.phase }
        return particle
    }
}

#Preview("Sorting table") {
    CreatureSortingView(album: .sample()) {}
        .frame(width: 1200, height: 860)
}

#Preview("Sorted by group and rarity") {
    CreatureSortingView(album: .sample(), primary: .group, secondary: .rarity) {}
        .frame(width: 1200, height: 860)
}

#Preview("Close-up") {
    CreatureSortingView(album: .sample(), primary: .family, closeUp: 0) {}
        .frame(width: 1200, height: 860)
}

#Preview("Close-up of an animal") {
    let album = FieldAlbum.sample()
    let page = album.pages.firstIndex { Species.of($0).bodyPlan == .tardigrade } ?? 0
    CreatureSortingView(album: album, primary: .family, closeUp: page) {}
        .frame(width: 1200, height: 860)
}

#Preview("Sorted by size") {
    CreatureSortingView(album: .sample(), primary: .size) {}
        .frame(width: 1200, height: 860)
}

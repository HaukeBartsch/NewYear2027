//
//  FieldAlbumView.swift
//  NewYear2026
//
//  The field album as an open sketchbook: one full-page coloured-pencil plate
//  per specimen, with arrows to its anatomy, its Latin name and family, and
//  hand-written notes – after the naturalist's field books of Ernst Haeckel.
//

import SwiftUI

/// Pencil and ink colours of the album.
private let redPencil = Color(red: 0.70, green: 0.16, blue: 0.12)
private let handFont = "Noteworthy-Light"
private let handFontBold = "Noteworthy-Bold"

/// A world for the renderer to consult (e.g. water quality for algae colour).
private enum AlbumReference {
    static let world = MicrobeWorld()
}

struct FieldAlbumView: View {
    let album: FieldAlbum
    /// The local player, so their own finds can be marked.
    let me: String
    let onClose: () -> Void
    @State private var spread = 0
    /// Showing the sorting table instead of the pages.
    @State private var sorting = false

    var body: some View {
        GeometryReader { proxy in
            let twoUp = proxy.size.width > proxy.size.height
            let perSpread = twoUp ? 2 : 1
            // Grouped like the journal; within a group, in the order they were found.
            let pages = Self.grouped(album.pages)
            let spreads = max(1, (pages.count + (twoUp ? 1 : 0) + perSpread - 1) / perSpread)
            let current = min(spread, spreads - 1)
            let pageHeight = min(proxy.size.height - 160,(proxy.size.width - 120) / (CGFloat(perSpread) * 0.72))
            let pageWidth = pageHeight * 0.72

            ZStack {
                // A dark wooden desk.
                LinearGradient(colors: [Color(red: 0.22, green: 0.15, blue: 0.10), Color(red: 0.12, green: 0.08, blue: 0.05)],
                               startPoint: .top, endPoint: .bottom)
                    .ignoresSafeArea()
                VStack(spacing: 28) {
                    HStack {
                        Text("Field Album")
                            .font(.custom(handFontBold, size: 28))
                        Text("\(pages.count) of \(Species.catalog.count) specimens · shared with your team")
                            .font(.custom(handFont, size: 16))
                            .opacity(0.8)
                        Spacer()
                        contents(pages: pages, perSpread: perSpread)
                        Button("Sorting Table", systemImage: "square.grid.3x3") { sorting = true }
                            .font(.custom(handFont, size: 18))
                            .buttonStyle(.bordered)
                            .disabled(pages.isEmpty)
                        Button("Close", systemImage: "xmark.circle.fill", action: onClose)
                            .labelStyle(.iconOnly)
                            .font(.title)
                            .buttonStyle(.plain)
                    }
                    .foregroundStyle(Color(red: 0.95, green: 0.90, blue: 0.80))
                    .frame(width: pageWidth * CGFloat(perSpread))

                    HStack(spacing: 0) {
                        ForEach(0..<perSpread, id: \.self) { slot in
                            let index = current * perSpread + slot
                            AlbumPageView(sketch: index < pages.count ? pages[index] : nil,
                                          pageNumber: index + 1,
                                          isLeftPage: twoUp && slot == 0,
                                          me: me,
                                          foundCount: pages.count)
                                .frame(width: pageWidth, height: pageHeight)
                                .id(index)
                        }
                    }
                    .overlay {
                        if twoUp { StitchedSeam().frame(width: 14) }
                    }
                    .shadow(color: .black.opacity(0.6), radius: 18, y: 8)

                    HStack(spacing: 30) {
                        Button("Previous", systemImage: "chevron.left") { withAnimation { spread = max(0, current - 1) } }
                            .disabled(current == 0)
                        Text("\(current + 1) / \(spreads)")
                            .font(.custom(handFont, size: 16))
                            .monospacedDigit()
                        Button("Next", systemImage: "chevron.right") { withAnimation { spread = min(spreads - 1, current + 1) } }
                            .disabled(current >= spreads - 1)
                    }
                    .labelStyle(.iconOnly)
                    .font(.title2)
                    .buttonStyle(.bordered)
                    .foregroundStyle(Color(red: 0.95, green: 0.90, blue: 0.80))
                }

                if sorting {
                    CreatureSortingView(album: album) { sorting = false }
                        .transition(.opacity)
                }
            }
            .animation(.easeInOut(duration: 0.25), value: sorting)
            .frame(width: proxy.size.width, height: proxy.size.height)
            .contentShape(.rect)
            .gesture(
                DragGesture(minimumDistance: 30).onEnded { value in
                    withAnimation {
                        if value.translation.width < -60 { spread = min(spreads - 1, current + 1) }
                        if value.translation.width > 60 { spread = max(0, current - 1) }
                    }
                }
            )
        }
    }

    /// Album pages ordered by species group, then by when they were found.
    static func grouped(_ pages: [SpecimenSketch]) -> [SpecimenSketch] {
        let order = Dictionary(uniqueKeysWithValues: SpeciesGroup.allCases.enumerated().map { ($1, $0) })
        func rank(_ page: SpecimenSketch) -> Int {
            order[Species.named(page.discoveryID)?.group ?? .others] ?? SpeciesGroup.allCases.count
        }
        return pages.enumerated()
            .sorted { (rank($0.element), $0.offset) < (rank($1.element), $1.offset) }
            .map(\.element)
    }

    /// A contents menu: each group with how many of its species are in the
    /// album, jumping to the group's first page.
    private func contents(pages: [SpecimenSketch], perSpread: Int) -> some View {
        Menu {
            ForEach(Species.byGroup, id: \.group) { entry in
                let ids = Set(entry.species.map(\.id))
                let first = pages.firstIndex { ids.contains($0.discoveryID) }
                let found = pages.count { ids.contains($0.discoveryID) }
                Button("\(entry.group.icon) \(entry.group.title) – \(found) of \(entry.species.count)") {
                    if let first { withAnimation { spread = first / perSpread } }
                }
                .disabled(first == nil)
            }
        } label: {
            Label("Contents", systemImage: "list.bullet")
                .font(.custom(handFont, size: 18))
        }
        .menuStyle(.button)
        .buttonStyle(.bordered)
    }
}

/// The binding between facing pages: a thin crease with linen thread
/// stitched through it in a running seam.
private struct StitchedSeam: View {
    var body: some View {
        Canvas { context, size in
            let midX = size.width / 2
            // The crease: a soft shadow line with a faint highlight beside it.
            context.fill(Path(CGRect(x: midX - 0.75, y: 0, width: 1.5, height: size.height)),
                         with: .color(Color(red: 0.45, green: 0.38, blue: 0.3).opacity(0.55)))
            context.fill(Path(CGRect(x: midX + 0.75, y: 0, width: 1, height: size.height)),
                         with: .color(.white.opacity(0.35)))

            // Stitches: thread runs along the crease between punched holes, and
            // each stitch is slightly tilted, as if pulled by hand.
            let pitch: CGFloat = 26
            let count = max(1, Int((size.height - pitch) / pitch))
            let start = (size.height - CGFloat(count) * pitch) / 2
            let thread = Color(red: 0.62, green: 0.5, blue: 0.36)
            for k in 0..<count {
                let y0 = start + CGFloat(k) * pitch + 4
                let y1 = y0 + pitch * 0.62
                let tilt: CGFloat = k.isMultiple(of: 2) ? 0.8 : -0.8
                var stitch = Path()
                stitch.move(to: CGPoint(x: midX - tilt, y: y0))
                stitch.addLine(to: CGPoint(x: midX + tilt, y: y1))
                // A shadow under the thread, then the thread itself.
                context.stroke(stitch.applying(CGAffineTransform(translationX: 0.8, y: 0.8)),
                               with: .color(.black.opacity(0.25)), style: StrokeStyle(lineWidth: 2.4, lineCap: .round))
                context.stroke(stitch, with: .color(thread), style: StrokeStyle(lineWidth: 2.2, lineCap: .round))
                context.stroke(stitch, with: .color(.white.opacity(0.35)), style: StrokeStyle(lineWidth: 0.6, lineCap: .round))
                // Holes where the thread passes through the paper.
                for y in [y0 - 2.5, y1 + 2.5] {
                    context.fill(Path(ellipseIn: CGRect(x: midX - 1.3, y: y - 1.3, width: 2.6, height: 2.6)),
                                 with: .color(Color(red: 0.3, green: 0.24, blue: 0.18).opacity(0.7)))
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// One page of the album: the pencil plate of a specimen, or a blank page.
struct AlbumPageView: View {
    let sketch: SpecimenSketch?
    let pageNumber: Int
    let isLeftPage: Bool
    let me: String
    let foundCount: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            let m = size.width * 0.06
            ZStack {
                // The plate is alive: the creature idles and breathes under the pencil.
                TimelineView(.animation(minimumInterval: 1.0 / 30, paused: sketch == nil || reduceMotion)) { timeline in
                    // Offset per page, so facing pages don't breathe in step.
                    let clock = reduceMotion ? 0 : timeline.date.timeIntervalSinceReferenceDate
                        .truncatingRemainder(dividingBy: 10_000) + Double(pageNumber) * 2.3
                    Canvas { context, size in
                        // An almost invisible wash, so the whole page (not just the
                        // drawing) passes through the paper shader.
                        context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(.white.opacity(0.004)))
                        guard let sketch else { return }
                        PlateLayout(sketch: sketch, size: size)
                            .drawSpecimen(in: context, renderer: MicroscopeRenderer(world: AlbumReference.world, size: size),
                                          clock: clock)
                    }
                    .layerEffect(ShaderLibrary.pencilSketch(.float2(size), .float(Float(pageNumber) * 1.37 + 0.5),
                                                            .float(isLeftPage ? 1 : -1)),
                                 maxSampleOffset: CGSize(width: 20, height: 20))
                }
                // The effect paints a margin around the page; keep it off the facing page.
                .clipped()

                if let sketch {
                    Canvas { context, size in
                        drawAnnotations(PlateLayout(sketch: sketch, size: size), in: context)
                    }
                    PlateNotes(sketch: sketch, me: me, width: size.width)
                        .padding(m)
                } else {
                    blankPage(width: size.width)
                        .padding(m * 1.5)
                }

                Text("\(pageNumber)")
                    .font(.custom(handFont, size: size.width * 0.028))
                    .foregroundStyle(graphite.opacity(0.7))
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: isLeftPage ? .bottomLeading : .bottomTrailing)
                    .padding(m * 0.5)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func blankPage(width: CGFloat) -> some View {
        VStack(spacing: 12) {
            if foundCount == 0 {
                Text("Your field album is empty")
                    .font(.custom(handFontBold, size: width * 0.055))
                Text("Dive as a bacterium and touch the creatures you meet. Each one is sketched here, just as it looked at that moment – and shared with your team.")
                    .font(.custom(handFont, size: width * 0.035))
            } else {
                Text("\(foundCount) of \(Species.catalog.count) specimens found")
                    .font(.custom(handFontBold, size: width * 0.045))
                Text("Keep diving in other layers of the woods to fill the album.")
                    .font(.custom(handFont, size: width * 0.035))
            }
        }
        .multilineTextAlignment(.center)
        .foregroundStyle(graphite.opacity(0.8))
        .rotationEffect(.degrees(-2))
    }

    /// Hand-lettered labels in the side margins, with pencil arrows to the anatomy.
    private func drawAnnotations(_ layout: PlateLayout, in context: GraphicsContext) {
        let size = layout.size
        let m = size.width * 0.04
        let columnWidth = size.width * 0.19
        let font = Font.custom(handFont, size: max(10, size.width * 0.026))
        let centreX = layout.drawingRect.midX
        let top = size.height * 0.2, bottom = layout.labelBottom

        // Split the labels between the margins, keeping the two sides balanced.
        var left = layout.marks.filter { $0.point.x < centreX }
        var right = layout.marks.filter { $0.point.x >= centreX }
        while left.count > right.count + 2, let k = left.indices.max(by: { left[$0].point.x < left[$1].point.x }) {
            right.append(left.remove(at: k))
        }
        while right.count > left.count + 2, let k = right.indices.min(by: { right[$0].point.x < right[$1].point.x }) {
            left.append(right.remove(at: k))
        }

        // Caption and numbers of the movement insets.
        if let caption = layout.insetCaption, let first = layout.insetFrames.first {
            let text = context.resolve(Text(caption).font(font).foregroundStyle(graphite))
            context.draw(text, at: CGPoint(x: first.minX + 2, y: first.minY - 4), anchor: .bottomLeading)
            for (k, frame) in layout.insetFrames.enumerated() {
                context.draw(Text(["a", "b", "c", "d"][k % 4]).font(font).foregroundStyle(graphite),
                             at: CGPoint(x: frame.minX + 9, y: frame.minY + 6), anchor: .topLeading)
            }
        }

        for (onLeft, marks) in [(true, left), (false, right)] {
            // Stack the labels near the height of what they point at, without overlapping.
            var placed: [(AnatomyMark, GraphicsContext.ResolvedText, CGRect)] = []
            var y = top
            for mark in marks.sorted(by: { $0.point.y < $1.point.y }) {
                let text = context.resolve(Text(mark.label).font(font).foregroundStyle(graphite))
                let measured = text.measure(in: CGSize(width: columnWidth, height: 400))
                y = max(y, mark.point.y - measured.height / 2)
                let x = onLeft ? m : size.width - m - columnWidth
                placed.append((mark, text, CGRect(x: x, y: y, width: columnWidth, height: measured.height)))
                y += measured.height + 12
            }
            if let last = placed.last, last.2.maxY > bottom {
                let shift = min(last.2.maxY - bottom, (placed.first?.2.minY ?? top) - size.height * 0.12)
                placed = placed.map { ($0.0, $0.1, $0.2.offsetBy(dx: 0, dy: -max(0, shift))) }
            }
            for (index, (mark, text, rect)) in placed.enumerated() {
                context.draw(text, in: rect)
                let lineWidth = text.measure(in: CGSize(width: columnWidth, height: 400)).width
                let start = CGPoint(x: onLeft ? rect.minX + lineWidth + 5 : rect.minX - 5, y: rect.minY + 9)
                drawPencilArrow(from: start, to: mark.point, bend: index % 2 == 0 ? 1 : -1, in: context)
            }
        }
    }
}

/// A slightly bowed, double-traced pencil arrow, as on the album plates.
func drawPencilArrow(from start: CGPoint, to target: CGPoint, bend: CGFloat, in context: GraphicsContext) {
    let dx = target.x - start.x, dy = target.y - start.y
    let length = max(hypot(dx, dy), 1)
    let end = CGPoint(x: target.x - dx / length * 4, y: target.y - dy / length * 4)
    let control = CGPoint(x: (start.x + end.x) / 2 - dy / length * length * 0.12 * bend,
                          y: (start.y + end.y) / 2 + dx / length * length * 0.12 * bend)
    var path = Path()
    path.move(to: start)
    path.addQuadCurve(to: end, control: control)
    let angle = atan2(end.y - control.y, end.x - control.x)
    for side in [-0.45, 0.45] {
        path.move(to: end)
        path.addLine(to: CGPoint(x: end.x - cos(angle + side) * 9, y: end.y - sin(angle + side) * 9))
    }
    context.stroke(path, with: .color(graphite.opacity(0.85)), style: StrokeStyle(lineWidth: 1.1, lineCap: .round))
    context.stroke(path.applying(CGAffineTransform(translationX: 0.6, y: 0.5)), with: .color(graphite.opacity(0.3)),
                   style: StrokeStyle(lineWidth: 0.8, lineCap: .round))
}

/// Title, corner notes, the field note and the red record box of a plate.
private struct PlateNotes: View {
    let sketch: SpecimenSketch
    let me: String
    let width: CGFloat

    private var discovery: Species { Species.of(sketch) }

    var body: some View {
        let title = PlateTitle(sketch)
        ZStack {
            // Title: Latin name, family and common name.
            VStack(alignment: .leading, spacing: 0) {
                Text(title.latin)
                    .font(.custom(handFontBold, size: width * 0.058))
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                Squiggle()
                    .stroke(graphite.opacity(0.7), style: StrokeStyle(lineWidth: 1.4, lineCap: .round))
                    .frame(height: 6)
                Text("Fam. \(title.family)")
                    .font(.custom(handFont, size: width * 0.032))
                Text("\(discovery.title) · \(title.group)")
                    .font(.custom(handFont, size: width * 0.027))
                    .opacity(0.85)
            }
            .frame(width: width * 0.56, alignment: .leading)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)

            // Corner notes.
            VStack(alignment: .leading, spacing: 3) {
                Text("Size: \(title.size)")
                if let shell = discovery.shell { Text(shell) }
                if let source = discovery.source { Text("Drawn after \(source)").italic().opacity(0.75) }
            }
            .font(.custom(handFont, size: width * 0.026))
            .frame(width: width * 0.3, alignment: .leading)
            .rotationEffect(.degrees(-3))
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)

            // Field note and the red record of the find.
            HStack(alignment: .bottom, spacing: width * 0.04) {
                Text(discovery.fact)
                    .font(.custom(handFont, size: width * 0.025))
                    .lineLimit(7)
                    .minimumScaleFactor(0.7)
                    .frame(maxWidth: .infinity, alignment: .leading)
                recordBox
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(width: width * 0.34)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
        }
        .foregroundStyle(graphite)
    }

    private var recordBox: some View {
        let you = sketch.finder == me
        return VStack(alignment: .leading, spacing: 2) {
            Text("First found by \(sketch.finder)\(you ? " (you!)" : "")")
                .font(.custom(handFontBold, size: width * 0.026))
            Text("\(sketch.stratum.title) layer · \(diveClock) into the dive")
            Text(sketch.date.formatted(date: .abbreviated, time: .shortened))
            if !sketch.alsoFoundBy.isEmpty {
                Text("Also found by \(sketch.alsoFoundBy.formatted(.list(type: .and)))")
            }
        }
        .font(.custom(handFont, size: width * 0.024))
        .foregroundStyle(redPencil)
        .padding(8)
        .overlay {
            Rectangle()
                .stroke(redPencil.opacity(0.8), style: StrokeStyle(lineWidth: 1.3, lineJoin: .round))
        }
        .rotationEffect(.degrees(-1.5))
    }

    private var diveClock: String {
        let seconds = Int(sketch.diveTime)
        return String(format: "%d:%02d", seconds / 60, seconds % 60)
    }
}

/// A hand-drawn wavy underline.
private struct Squiggle: Shape {
    func path(in rect: CGRect) -> Path {
        Path { path in
            path.move(to: CGPoint(x: rect.minX, y: rect.midY))
            let steps = 24
            for k in 1...steps {
                let u = CGFloat(k) / CGFloat(steps)
                path.addLine(to: CGPoint(x: rect.minX + rect.width * u * 0.9,
                                         y: rect.midY + sin(Double(u) * 18) * rect.height * 0.3))
            }
        }
    }
}

// MARK: - Previews

extension FieldAlbum {
    /// An album with every specimen, found by a small team – for previews.
    static func sample() -> FieldAlbum {
        let album = FieldAlbum(fileURL: nil)
        let finders = ["Owl 42", "Fern 17", "Moss 63"]
        let pages = Species.catalog.enumerated().map { k, discovery in
            var sketch = SpecimenSketch(discoveryID: discovery.id, finder: finders[k % 3],
                                        date: Date(timeIntervalSinceNow: Double(k) * 600 - 86_400),
                                        stratum: Stratum.allCases[k % Stratum.allCases.count], diveTime: 20 + Double(k) * 7.3)
            sketch.phase = 0.3 + Double(k) * 0.11
            sketch.meals = 2
            sketch.age = 3
            if discovery.bodyPlan == .amoeba {
                sketch.radius = 90
                sketch.heading = -0.4
                sketch.pods = [-1.3, -0.4, 0.5]
                sketch.vacuoles = [CGPoint(x: 0.15, y: 0.25), CGPoint(x: -0.3, y: -0.1)]
            }
            if k % 4 == 1 { sketch.alsoFoundBy = [finders[(k + 1) % 3]] }
            return sketch
        }
        album.merge(pages)
        return album
    }
}

#Preview("Field album") {
    FieldAlbumView(album: .sample(), me: "Owl 42") {}
        .frame(width: 1200, height: 860)
}

#Preview("Plates") {
    let album = FieldAlbum.sample()
    ScrollView {
        LazyVGrid(columns: Array(repeating: GridItem(.fixed(360), spacing: 8), count: 5), spacing: 8) {
            ForEach(Array(album.pages.enumerated()), id: \.offset) { index, page in
                AlbumPageView(sketch: page, pageNumber: index + 1, isLeftPage: index % 2 == 0, me: "Owl 42", foundCount: 25)
                    .frame(width: 360, height: 500)
            }
        }
    }
    .frame(width: 1850, height: CGFloat((album.pages.count + 4) / 5) * 508 + 20)
}

/// The plates of the newest catalogue entries – for checking a new batch.
#Preview("Newest plates") {
    let album = FieldAlbum.sample()
    let newest = Set(Species.catalog.suffix(6).map(\.id))
    ScrollView {
        LazyVGrid(columns: Array(repeating: GridItem(.fixed(360), spacing: 8), count: 3), spacing: 8) {
            ForEach(Array(album.pages.enumerated()).filter { newest.contains($0.element.id) }, id: \.offset) { index, page in
                AlbumPageView(sketch: page, pageNumber: index + 1, isLeftPage: index % 2 == 0, me: "Owl 42", foundCount: 25)
                    .frame(width: 360, height: 500)
            }
        }
    }
    .frame(width: 1110, height: 1020)
}

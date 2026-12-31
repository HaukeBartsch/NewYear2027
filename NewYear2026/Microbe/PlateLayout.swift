//
//  PlateLayout.swift
//  NewYear2026
//
//  Lays out one field-album plate: where the specimen sits on the page, how
//  large it is drawn, and which parts of its anatomy the arrows point at.
//  The specimen keeps the pose it had when it was discovered (dive time, leg
//  phase, meals, a contracted stalk…) but is turned to a pleasing page angle.
//

import SwiftUI

/// A labelled part of the anatomy, at a point on the page.
struct AnatomyMark {
    var label: String
    var point: CGPoint
}

struct PlateLayout {
    let sketch: SpecimenSketch
    let size: CGSize
    /// The area reserved for the drawing (between the header, footer and label columns).
    let drawingRect: CGRect
    let marks: [AnatomyMark]
    /// Small drawings of the same creature a moment later, for animals that
    /// change shape as they move.
    let insetFrames: [CGRect]
    let insetCaption: String?
    /// Labels stay above this line (the insets sit below it).
    var labelBottom: CGFloat { insetFrames.isEmpty ? size.height * 0.77 : drawingRect.maxY + size.height * 0.01 }

    private let content: Content
    private let insets: [(content: Content, time: Double)]

    private enum Content {
        case particle(Particle)
        case amoeba(Amoeba)
        case threads([[CGPoint]])
    }

    /// Particle shape in its own frame (units of the radius, x = forwards).
    private struct Shape {
        var bounds: CGRect
        /// Rotation of the drawing on the page.
        var pageAngle: Double
        /// Phase-oriented organisms are turned by their phase, the rest by heading.
        var turnsWithPhase: Bool
    }

    static func isPinePollen(_ sketch: SpecimenSketch) -> Bool {
        cellHash(Int(sketch.phase * 1000), 64) < 0.5
    }

    init(sketch: SpecimenSketch, size: CGSize) {
        self.sketch = sketch
        self.size = size
        let species = Species.of(sketch)
        let study = Self.motionStudy(of: species.bodyPlan, sketch)
        drawingRect = CGRect(x: size.width * 0.23, y: size.height * (study == nil ? 0.22 : 0.215),
                             width: size.width * 0.54, height: size.height * (study == nil ? 0.52 : 0.365))

        // A row of three insets under the main drawing.
        if let study {
            let gap = size.width * 0.03
            let width = (size.width * 0.86 - gap * 2) / 3
            insetFrames = (0..<study.poses.count).map { k in
                CGRect(x: size.width * 0.07 + CGFloat(k) * (width + gap), y: size.height * 0.625, width: width, height: size.height * 0.125)
            }
            insetCaption = study.caption
            insets = zip(study.poses, insetFrames).map { pose, frame in
                (Self.content(of: species, pose, in: frame.insetBy(dx: 8, dy: 8), sideways: true).content, pose.diveTime)
            }
        } else {
            insetFrames = []
            insetCaption = nil
            insets = []
        }

        let main = Self.content(of: species, sketch, in: drawingRect, sideways: false)
        content = main.content
        marks = main.marks
    }

    /// Places a specimen in `rect` in the pose of `sketch`, with its anatomy marks.
    private static func content(of species: Species, _ sketch: SpecimenSketch, in rect: CGRect,
                                sideways: Bool) -> (content: Content, marks: [AnatomyMark]) {
        switch species.bodyPlan {
        case .mycelium:
            let (threads, marks) = layoutThreads(sketch.threads, in: rect)
            return (.threads(threads), marks)
        case .amoeba:
            let r = min(rect.width, rect.height) / 2.7
            let amoeba = Amoeba(position: CGPoint(x: rect.midX, y: rect.midY), radius: r, heading: sketch.heading, phase: sketch.phase,
                                pods: sketch.pods.isEmpty ? [sketch.heading - 0.9, sketch.heading, sketch.heading + 0.9] : sketch.pods,
                                vacuoles: sketch.vacuoles)
            return (.amoeba(amoeba), amoebaMarks(amoeba))
        default:
            let kind = ParticleKind.organism(species)
            let shape = shape(of: species.bodyPlan, look: species.look, sketch: sketch, sideways: sideways)
            // Fit the rotated bounds into the area.
            let corners = [CGPoint(x: shape.bounds.minX, y: shape.bounds.minY), CGPoint(x: shape.bounds.maxX, y: shape.bounds.minY),
                           CGPoint(x: shape.bounds.minX, y: shape.bounds.maxY), CGPoint(x: shape.bounds.maxX, y: shape.bounds.maxY)]
                .map { rotate($0, by: shape.pageAngle) }
            let minX = corners.map(\.x).min() ?? -1, maxX = corners.map(\.x).max() ?? 1
            let minY = corners.map(\.y).min() ?? -1, maxY = corners.map(\.y).max() ?? 1
            let r = min(rect.width / (maxX - minX), rect.height / (maxY - minY))
            let centre = CGPoint(x: rect.midX - (minX + maxX) / 2 * r, y: rect.midY - (minY + maxY) / 2 * r)

            var particle = Particle(kind: kind, position: centre, radius: r,
                                    phase: shape.turnsWithPhase ? shape.pageAngle : sketch.phase)
            particle.heading = shape.turnsWithPhase ? 0 : shape.pageAngle
            particle.age = sketch.age
            particle.meals = sketch.meals
            particle.digest = sketch.digest
            particle.contraction = sketch.contraction
            particle.germinated = sketch.germinated
            if species.bodyPlan == .stalkedBell { particle.phase = sideways ? 0 : -.pi / 2 }
            if species.bodyPlan == .pollen { particle.phase = sketch.phase }

            let (angle, standard) = anatomy(of: particle, time: sketch.diveTime)
            let marks = renamed(standard, for: species).map { mark in
                let q = rotate(mark.point, by: angle)
                return AnatomyMark(label: mark.label, point: CGPoint(x: centre.x + q.x * r, y: centre.y + q.y * r))
            }
            return (.particle(particle), marks)
        }
    }

    /// For animals that change shape as they move: a caption and three poses,
    /// a moment apart, starting from the moment of discovery.
    private static func motionStudy(of plan: BodyPlan, _ sketch: SpecimenSketch) -> (caption: String, poses: [SpecimenSketch])? {
        func later(_ seconds: Double) -> SpecimenSketch {
            var pose = sketch
            pose.diveTime += seconds
            pose.age += seconds
            return pose
        }
        if case .composite(let anatomy) = plan {
            let motion = anatomy.motion
            if motion.contraction > 0 {
                // Through one contraction: stretched, snapped short, stretching again.
                let period = motion.contractionPeriod
                let start = period - (sketch.diveTime + sketch.phase / (2 * .pi) * period).truncatingRemainder(dividingBy: period)
                return ("Contracting – it snaps short in a split second, then slowly stretches out again",
                        [later(start - 0.3), later(start + 0.05), later(start + period * 0.3)])
            }
            if motion.undulation > 0 || motion.metaboly > 0 {
                let quarter = 0.25 / max(0.1, motion.frequency * (motion.metaboly > 0 && motion.undulation == 0 ? 0.25 : 1))
                return (motion.undulation > 0 ? "Swimming – a wave runs down the body" : "Squeezing – a bulge flows along the body",
                        [later(0), later(quarter), later(quarter * 2)])
            }
            return nil
        }
        switch plan {
        case .tardigrade:
            if sketch.contraction > 0.5 {
                // Found as a tun: show how it dries up into one.
                let poses = [0.0, 0.5, 1.0].map { c -> SpecimenSketch in
                    var pose = sketch
                    pose.contraction = c
                    return pose
                }
                return ("Poor water – it pulls in head and legs and dries into a tun", poses)
            }
            return ("Walking – each leg pair steps in turn, in a wave from back to front", [later(0), later(1.3), later(2.6)])
        case .nematode:
            return ("Crawling – waves of muscle contraction run down the body", [later(0), later(0.4), later(0.8)])
        case .copepod:
            // Start just before a hop, then the antennae sweep back.
            let start = (2 * .pi - (sketch.age * 2.5 + sketch.phase).truncatingRemainder(dividingBy: 2 * .pi)) / 2.5
            return ("Hopping – the antennae sweep back with every kick", [later(start), later(start + 0.3), later(start + 0.63)])
        case .waterMite:
            return ("Rowing – the hairy legs beat in pairs", [later(0), later(0.42), later(0.84)])
        case .sandTest:
            return ("Pseudopods stretch out of the neck and pull back", [later(0), later(2.6), later(5.2)])
        case .amoeba:
            let poses = [0.0, 4.6, 9.3].map { dt -> SpecimenSketch in
                var pose = later(dt)
                pose.phase += dt
                return pose
            }
            return ("Crawling – pseudopods bulge out and the cell flows after them", poses)
        case .stalkedBell:
            let poses = [0.0, 0.5, 1.0].map { c -> SpecimenSketch in
                var pose = sketch
                pose.contraction = c
                return pose
            }
            return ("Startled – the stalk coils up like a spring in milliseconds", poses)
        case .boxMite, .springtail:
            let poses = [0.0, 0.5, 1.0].map { c -> SpecimenSketch in
                var pose = sketch
                pose.contraction = c
                return pose
            }
            return (plan == .boxMite
                    ? "Defence – it folds its head shield down and tucks in its legs, like a box"
                    : "Jumping – the spring (furcula) snaps down and flings it away", poses)
        case .trichome where Species.of(sketch).look.depth >= 0.6:
            return ("Gliding – the front end sways slowly from side to side", [later(0), later(0.8), later(1.6)])
        case .proturan:
            return ("Feeling its way – the front legs wave like antennae", [later(0), later(0.8), later(1.6)])
        case .pauropod:
            return ("Running – a quick wave passes down its nine pairs of legs", [later(0), later(0.15), later(0.3)])
        default:
            return nil
        }
    }

    // MARK: Drawing

    /// - Parameter clock: seconds of a running clock that keeps the main drawing
    ///   alive: the creature idles around the pose it was found in and breathes
    ///   slightly. Pass `0` for a still plate.
    func drawSpecimen(in context: GraphicsContext, renderer: MicroscopeRenderer, clock: Double = 0) {
        let idle = idleMotion(at: clock)
        var main = context
        let centre = CGPoint(x: drawingRect.midX, y: drawingRect.midY)
        main.translateBy(x: centre.x, y: centre.y)
        main.scaleBy(x: 1 + idle.breath * 0.6, y: 1 + idle.breath)
        main.translateBy(x: -centre.x, y: -centre.y)
        draw(content, time: sketch.diveTime + idle.drift, in: main, renderer: renderer)
        for (frame, inset) in zip(insetFrames, insets) {
            // A sketched frame around each small drawing.
            let box = Path(roundedRect: frame, cornerRadius: 6)
            context.stroke(box, with: .color(graphite.opacity(0.7)), lineWidth: 1)
            var clipped = context
            clipped.clip(to: box)
            draw(inset.content, time: inset.time, in: clipped, renderer: renderer)
        }
    }

    /// How the living plate moves at `clock`.
    /// - `drift`: seconds the model's own animation is shifted back and forth around
    ///   the moment of discovery, so legs, cilia and bodies stir a little and settle
    ///   again, and the arrows stay on their anatomy.
    /// - `breath`: a slow, slight swelling of the whole body (fraction of its size).
    private func idleMotion(at clock: Double) -> (drift: Double, breath: Double) {
        guard clock != 0 else { return (0, 0) }
        let stir: Double, swell: Double
        switch Species.of(sketch).bodyPlan {
        case .tardigrade:
            // A tun is dormant: barely a flicker of life.
            let tun = min(1, max(0, sketch.contraction))
            stir = 0.35 * (1 - tun)
            swell = 0.016 * (1 - tun) + 0.003 * tun
        case .nematode: (stir, swell) = (0.25, 0.008)
        case .copepod: (stir, swell) = (0.15, 0.012)
        case .waterMite: (stir, swell) = (0.12, 0.012)
        case .boxMite: (stir, swell) = (0.25, 0.006)
        case .springtail: (stir, swell) = (0.25, 0.01)
        case .proturan: (stir, swell) = (0.45, 0.01)
        case .pauropod: (stir, swell) = (0.1, 0.01)
        case .loricateRotifer, .stalkedBell: (stir, swell) = (0.4, 0.012)
        case .amoeba, .heliozoan, .honeycombTest, .sandTest, .scaleTest: (stir, swell) = (0.6, 0.014)
        case .redCyst: (stir, swell) = (0.4, 0.006)
        case .mycelium: (stir, swell) = (0, 0)
        case .composite: (stir, swell) = (0.5, 0.01)
        // Viruses, spores, diatoms, desmids, pollen: no breathing, only their inner life.
        default: (stir, swell) = (0.4, 0)
        }
        let drift = stir * (0.75 * sin(clock * 0.45) + 0.25 * sin(clock * 1.13 + 1))
        // Breathing in is a little quicker than breathing out.
        let cycle = clock * 0.9
        let breath = swell * (0.5 + 0.5 * sin(cycle + 0.35 * sin(cycle)))
        return (drift, breath)
    }

    private func draw(_ content: Content, time: Double, in context: GraphicsContext, renderer: MicroscopeRenderer) {
        switch content {
        case .particle(let particle):
            renderer.drawSpecimen(particle, in: context, time: time)
        case .amoeba(let amoeba):
            renderer.drawSpecimen(amoeba, in: context, time: time)
        case .threads(let threads):
            for thread in threads where thread.count > 1 {
                var path = Path()
                path.addLines(thread)
                context.stroke(path, with: .color(Color(red: 0.30, green: 0.32, blue: 0.36).opacity(0.6)),
                               style: StrokeStyle(lineWidth: 11, lineCap: .round, lineJoin: .round))
                context.stroke(path, with: .color(Color(red: 0.95, green: 0.96, blue: 0.92)),
                               style: StrokeStyle(lineWidth: 6, lineCap: .round, lineJoin: .round))
                // Cross-walls (septa).
                for (index, point) in thread.enumerated() where index % 4 == 2 && index + 1 < thread.count {
                    let next = thread[index + 1]
                    let a = atan2(next.y - point.y, next.x - point.x) + .pi / 2
                    var septum = Path()
                    septum.move(to: CGPoint(x: point.x + cos(a) * 5, y: point.y + sin(a) * 5))
                    septum.addLine(to: CGPoint(x: point.x - cos(a) * 5, y: point.y - sin(a) * 5))
                    context.stroke(septum, with: .color(.black.opacity(0.6)), lineWidth: 1.2)
                }
            }
        }
    }

    // MARK: Shapes

    private static func rotate(_ p: CGPoint, by angle: Double) -> CGPoint {
        CGPoint(x: p.x * cos(angle) - p.y * sin(angle), y: p.x * sin(angle) + p.y * cos(angle))
    }

    /// Angles are kept positive: phase also seeds the drawing's random details.
    private static func shape(of plan: BodyPlan, look: Look, sketch: SpecimenSketch, sideways: Bool = false) -> Shape {
        let tilt = 2 * Double.pi
        let el = look.elongation, spines = (look.spines ?? 0) > 0
        if case .composite(let anatomy) = plan {
            let reach = anatomy.reach
            let along = reach.along + 0.1, across = reach.across + anatomy.motion.undulation + 0.1
            let roams = Species.of(sketch).movesByHeading
            return Shape(bounds: CGRect(x: -along, y: -across, width: along * 2, height: across * 2),
                         pageAngle: roams ? -0.2 : tilt - 0.3, turnsWithPhase: !roams)
        }
        switch plan {
        case .tailedPhage: return Shape(bounds: CGRect(x: -0.8, y: -0.8, width: 1.6, height: 3.0), pageAngle: 0.0001, turnsWithPhase: true)
        case .filamentousPhage: return Shape(bounds: CGRect(x: -1.7, y: -0.15, width: 3.4, height: 0.3), pageAngle: tilt - 0.5, turnsWithPhase: true)
        case .envelopedVirus: return Shape(bounds: CGRect(x: -1.3, y: -1.3, width: 2.6, height: 2.6), pageAngle: 0.0001, turnsWithPhase: true)
        case .roundSpore: return Shape(bounds: CGRect(x: -1.05, y: -1.05, width: 2.1, height: 2.1), pageAngle: 0.0001, turnsWithPhase: true)
        case .ovalSpore: return Shape(bounds: CGRect(x: -1.25, y: -0.75, width: 2.5, height: 1.5), pageAngle: tilt - 0.3, turnsWithPhase: true)
        case .redCyst:
            return Shape(bounds: CGRect(x: -1.05, y: -1.05, width: 2.1, height: 2.1), pageAngle: 0.0001, turnsWithPhase: true)
        case .centricDiatom:
            let reach = (look.spines ?? 0) > 0 ? 1.2 : 1.05
            return Shape(bounds: CGRect(x: -reach, y: -reach, width: reach * 2, height: reach * 2), pageAngle: 0.0001, turnsWithPhase: true)
        case .lobedDesmid:
            return Shape(bounds: CGRect(x: -1.05 * el, y: -1.05, width: 2.1 * el, height: 2.1), pageAngle: 0.0001, turnsWithPhase: true)
        case .honeycombTest:
            let left = spines ? 1.35 : 1.05, half = (spines ? 1.32 : 1.05) / el
            return Shape(bounds: CGRect(x: -left, y: -half, width: left + 1.05, height: half * 2), pageAngle: 0.0001, turnsWithPhase: true)
        case .heliozoan:
            let reach = max(1.1, 2.4 * look.depth)
            return Shape(bounds: CGRect(x: -reach, y: -reach, width: reach * 2, height: reach * 2), pageAngle: 0.0001, turnsWithPhase: true)
        case .sandTest:
            let left = 0.935 * el + 0.215 + (spines ? 0.3 : 0), right = MicroscopeRenderer.difflugiaMouth(look) + 0.58
            return Shape(bounds: CGRect(x: -left, y: -0.9, width: left + right, height: 1.8), pageAngle: tilt - 0.3, turnsWithPhase: true)
        case .scaleTest:
            let half = 0.62 / el + (spines ? 0.4 : 0.08), left = spines ? 1.4 : 1.05
            return Shape(bounds: CGRect(x: -left, y: -half, width: left + 1.75, height: half * 2), pageAngle: tilt - 0.25, turnsWithPhase: true)
        case .pennateDiatom:
            return Shape(bounds: CGRect(x: -1.05, y: -0.22 / el, width: 2.1, height: 0.44 / el), pageAngle: tilt - 0.45, turnsWithPhase: true)
        case .ironStalk: return Shape(bounds: CGRect(x: -1.05, y: -0.2, width: 2.2, height: 0.4), pageAngle: tilt - 0.45, turnsWithPhase: true)
        case .trichome:
            let half = 0.43 * look.depth + 0.1
            return Shape(bounds: CGRect(x: -1.12, y: -half, width: 2.24, height: half * 2), pageAngle: tilt - 0.35, turnsWithPhase: true)
        case .beadedFilament:
            return Shape(bounds: CGRect(x: -1.08, y: -0.7, width: 2.16, height: 1.4), pageAngle: tilt - 0.2, turnsWithPhase: true)
        case .branchedFilament:
            return Shape(bounds: CGRect(x: -1.1, y: -0.85, width: 2.3, height: 1.7), pageAngle: tilt - 0.25, turnsWithPhase: true)
        case .chainDiatom:
            return Shape(bounds: CGRect(x: -1.05, y: -0.25 / el, width: 2.1, height: 0.5 / el), pageAngle: tilt - 0.4, turnsWithPhase: true)
        case .needleDiatom:
            return Shape(bounds: CGRect(x: -1.05, y: -0.1 / el, width: 2.1, height: 0.2 / el), pageAngle: tilt - 0.6, turnsWithPhase: true)
        case .pollen: return Shape(bounds: CGRect(x: -1.2, y: -1.2, width: 2.4, height: 2.4), pageAngle: sketch.phase, turnsWithPhase: true)
        case .loricateRotifer:
            let rear = max(0.95, 0.93 + 0.62 * look.depth)
            return Shape(bounds: CGRect(x: -rear, y: -0.8, width: rear + 1.1, height: 1.6), pageAngle: -0.15, turnsWithPhase: false)
        case .tardigrade: return Shape(bounds: CGRect(x: -1.1, y: -0.62, width: 2.15, height: 1.24), pageAngle: -0.12, turnsWithPhase: false)
        case .nematode: return Shape(bounds: CGRect(x: -1.05, y: -0.25, width: 2.1, height: 0.5), pageAngle: -0.5, turnsWithPhase: false)
        case .copepod: return Shape(bounds: CGRect(x: -1.5, y: -1.15, width: 2.8, height: 2.3), pageAngle: -0.2, turnsWithPhase: false)
        case .waterMite: return Shape(bounds: CGRect(x: -1.0, y: -1.9, width: 3.0, height: 3.8), pageAngle: -0.3, turnsWithPhase: false)
        case .boxMite: return Shape(bounds: CGRect(x: -0.9, y: -0.98, width: 2.0, height: 1.96), pageAngle: -0.2, turnsWithPhase: false)
        case .springtail:
            // Leave room behind the tail only once the spring has fired.
            let tail = sketch.contraction > 0.25 ? -1.42 : -1.0
            return Shape(bounds: CGRect(x: tail, y: -0.48, width: 1.5 - tail, height: 0.96), pageAngle: -0.15, turnsWithPhase: false)
        case .proturan: return Shape(bounds: CGRect(x: -1.0, y: -0.44, width: 2.4, height: 0.88), pageAngle: -0.15, turnsWithPhase: false)
        case .pauropod: return Shape(bounds: CGRect(x: -0.9, y: -0.82, width: 2.4, height: 1.64), pageAngle: -0.12, turnsWithPhase: false)
        case .stalkedBell:
            // Drawn upright from its holdfast; bounds already on the page.
            let c = sketch.contraction
            let length = 3 * (1 - 0.75 * c), reach = 1.6 * (1 - 0.35 * c)
            let top = length + reach * 1.15 + 0.35
            if sideways {
                return Shape(bounds: CGRect(x: -0.15, y: -1.0, width: top + 0.15, height: 2.0), pageAngle: 0, turnsWithPhase: true)
            }
            return Shape(bounds: CGRect(x: -1.0, y: -top, width: 2.0, height: top + 0.15), pageAngle: 0, turnsWithPhase: true)
        default: return Shape(bounds: CGRect(x: -1.1, y: -1.1, width: 2.2, height: 2.2), pageAngle: 0, turnsWithPhase: true)
        }
    }

    // MARK: Anatomy

    /// The labelled anatomy of `particle` as `MicroscopeRenderer.drawSpecimen`
    /// draws it at `time`, in points relative to the particle's position.
    static func marks(of particle: Particle, time: Double) -> [AnatomyMark] {
        guard let species = particle.kind.species else { return [] }
        let (angle, standard) = anatomy(of: particle, time: time)
        return renamed(standard, for: species).map { mark in
            let q = rotate(mark.point, by: angle)
            return AnatomyMark(label: mark.label, point: CGPoint(x: q.x * particle.radius, y: q.y * particle.radius))
        }
    }

    /// The labelled anatomy of an amoeba, on the page.
    static func marks(of amoeba: Amoeba) -> [AnatomyMark] {
        amoebaMarks(amoeba)
    }

    /// The species may rename the body plan's labels, or drop them ("").
    private static func renamed(_ marks: [AnatomyMark], for species: Species) -> [AnatomyMark] {
        marks.compactMap { mark in
            guard let renamed = species.anatomyLabels[mark.label] else { return mark }
            return renamed.isEmpty ? nil : AnatomyMark(label: renamed, point: mark.point)
        }
    }

    /// Labels of a body assembled from parts: each labelled part is marked
    /// where it sits (organelles) or part-way along it (appendages).
    private static func compositeMarks(_ anatomy: Anatomy, phase: Double, time: Double) -> [AnatomyMark] {
        let frame = BodyFrame(anatomy, time: time, phase: phase)
        var marks: [AnatomyMark] = []
        if let label = anatomy.label {
            marks.append(AnatomyMark(label: label, point: frame.point(at: -0.35, across: 0.85)))
        }
        for o in anatomy.organelles {
            guard let label = o.label else { continue }
            let u = o.kind == .crystals ? abs(o.at) : o.at
            marks.append(AnatomyMark(label: label, point: frame.point(at: u, across: o.offset)))
        }
        for a in anatomy.appendages {
            guard let label = a.label else { continue }
            let point: CGPoint
            if a.side == .axial || a.kind == .corona {
                let u: Double = a.at >= 0 ? 1 : -1
                let end = frame.centre(at: u), tangent = frame.tangent(at: u)
                let out = CGFloat(u) * (frame.width(at: u) + CGFloat(a.length) * 0.5)
                point = CGPoint(x: end.x + tangent.dx * out, y: end.y + tangent.dy * out)
            } else {
                let side: Double = a.side == .left ? -1 : 1
                let n = frame.normal(at: a.at), base = frame.point(at: a.at, across: side)
                let out = CGFloat(a.length * 0.6 * side)
                point = CGPoint(x: base.x + n.dx * out, y: base.y + n.dy * out)
            }
            marks.append(AnatomyMark(label: label, point: point))
        }
        return marks
    }

    /// Labelled points in the drawing's own frame (units of the radius), and
    /// the angle that frame is turned by – replicating each drawer's geometry.
    private static func anatomy(of p: Particle, time: Double) -> (Double, [AnatomyMark]) {
        func m(_ label: String, _ x: Double, _ y: Double) -> AnatomyMark { AnatomyMark(label: label, point: CGPoint(x: x, y: y)) }
        guard let plan = p.kind.species?.bodyPlan else { return (0, []) }
        let look = p.look, el = look.elongation, spines = look.spines ?? 0
        if case .composite(let anatomy) = plan {
            return (MicroscopeRenderer.compositeOrientation(of: p), compositeMarks(anatomy, phase: p.phase, time: time))
        }
        switch plan {
        case .tailedPhage:
            return (p.phase + sin(time + p.phase) * 0.3, [
                m("Head – a protein shell packed with DNA", 0.3, -0.3),
                m("Tail – contracts like a syringe to inject the DNA", 0, 1.15),
                m("Tail fibres grip the host's surface", 0.27, 1.92)])
        case .filamentousPhage:
            return (p.phase, [
                m("Protein tube around one strand of DNA", 0.2, 0),
                m("Tip proteins dock onto the host's pilus", 1.55, 0)])
        case .envelopedVirus:
            return (p.phase + time * 0.3, [
                m("Spike proteins unlock the host", 1.05, 0),
                m("Fatty envelope", cos(2.2) * 0.8, sin(2.2) * 0.8),
                m("Genome: three pieces of double-stranded RNA", 0.1, -0.1)])
        case .roundSpore:
            return (p.phase, [
                m("Thick, pigmented wall", 0.71, -0.71),
                m("Dormant cell – waits for water and food", 0, 0.2)])
        case .ovalSpore:
            return (p.phase, [
                m("Dark melanin wall resists drying and UV", 0, -0.7),
                m("Resting cytoplasm, rich in oil", 0.2, 0.15)])
        case .centricDiatom:
            return (p.phase + time * 0.05, [
                m("Glass box (frustule) of silica", cos(-2.3), sin(-2.3)),
                m("Radial ribs", 0.6, 0),
                m("Rows of pores (areolae)", 0.78 * cos(1.7), 0.78 * sin(1.7)),
                m("Central rosette", 0.12, 0.1)] + (spines > 0 ? [m("Marginal spines", 0, -1.1)] : []))
        case .lobedDesmid:
            return (p.phase + sin(time * 0.3 + p.phase) * 0.15, [
                m("Isthmus – the waist between two half-cells", 0, -0.12),
                m(spines > 0 || look.spines == nil ? "Lobes with toothed tips" : "Lobes", 0.97 * el, 0),
                m("Chloroplast", 0.3 * el, 0.25)])
        case .heliozoan:
            return (p.phase + time * 0.04, [
                m("Axopods – stiff arms on a core of microtubules", 1 + 0.6 * look.depth, 0),
                m("Foamy outer layer full of vacuoles", -0.74, 0),
                m("Nucleus", 0.05, -0.05),
                m("Mitochondria", 0.5 * cos(0.4), 0.5 * sin(0.4))])
        case .honeycombTest:
            let a = sin(time * 0.5) * 0.4
            return (p.phase, [
                m("Shell of hexagonal plates it builds itself", 0.55, -0.55 / el),
                m("Aperture – the opening underneath", 0.3 * cos(2.4), 0.3 * sin(2.4)),
                m("Pseudopods reach out", 0.3 * cos(a), 0.3 * sin(a))] + (spines > 0 ? [m("Spines on the back of the shell", -1.15, 0)] : []))
        case .sandTest:
            let a = -0.35 + sin(time * 0.6) * 0.2, len = 0.35 + 0.15 * sin(time * 0.8)
            let mouth = Double(MicroscopeRenderer.difflugiaMouth(look))
            return (p.phase, [
                m("House of glued sand grains", -0.45 * el, -0.45),
                m("Neck with the aperture", mouth - 0.1, 0.08),
                m("Lobed pseudopods", mouth + cos(a) * len * 0.8, sin(a) * len * 0.8)]
                + (spines > 0 ? [m("Horns on the back of the house", -1.05 * el - 0.15, 0)] : []))
        case .scaleTest:
            return (p.phase, [
                m("Overlapping glass scales", 0.15, -0.42 / el),
                m("Nucleus", -0.35, 0.05),
                m("Toothed aperture", 0.98, 0.1),
                m("Thread-like filopodia", 1.4, -0.07)] + (spines > 0 ? [m("Long glass spines", -0.95, -0.62 / el - 0.2)] : []))
        case .pennateDiatom:
            return (p.phase, [
                m("Raphe – a slit that oozes mucus for gliding", 0.55, 0),
                m("Glass ribs (costae)", -0.62, -0.15 / el),
                m("Central nodule", 0, 0),
                m("Golden-brown chloroplast", 0.35, 0.085 / el)])
        case .loricateRotifer:
            let front = look.count ?? 6
            let spineMark = front == 6 ? "Six front spines" : "\(front) front spines"
            return (p.heading, [
                m(front > 0 ? spineMark : "Smooth front edge", 0.83, front > 0 ? -0.56 : -0.45),
                m("Wheel organ – two crowns of beating cilia", 0.66, 0.36),
                m("Mastax – grinding jaws", 0.25, 0.05),
                m("Stomach", -0.25, 0.1),
                m("Armoured lorica", -0.24, -0.52),
            ] + (look.depth > 0 ? [m("Rear spine", -0.88 - 0.32 * look.depth, 0.03 * look.depth)] : []))
        case .tardigrade:
            let seed = Int(p.phase * 1000)
            let storage = CGPoint(x: -0.5 + cellHash(1 + seed, 31) * 0.75, y: (cellHash(1 + seed, 32) - 0.5) * 0.46)
            let squash = MicroscopeRenderer.tardigradeSquash(radius: 1, time: time, phase: p.phase, tun: p.contraction)
            func m(_ label: String, _ x: Double, _ y: Double) -> AnatomyMark {
                AnatomyMark(label: label, point: squash(CGPoint(x: x, y: y)))
            }
            if p.contraction > 0.5 {
                return (p.heading, [
                    m("Tun – head and legs pulled into the body", 0.62, 0.05),
                    m("Crumpled, waxy cuticle keeps the last water in", 0.1, -0.33),
                    m("Cells protected by a sugar glass (trehalose) and special proteins", storage.x, storage.y),
                    m("Metabolism almost stops – it can wait for years", -0.3, 0.03),
                    m("Hind legs tucked away", -0.8, 0.2)])
            }
            return (p.heading + 0.035 * sin(time * 1.3 + p.phase), [
                m("Mouth ring", 0.95, 0.03),
                m("Stylets – pierce cells to suck them out", 0.845, -0.056),
                m("Pharyngeal bulb with placoids – a sucking pump", 0.45, 0.02),
                m("Midgut", -0.3, 0.03),
                m("Storage cells – fat and sugar reserves", storage.x, storage.y),
                m("Claws – four on every leg", 0.48, 0.47),
                m("Hind legs point backwards", -0.92, 0.25),
                m("Eye spot", 0.8, -0.2)])
        case .nematode:
            let spine = MicroscopeRenderer.nematodeSpine(radius: 1, time: time, phase: p.phase, segments: 40)
            func centre(_ u: Double) -> (Double, Double) {
                let q = spine[min(40, max(0, Int((u * 40).rounded())))]
                return (q.x, q.y)
            }
            let mouth = centre(1), pharynx = centre(0.8), gut = centre(0.45), tail = centre(0.04), skin = centre(0.62)
            return (p.heading, [
                m("Mouth", mouth.0, mouth.1),
                m("Pharynx and bulb – pumps in bacteria", pharynx.0, pharynx.1),
                m("Intestine", gut.0, gut.1),
                m("Tail", tail.0, tail.1),
                m("Cuticle – moulted four times as it grows", skin.0, skin.1 + 0.08)])
        case .stalkedBell:
            let c = p.contraction
            let length = 3 * (1 - 0.75 * c), reach = 1.6 * (1 - 0.35 * c), rim = 0.9 * (1 - 0.5 * c)
            // Bell frame turned upright: local (x, y) → page (y, −length − x).
            func bell(_ x: Double, _ y: Double) -> (Double, Double) { (y, -length - x) }
            let cilia = bell(reach * 1.05 + 0.1, -rim * 0.6), macro = bell(reach * 0.55 - 0.38, 0)
            let vacuole = bell(reach * 0.75, 0.35), food = bell(reach * 0.35, -0.15)
            var marks = [
                m("Holdfast on a soil grain", 0, 0),
                m("Stalk with a spring-like fibre (spasmoneme)", sin(1.5 + time * 0.3) * 0.08, -length * 0.5),
                m("Crown of cilia whirls food in", cilia.0, cilia.1),
                m("C-shaped macronucleus", macro.0, macro.1),
                m("Contractile vacuole", vacuole.0, vacuole.1)]
            if p.meals > 0 { marks.append(m("Food vacuoles", food.0, food.1)) }
            return (0, marks)
        case .ironStalk:
            return (p.phase + sin(time * 0.1 + p.phase) * 0.1, [
                m("Twisted stalk of rusty iron oxide", -0.35, 0),
                m("Bean-shaped cell at the growing tip", 1.02, 0),
                m("The rust binds arsenic and heavy metals", 0.45, 0.05)])
        case .redCyst:
            return (0, [
                m("Thick, glassy cyst wall", 0.71, 0.71),
                m("Red astaxanthin – a sunscreen pigment", 0.15, 0.1),
                m((look.count ?? 1) > 1 ? "Cells stay together in a packet" : "A single cell rests inside", -0.42, 0.15)])
        case .trichome:
            func at(_ u: Double) -> CGPoint {
                MicroscopeRenderer.trichomePoint(u, time: time, phase: p.phase, sway: look.depth)
            }
            let cells = Double(max(4, look.count ?? 26))
            let wall = at(round(cells * 0.3) / cells), middle = at(0.52), tip = at(0.97)
            let thickness = 0.065 / Double(el)
            var marks = [
                m("Cross-walls between the cells", Double(wall.x), Double(wall.y) - thickness),
                look.accent != nil
                    ? m("Band-shaped chloroplast", Double(middle.x), Double(middle.y) + thickness * 0.3)
                    : m("Granules store nitrogen (cyanophycin)", Double(middle.x), Double(middle.y) + thickness * 0.5)]
            if look.depth >= 0.6 {
                marks.append(m("Swaying tip – it glides on slime", Double(tip.x), Double(tip.y)))
            }
            return (p.phase, marks)
        case .beadedFilament:
            let beads = MicroscopeRenderer.nostocBeads(time: time, phase: p.phase, look: look)
            var marks = [m("Tough jelly holds the colony together", -0.55, -0.52)]
            if let cell = beads.dropFirst(beads.count / 4).first(where: { !$0.heterocyst }) {
                marks.append(m("Cells strung like beads", Double(cell.centre.x), Double(cell.centre.y)))
            }
            if let heterocyst = beads.last(where: \.heterocyst) {
                marks.append(m("Heterocyst – fixes nitrogen from the air", Double(heterocyst.centre.x), Double(heterocyst.centre.y)))
            }
            return (p.phase, marks)
        case .branchedFilament:
            let cells = MicroscopeRenderer.trentepohliaCells(phase: p.phase, look: look)
            var marks = [m("Thick-walled, barrel-shaped cells", Double(cells[1].centre.x), Double(cells[1].centre.y - cells[1].width * 0.5))]
            let middle = cells[min(cells.count - 1, max(3, look.count ?? 8) / 2)]
            marks.append(m("Orange oil (carotenoids) – a sunscreen", Double(middle.centre.x), Double(middle.centre.y)))
            if let sporangium = cells.first(where: \.sporangium) {
                marks.append(m("Sporangium – releases swimming spores", Double(sporangium.centre.x), Double(sporangium.centre.y)))
            }
            return (p.phase, marks)
        case .chainDiatom:
            let cells = MicroscopeRenderer.chainCells(p.phase, look: look)
            let cl = 2 / Double(cells)
            return (p.phase, [
                m("Glass cylinder (frustule)", -1 + cl * 0.5, -0.21 / el),
                m("Golden-brown chloroplasts", -1 + cl * 2.5, 0.05 / el),
                m("Cells stay joined after dividing", -1 + cl * Double(min(4, cells - 1)), 0)]
                + (spines > 0 ? [m("Spines lock the cells together", -1 + cl, 0.15 / el)] : []))
        case .needleDiatom:
            return (p.phase, [
                m("Needle-shaped glass valve", -0.95, -0.03),
                m("Fine striae – rows of pores", 0.62, 0.04),
                m("Two golden plastids", -0.45, 0),
                m("Central area", 0.05, 0)])
        case .pollen:
            if cellHash(Int(p.phase * 1000), 64) < 0.5 {
                return (p.phase, [
                    m("Air sacs – it floats on the wind", 1.0, 0.2),
                    m("Body with the male cells", 0, 0.25),
                    m("Wall of sporopollenin", -0.3, -0.43)])
            }
            return (p.phase, [
                m("Three pores (triporate)", 0.72, 0),
                m("Wall of sporopollenin", cos(2.0) * 0.8, sin(2.0) * 0.8),
                m("Inside: the cells that will make sperm", -0.1, -0.15)])
        case .copepod:
            let sweep = pow(max(0, sin(p.age * 2.5 + p.phase)), 2) * 0.5
            return (p.heading, [
                m("Antennae – feel the way and steer hops", 1.0 - 0.25 * sweep, -0.575 + 0.1 * sweep),
                m("Red naupliar eye", 0.82, 0),
                m("Orange oil droplet – stored energy", 0.32, -0.08),
                m("Swimming legs", 0.17, 0.35),
                m("Tail fork (furca)", -1.15, 0.125),
                m("Jointed exoskeleton", -0.21, -0.2)])
        case .waterMite:
            let row = sin(time * 5 + 2 * 0.8) * 0.25
            let a1 = (-0.2 + row) + .pi / 2 * 0.6, a2 = a1 - 0.5
            let knee = CGPoint(x: cos(a1) * 1.25, y: sin(a1))
            let hair = CGPoint(x: knee.x + cos(a2) * 0.35, y: knee.y + sin(a2) * 0.35)
            let gut = CGPoint(x: (cellHash(0, 67) - 0.5) * 0.9, y: (cellHash(0, 68) - 0.5) * 0.8)
            return (p.heading, [
                m("Palps grab prey", 0.98, 0.17),
                m("Eyes", 0.55, -0.32),
                m("Hairy legs for rowing", hair.x, hair.y),
                m("Gut showing through the back", gut.x, gut.y),
                m("Red warning colour – fish spit them out", -0.45, 0.3)])
        case .boxMite:
            let fold = p.contraction
            let leg = MicroscopeRenderer.oribatidLeg(2, side: 1, time: time, phase: p.phase, fold: fold)
            let backX = -0.45 + 0.1 * fold
            if fold > 0.5 {
                return (p.heading, [
                    m("Folded shut – the shield closes over mouth and legs", 0.38, 0.02),
                    m("Notogaster – back armour hardened with calcium", backX, -0.3),
                    m("Legs tucked into grooves under the armour", Double(leg.foot.x), Double(leg.foot.y)),
                    m("Glossy, pitted cuticle", backX + 0.1, 0.32)])
            }
            return (p.heading, [
                m("Chelicerae – pincers that shred leaves and fungi", 1.0, 0.02),
                m("Prodorsum – a head shield that folds down like a lid", 0.66, 0.12),
                m("Sensillus – a club-shaped hair that feels the air", 0.58, -0.42),
                m("Notogaster – back armour hardened with calcium", backX, -0.3),
                m("Four pairs of legs – mites are arachnids", Double(leg.knee.x), Double(leg.knee.y)),
                m("Glossy, pitted cuticle with bristles", backX + 0.1, 0.32)])
        case .springtail:
            let furcula = MicroscopeRenderer.springtailFurcula(jump: p.contraction)
            let springMid = (Double(furcula.base.x + furcula.tip.x) / 2, 0.06)
            return (p.heading, [
                m("Antennae – four segments, for smelling and touch", 1.22, -0.19),
                m("No eyes – it lives in the dark", 0.84, 0.02),
                m("Six legs – a cousin of the insects", 0.5, 0.36),
                m("Collophore – a ventral tube that takes up water", 0.28, 0.02),
                m("Gut full of grazed fungi", -0.08, -0.05),
                m(p.contraction > 0.5 ? "Furcula – the spring snapped down: it's off!" : "Furcula – a spring folded under the belly",
                  springMid.0, springMid.1)])
        case .proturan:
            let feeler = MicroscopeRenderer.proturanFeeler(side: -1, time: time, phase: p.phase)
            return (p.heading + 0.03 * sin(time * 0.9 + p.phase), [
                m("Front legs held up as feelers – it has no antennae", Double(feeler.tip.x) - 0.08, Double(feeler.tip.y) + 0.02),
                m("Pseudoculus – a sense organ instead of eyes", 0.75, 0.075),
                m("Piercing mouthparts suck out fungal threads", 0.98, 0),
                m("Walks on just four legs", 0.36, 0.36),
                m("Twelve abdominal segments", -0.5, -0.11)])
        case .pauropod:
            let antenna = MicroscopeRenderer.pauropodAntenna(side: 1, time: time, phase: p.phase)
            let upper = MicroscopeRenderer.pauropodAntenna(side: -1, time: time, phase: p.phase)
            return (p.heading, [
                m("Branched antennae with long flagella", Double(upper.flagellum.x) - 0.12, Double(upper.flagellum.y) - 0.01),
                m("Globulus – a round sense organ", Double(antenna.lower.x), Double(antenna.lower.y)),
                m("Trichobothria – long hairs that feel air currents", -0.2, -0.62),
                m("Nine pairs of legs", 0.06, 0.37),
                m("Six back plates (tergites)", -0.5, 0.1),
                m("Small head without eyes", 0.74, 0)])
        default:
            return (0, [])
        }
    }

    private static func amoebaMarks(_ a: Amoeba) -> [AnatomyMark] {
        let r = a.radius, c = a.position
        func at(_ angle: Double, _ d: CGFloat) -> CGPoint { CGPoint(x: c.x + cos(angle) * d * r, y: c.y + sin(angle) * d * r) }
        let main = a.pods.count > 1 ? a.pods[1] : (a.pods.first ?? a.heading)
        let mito = cellHash(0, 21) * 2 * .pi + a.phase * 0.05
        var marks = [
            AnatomyMark(label: "Pseudopod – a 'false foot'", point: at(main, 1.1)),
            AnatomyMark(label: "Nucleus", point: at(a.heading + .pi, 0.25)),
            AnatomyMark(label: "Contractile vacuole pumps out water", point: at(a.heading + 2.4, 0.5)),
            AnatomyMark(label: "Clear outer ectoplasm", point: at(main + .pi, 0.92)),
            AnatomyMark(label: "Mitochondria", point: at(mito, 0.65 * CGFloat(sqrt(cellHash(0, 22)))))]
        if let v = a.vacuoles.first {
            marks.append(AnatomyMark(label: "Food vacuole digesting a meal", point: CGPoint(x: c.x + v.x * r, y: c.y + v.y * r)))
        }
        return marks
    }

    /// Fits the fungal threads into the drawing area and labels them.
    private static func layoutThreads(_ raw: [[CGPoint]], in rect: CGRect) -> ([[CGPoint]], [AnatomyMark]) {
        var threads = raw.filter { $0.count > 1 }
        if threads.isEmpty {
            // No record of the threads: draw a typical branching mycelium.
            for k in 0..<4 {
                var point = CGPoint(x: Double(k - 2) * 60, y: Double(k % 2) * 80 - 40)
                var heading = Double(k) * 1.4
                var thread = [point]
                for j in 0..<30 {
                    heading += (cellHash(k * 31 + j, 71) - 0.5) * 0.5
                    point = CGPoint(x: point.x + cos(heading) * 14, y: point.y + sin(heading) * 14)
                    thread.append(point)
                }
                threads.append(thread)
            }
        }
        let all = threads.flatMap { $0 } + [.zero]
        let minX = all.map(\.x).min() ?? 0, maxX = all.map(\.x).max() ?? 1
        let minY = all.map(\.y).min() ?? 0, maxY = all.map(\.y).max() ?? 1
        let scale = min(rect.width / max(maxX - minX, 1), rect.height / max(maxY - minY, 1))
        func place(_ p: CGPoint) -> CGPoint {
            CGPoint(x: rect.midX + (p.x - (minX + maxX) / 2) * scale, y: rect.midY + (p.y - (minY + maxY) / 2) * scale)
        }
        let placed = threads.map { $0.map(place) }
        var marks: [AnatomyMark] = []
        if let first = placed.first {
            marks.append(AnatomyMark(label: "Hypha – a thread of fungal cells", point: first[first.count / 2]))
            if first.count > 6 { marks.append(AnatomyMark(label: "Septum – a cross-wall", point: first[6])) }
        }
        if let longest = placed.max(by: { $0.count < $1.count }), let tip = longest.last {
            marks.append(AnatomyMark(label: "Growing tip", point: tip))
        }
        marks.append(AnatomyMark(label: "Here you hitched a ride", point: place(.zero)))
        return (placed, marks)
    }
}

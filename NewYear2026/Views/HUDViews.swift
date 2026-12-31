//
//  HUDViews.swift
//  NewYear2026
//
//  Overlay controls: player status, the strata "elevator", the large-animal
//  tracker, biodiversity bars and hints.
//

import SwiftUI

extension View {
    /// Liquid Glass on iOS 26+, a material panel on older systems (e.g. iPadOS 17).
    @ViewBuilder
    func panel(cornerRadius: CGFloat = 16) -> some View {
        if #available(iOS 26.0, macOS 26.0, tvOS 26.0, visionOS 26.0, *) {
            self.glassEffect(.regular, in: .rect(cornerRadius: cornerRadius))
        } else {
            self.background(.ultraThinMaterial, in: .rect(cornerRadius: cornerRadius))
        }
    }
}

/// Top bar: own aspect, players, positioning mode, online state.
struct StatusBar: View {
    let model: GameModel
    @Binding var mode: MapMode
    @State private var confirmRestart = false

    var body: some View {
        HStack(spacing: 12) {
            aspectMenu
            Picker("View", selection: $mode) {
                ForEach(MapMode.allCases) { mode in
                    Label(mode.rawValue, systemImage: mode.symbol).tag(mode)
                }
            }
            .pickerStyle(.segmented)
            .frame(maxWidth: 260)

            VStack(alignment: .leading, spacing: 2) {
                Label("\(model.players.count) on the table\(model.isHost ? " · host" : "")", systemImage: "person.3.fill")
                    .font(.caption.bold())
                Text(model.rangingStatus)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
            settingsMenu
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .panel()
    }

    private var aspectMenu: some View {
        Menu {
            ForEach(Aspect.allCases) { aspect in
                let holder = model.players.first { $0.aspect == aspect }
                Button {
                    model.requestAspect(aspect)
                } label: {
                    Label("\(aspect.title)\(holder.map { $0.id == model.localID ? " (you)" : " – \($0.name)" } ?? "")",
                          systemImage: aspect.symbol)
                }
            }
        } label: {
            HStack(spacing: 8) {
                Image(systemName: model.myAspect?.symbol ?? "questionmark")
                    .font(.title3)
                    .foregroundStyle(.white)
                    .frame(width: 36, height: 36)
                    .background(model.myAspect?.color ?? .gray, in: .circle)
                VStack(alignment: .leading, spacing: 0) {
                    Text(model.playerName).font(.caption2).foregroundStyle(.secondary)
                    Text(model.myAspect?.title ?? "Joining…").font(.subheadline.bold())
                }
            }
        }
        .accessibilityLabel("Your aspect: \(model.myAspect?.title ?? "none"). Tap to change.")
    }

    private var settingsMenu: some View {
        Menu {
            Section("Find my device by") {
                Button {
                    model.setManualPositioning(false)
                } label: {
                    Label("Echo-location", systemImage: model.manualPositioning ? "waveform" : "checkmark")
                }
                Button {
                    model.setManualPositioning(true)
                } label: {
                    Label("Touch (drag marker in Layer view)", systemImage: model.manualPositioning ? "checkmark" : "hand.draw")
                }
            }
            Button {
                model.requestNewWoodland()
            } label: {
                Label("Grow a new woodland", systemImage: "arrow.triangle.2.circlepath")
            }
            Button(role: .destructive) {
                confirmRestart = true
            } label: {
                Label("Start over for everyone…", systemImage: "arrow.counterclockwise")
            }
            Button(role: model.isOnline ? .destructive : nil) {
                model.toggleOnline()
            } label: {
                Label(model.isOnline ? "Leave the table" : "Join the table",
                      systemImage: model.isOnline ? "rectangle.portrait.and.arrow.right" : "person.badge.plus")
            }
        } label: {
            Image(systemName: "ellipsis.circle")
                .font(.title2)
        }
        .accessibilityLabel("Game options")
        .confirmationDialog("Start over for everyone?", isPresented: $confirmRestart, titleVisibility: .visible) {
            Button("Start over", role: .destructive) { model.requestRestart() }
        } message: {
            Text("Grows a new woodland and empties the field album on every device at the table. This cannot be undone.")
        }
    }
}

/// Vertical strata selector: chooses which layer this device acts on.
struct StrataElevator: View {
    let model: GameModel

    var body: some View {
        VStack(spacing: 4) {
            ForEach(Stratum.allCases) { stratum in
                let others = model.players.filter { $0.stratum == stratum && $0.id != model.localID }
                Button {
                    model.selectStratum(stratum)
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: stratum.symbol)
                            .frame(width: 20)
                        Text(stratum.title)
                            .font(.caption.weight(stratum == model.stratum ? .bold : .regular))
                        Spacer(minLength: 2)
                        HStack(spacing: -4) {
                            ForEach(others) { player in
                                Circle()
                                    .fill(player.aspect?.color ?? .gray)
                                    .frame(width: 10, height: 10)
                            }
                        }
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 6)
                    .frame(width: 150)
                    .background(stratum == model.stratum ? (model.myAspect?.color ?? .accentColor).opacity(0.55) : .clear,
                                in: .rect(cornerRadius: 8))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(stratum.title)\(stratum == model.stratum ? ", selected" : "")")
                if stratum == .ground {
                    Divider().overlay(.brown)
                        .frame(width: 150)
                }
            }
        }
        .padding(8)
        .panel()
    }
}

/// Bottom panel: animals, root health, biodiversity, hints and news.
struct EcologyPanel: View {
    let model: GameModel
    @State private var expanded = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 14) {
                ForEach(model.animals) { animal in
                    AnimalBadge(animal: animal)
                }
                Spacer(minLength: 4)
                if let terrain = model.terrain {
                    RootHealthGauge(value: model.field.landMean(.rootHealth, terrain: terrain, forestOnly: true))
                }
                Button {
                    withAnimation(.snappy) { expanded.toggle() }
                } label: {
                    Image(systemName: expanded ? "chevron.down.circle.fill" : "chevron.up.circle.fill")
                        .font(.title2)
                }
                .accessibilityLabel(expanded ? "Hide details" : "Show details")
            }

            if let news = model.log.last {
                Text(news).font(.caption).lineLimit(1)
            }

            if expanded {
                HStack(alignment: .top, spacing: 16) {
                    BiodiversityBars(model: model)
                        .frame(maxWidth: 260)
                    VStack(alignment: .leading, spacing: 6) {
                        ForEach(model.hints(), id: \.self) { hint in
                            Label(hint, systemImage: "lightbulb.fill")
                                .font(.caption)
                                .labelStyle(.titleAndIcon)
                        }
                        if let aspect = model.myAspect {
                            Text("Tip: your \(aspect.title.lowercased()) works differently on every layer – try the strata on the right.")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                .transition(.opacity.combined(with: .move(edge: .bottom)))
            }
        }
        .padding(12)
        .panel(cornerRadius: 20)
    }
}

struct AnimalBadge: View {
    let animal: AnimalState

    var body: some View {
        VStack(spacing: 2) {
            ZStack {
                Circle()
                    .stroke(.white.opacity(0.2), lineWidth: 4)
                Circle()
                    .trim(from: 0, to: CGFloat(animal.progress))
                    .stroke(animal.resident ? Color.yellow : Color.green, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Text(animal.species.emoji)
                    .font(.title2)
                    .opacity(animal.status == .absent ? 0.35 : 1)
            }
            .frame(width: 44, height: 44)
            Text(animal.status.rawValue)
                .font(.caption2)
                .foregroundStyle(animal.resident ? .yellow : .secondary)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(animal.species.title): \(animal.status.rawValue), \(Int(animal.progress * 100)) percent settled")
    }
}

struct RootHealthGauge: View {
    let value: Float

    var body: some View {
        VStack(spacing: 2) {
            Gauge(value: Double(value)) {
                Image(systemName: "arrow.triangle.branch")
            } currentValueLabel: {
                Text("\(Int(value * 100))")
            }
            .gaugeStyle(.accessoryCircularCapacity)
            .tint(value > 0.5 ? .green : (value > 0.3 ? .orange : .red))
            .scaleEffect(0.75)
            .frame(width: 44, height: 44)
            Text("Roots").font(.caption2).foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Tree root health \(Int(value * 100)) percent")
    }
}

struct BiodiversityBars: View {
    let model: GameModel

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text("Life in the woods").font(.caption.bold())
            if let terrain = model.terrain {
                ForEach(Layer.organisms, id: \.self) { layer in
                    let value = model.field.landMean(layer, terrain: terrain)
                    HStack(spacing: 6) {
                        Text(layer.title).font(.caption2).frame(width: 56, alignment: .leading)
                        GeometryReader { proxy in
                            ZStack(alignment: .leading) {
                                Capsule().fill(.white.opacity(0.15))
                                Capsule().fill(layer.color).frame(width: proxy.size.width * CGFloat(min(value * 2, 1)))
                            }
                        }
                        .frame(height: 6)
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(layer.title) \(Int(value * 100)) percent")
                }
            }
        }
    }
}

/// Celebration when every large omnivore lives in the woods.
struct VictoryOverlay: View {
    let onDismiss: () -> Void

    var body: some View {
        VStack(spacing: 12) {
            Text("🦡 🐗 🦊 🦝 🐻").font(.largeTitle)
            Text("The woods are thriving!").font(.title.bold())
            Text("Every large omnivore now lives here permanently. Healthy roots, rich soil and a web of tiny lives made it possible.")
                .multilineTextAlignment(.center)
                .frame(maxWidth: 420)
            Button("Keep tending the woods", action: onDismiss)
                .buttonStyle(.borderedProminent)
        }
        .padding(28)
        .panel(cornerRadius: 28)
    }
}

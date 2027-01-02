//
//  ContentView.swift
//  NewYear2026
//
//  Created by Hauke Bartsch on 27/12/2026.
//

import SwiftUI

struct ContentView: View {
    @State private var model = GameModel()
    @State private var mode: MapMode = .volume
    @State private var victoryDismissed = false
    @State private var showSplash = true
    @State private var diving = false
    @State private var showGuide = false
    @State private var showAlbum = false
    @State private var showCellLab = false
    /// The guide opens by itself only on the very first launch.
    @AppStorage("hasSeenOverviewGuide") private var hasSeenGuide = false

    var body: some View {
        ZStack {
            paperColor
                .ignoresSafeArea()

            Group {
                switch mode {
                case .volume:
                    // Top-down focal plane of the active stratum, with the
                    // strata directly above and below faint and out of focus.
                    LayerCanvas(model: model, stratum: model.stratum, depthRange: 1, faintNeighbours: true,
                                initialZoom: 2.5, paused: diving)
                case .layer:
                    LayerCanvas(model: model, stratum: model.stratum, paused: diving)
                case .section:
                    SectionCanvas(model: model, paused: diving)
                }
            }
            .overlay(alignment: .topLeading) {
                Button {
                    withAnimation(.easeInOut) { showGuide = true }
                } label: {
                    Label("How to play", systemImage: "questionmark.circle.fill")
                        .font(.callout.bold())
                }
                .buttonStyle(.bordered)
                .background(.regularMaterial, in: .capsule)
                .padding(8)
            }
            .padding(.top, 70)
            .padding(.bottom, 110)
            .padding(.trailing, 170)

            VStack(spacing: 10) {
                StatusBar(model: model, mode: $mode)
                HStack(alignment: .top) {
                    Spacer()
                    VStack(spacing: 8) {
                        StrataElevator(model: model)
                        Button {
                            withAnimation(.easeInOut) { diving = true }
                        } label: {
                            Label("Dive as a bacterium", systemImage: "microbe.fill")
                                .font(.caption.bold())
                                .frame(width: 150)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(Color(red: 0.55, green: 0.45, blue: 0.75))
                        Button {
                            withAnimation(.easeInOut) { showAlbum = true }
                        } label: {
                            Label("Field album (\(model.album.pages.count))", systemImage: "book.closed.fill")
                                .font(.caption.bold())
                                .frame(width: 150)
                        }
                        .buttonStyle(.bordered)
                        .background(.regularMaterial, in: .capsule)
                        Button {
                            withAnimation(.easeInOut) { showCellLab = true }
                        } label: {
                            Label("Your bacterium", systemImage: "magnifyingglass")
                                .font(.caption.bold())
                                .frame(width: 150)
                        }
                        .buttonStyle(.bordered)
                        .background(.regularMaterial, in: .capsule)
                    }
                }
                Spacer()
                EcologyPanel(model: model)
            }
            .padding(10)

            if showGuide {
                Color.black.opacity(0.25)
                    .ignoresSafeArea()
                    .onTapGesture { closeGuide() }
                OverviewGuide(model: model) { closeGuide() }
                    .transition(.scale(scale: 0.95).combined(with: .opacity))
            }

            if showAlbum {
                FieldAlbumView(album: model.album, me: model.playerName) {
                    withAnimation(.easeInOut) { showAlbum = false }
                }
                .transition(.opacity)
                .zIndex(2)
            }

            if showCellLab {
                CellLabView {
                    withAnimation(.easeInOut) { showCellLab = false }
                }
                .transition(.opacity)
                .zIndex(2)
            }

            if model.terrain == nil || showSplash {
                ZStack {
                    Color(red: 0.07, green: 0.10, blue: 0.08).ignoresSafeArea()
                    VStack(spacing: 24) {
                        WoodlandLogo(markSize: 140)
                        ProgressView("Growing the woods…")
                    }
                }
                .environment(\.colorScheme, .dark)
                .transition(.opacity)
            }

            if model.won && !victoryDismissed {
                VictoryOverlay { victoryDismissed = true }
            }

            if diving {
                // Runs locally; the shared woods keep going in the background.
                MicrobeDiveView(stratum: model.stratum, album: model.album.pages, playerName: model.playerName,
                                onDiscover: { model.recordSpecimen($0) }) { improvement, discoveries in
                    model.completeMicrobeDive(improvement: improvement, discoveries: discoveries)
                    withAnimation(.easeInOut) { diving = false }
                }
                .transition(.opacity)
                .zIndex(1)
            }
        }
        .preferredColorScheme(.light)
        .task {
            model.start()
            try? await Task.sleep(for: .seconds(2))
            withAnimation(.easeOut(duration: 0.6)) { showSplash = false }
            if !hasSeenGuide {
                withAnimation(.easeInOut.delay(0.4)) { showGuide = true }
            }
        }
    }

    private func closeGuide() {
        hasSeenGuide = true
        withAnimation(.easeInOut) { showGuide = false }
    }
}

#Preview {
    ContentView()
}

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

    var body: some View {
        ZStack {
            paperColor
                .ignoresSafeArea()

            Group {
                switch mode {
                case .volume:
                    // Top-down focal plane of the active stratum, with the
                    // strata directly above and below faint and out of focus.
                    LayerCanvas(model: model, stratum: model.stratum, depthRange: 1, faintNeighbours: true)
                case .layer:
                    LayerCanvas(model: model, stratum: model.stratum)
                case .section:
                    SectionCanvas(model: model)
                }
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
                    }
                }
                Spacer()
                EcologyPanel(model: model)
            }
            .padding(10)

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
                MicrobeDiveView { improvement, discoveries in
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
        }
    }
}

#Preview {
    ContentView()
}

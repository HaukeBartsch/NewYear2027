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

    var body: some View {
        ZStack {
            Color(red: 0.07, green: 0.10, blue: 0.08)
                .ignoresSafeArea()

            Group {
                switch mode {
                case .volume:
                    VolumeCanvas(model: model) { stratum in
                        model.selectStratum(stratum)
                    }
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
                    StrataElevator(model: model)
                }
                Spacer()
                EcologyPanel(model: model)
            }
            .padding(10)

            if model.terrain == nil {
                ProgressView("Growing the woods…")
                    .padding()
                    .panel()
            }

            if model.won && !victoryDismissed {
                VictoryOverlay { victoryDismissed = true }
            }
        }
        .preferredColorScheme(.dark)
        .task { model.start() }
    }
}

#Preview {
    ContentView()
}

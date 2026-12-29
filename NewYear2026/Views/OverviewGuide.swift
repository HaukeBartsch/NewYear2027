//
//  OverviewGuide.swift
//  NewYear2026
//
//  "How to play" card for the overview screen: what the markers, labels and
//  controls mean and what a player can do.
//

import SwiftUI

struct OverviewGuide: View {
    let model: GameModel
    let onClose: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("Tending the woods together")
                    .font(.title2.bold())
                Spacer()
                Button(action: onClose) {
                    Image(systemName: "xmark.circle.fill").font(.title2)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Close")
            }
            Text("Put your devices on the table. Together they form one woodland. Heal it until every large animal moves in for good.")
                .font(.callout)

            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    item("person.crop.circle", "Your name and layer",
                         "You are **\(model.playerName)**. The label under each device marker, such as \"\(model.playerName) · \(model.stratum.title)\", shows a player's name and the layer they're working on. \"(locating…)\" means echo-location is still finding that device on the table.")
                    item(model.myAspect?.symbol ?? "sparkles", "Your aspect",
                         "Each device brings one force of nature: rain, sunlight, deadwood, wildflowers, soil or ancient trees. It works inside the coloured circle around your device. Tap your aspect (top left) to swap with another player.")
                    item("square.stack.3d.up", "Layers",
                         "The woods have eight layers, from the air down to deep soil. Pick one on the right, and your aspect acts there. The same aspect does different things on each layer. Coloured dots show where the other players are.")
                    item("map", "The map",
                         "You're looking straight down on your layer. The layers above and below shine through, faint and blurred. Drag to look around. Pinch or use the magnifier buttons to zoom: the closer you get, the more detail appears.")
                    item("location", "Where your device is",
                         "Echo-location measures where the devices stand on the table, using short chirps. Move your device to move your circle. Or choose touch positioning in the ••• menu and drag your marker instead.")
                    item("rectangle.split.3x1", "Views",
                         "Volume: this overview. Layer: the layer with more of the layers around it. Section: a vertical cut through the woods at your position.")
                    item("microbe.fill", "Dive as a bacterium",
                         "Shrink down into the soil water. Clean up poison, release nutrients and fill your journal. A good dive boosts the woods around you.")
                    item("pawprint", "Goal",
                         "The bottom bar shows the large animals and the health of the tree roots. Healthy roots, rich soil and lots of small life make the animals visit, and then stay. Open the bar for hints.")
                }
            }
        }
        .padding(20)
        .frame(maxWidth: 560, maxHeight: 620)
        .panel(cornerRadius: 24)
        .padding()
    }

    private func item(_ symbol: String, _ title: String, _ text: LocalizedStringKey) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: symbol)
                .font(.title3)
                .frame(width: 30)
                .foregroundStyle(model.myAspect?.color ?? .accentColor)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline)
                Text(text).font(.callout).fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

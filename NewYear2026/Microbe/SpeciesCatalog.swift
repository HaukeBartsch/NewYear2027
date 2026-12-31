//
//  SpeciesCatalog.swift
//  NewYear2026
//
//  Every organism in the Microbe Dive, in journal and album order. To add an
//  organism, add an entry here that reuses a body plan and a behaviour (see
//  Species.swift). Keep `id`s stable: they are stored in saved album pages.
//
//  Sizes are in points of the water film (an 80-point bacterium is ~2 µm);
//  abundance is per 2400 × 2400 patch and is scaled up with the film's area.
//

import Foundation

nonisolated extension Species {
    /// Fungal threads – bacterial highways; not particles.
    static let mycelium = Species(
        id: "mycelium", title: "Mycelium", icon: "🕸️",
        plate: PlateTitle("Cenococcum geophilum", "Gloniaceae", "Fungi · mycorrhizal mycelium", "hyphae 2–8 µm wide"),
        fact: "Fungal threads are bacterial highways – swim along them to travel faster. They also feed tree roots.",
        body: .mycelium, behaviour: .mycelium, radius: 0, abundance: .everywhere(0))

    /// The large naked amoebae that hunt bacteria; not particles.
    static let amoeba = Species(
        id: "amoeba", title: "Amoeba", icon: "🫧",
        plate: PlateTitle("Amoeba proteus", "Amoebidae", "Amoebozoa", "0.2–0.7 mm"),
        shell: "Soft · no shell at all",
        fact: "Amoebae crawl on pseudopods and swallow bacteria whole. Digesting them releases nitrogen that tree roots can take up – the 'microbial loop'. Don't get caught!",
        body: .amoeba, behaviour: .amoeba, radius: 0, abundance: .everywhere(0))

    /// Proturans and pauropods keep to the deeper soil.
    private static let deepSoilFauna = Abundance([.topsoil: 3, .roots: 3, .ground: 1, .deepSoil: 1])

    /// The hand-drawn species, in journal order; the species from SpeciesData.json follow them in `catalog`.
    static let handmade: [Species] = [
        // MARK: Viruses and spores
        Species(
            id: "tailedPhage", title: "Tailed phage", icon: "🦠",
            plate: PlateTitle("Tequatrovirus T4", "Straboviridae", "Tailed bacteriophage", "0.2 µm"),
            fact: "Bacteriophages inject their DNA into bacteria. Keep your distance – they hunt cells like you!",
            body: .tailedPhage, behaviour: .phage, radius: 9, sizeVariation: 1...1, abundance: .everywhere(5)),
        Species(
            id: "filamentousPhage", title: "Filamentous phage", icon: "🦠",
            plate: PlateTitle("Inovirus M13", "Inoviridae", "Filamentous bacteriophage", "0.9 µm long, 6 nm wide"),
            fact: "Long, thread-like phages slip out of bacteria without bursting them.",
            body: .filamentousPhage, behaviour: .phage, radius: 12, sizeVariation: 1...1, abundance: .everywhere(5)),
        Species(
            id: "envelopedVirus", title: "Spiky virus", icon: "🦠",
            plate: PlateTitle("Cystovirus phi6", "Cystoviridae", "Enveloped bacteriophage", "85 nm"),
            fact: "Many viruses wear a spiky coat. Soil holds billions of viruses in every gram.",
            body: .envelopedVirus, behaviour: .phage, radius: 8, sizeVariation: 1...1, abundance: .everywhere(5)),
        Species(
            id: "roundSpore", title: "Round fungal spore", icon: "🟤",
            plate: PlateTitle("Penicillium sp.", "Aspergillaceae", "Fungi · conidium", "3 µm"),
            fact: "Fungal spores wait for good water. Add nutrients and they will germinate.",
            body: .roundSpore, behaviour: .spore, radius: 10, sizeVariation: 1...1, abundance: .everywhere(14)),
        Species(
            id: "ovalSpore", title: "Oval fungal spore", icon: "🟤",
            plate: PlateTitle("Cladosporium sp.", "Cladosporiaceae", "Fungi · conidium", "4–8 µm"),
            fact: "Thick-walled spores survive drought for years.",
            body: .ovalSpore, behaviour: .spore, radius: 11, sizeVariation: 1...1, abundance: .everywhere(14)),
        mycelium,
        amoeba,

        // MARK: Creatures in the style of Ernst Haeckel's "Kunstformen der Natur" (1904)
        Species(
            id: "diatom", title: "Diatom", icon: "💠",
            plate: PlateTitle("Cyclotella meneghiniana", "Stephanodiscaceae", "Centric diatom", "10–40 µm"),
            shell: "Hard shell · glass (silica)",
            fact: "Diatoms build glass shells of silica, patterned with rows of tiny pores. Ernst Haeckel drew dozens of them in 'Art Forms in Nature' (1904).",
            body: .centricDiatom, behaviour: .glider(pace: 10), radius: 55, abundance: .everywhere(5),
            thrivesInCleanWater: true),
        Species(
            id: "desmid", title: "Desmid", icon: "❇️",
            plate: PlateTitle("Micrasterias rotata", "Desmidiaceae", "Green alga · desmid", "0.2–0.3 mm"),
            shell: "Soft · cellulose cell wall",
            fact: "Desmids are green algae made of two mirror-image halves joined at a narrow waist. They only thrive in clean water – a sign of a healthy wetland.",
            body: .lobedDesmid, behaviour: .glider(pace: 3), radius: 60, abundance: .everywhere(5),
            thrivesInCleanWater: true),
        Species(
            id: "heliozoan", title: "Sun animalcule", icon: "☀️",
            plate: PlateTitle("Actinophrys sol", "Actinophryidae", "Heliozoa · sun animalcule", "40–50 µm"),
            shell: "Soft · stiff needle-like arms",
            fact: "'Sun animalcules' radiate stiff, needle-like arms that catch passing food. Haeckel loved their star-like symmetry.",
            body: .heliozoan, behaviour: .ambush, radius: 40, abundance: .everywhere(5),
            deterrence: .radii(3.4)),
        Species(
            id: "testateAmoeba", title: "Shelled amoeba", icon: "🐚",
            plate: PlateTitle("Arcella vulgaris", "Arcellidae", "Testate amoeba", "0.1–0.15 mm"),
            shell: "Hard shell · self-made protein shell",
            fact: "This amoeba lives in a shell it builds itself. Soil scientists count shelled amoebae to judge how moist and healthy a soil is.",
            body: .honeycombTest, behaviour: .creeper(pace: 18), radius: 48, abundance: .everywhere(5),
            deterrence: .within(140)),

        // MARK: More real soil-water specimens, with hard shells and soft bodies
        Species(
            id: "difflugia", title: "Sand-grain amoeba", icon: "🏺",
            plate: PlateTitle("Difflugia oblonga", "Difflugiidae", "Testate amoeba", "0.1–0.3 mm"),
            shell: "Hard shell · glued sand grains",
            fact: "Difflugia picks up sand grains and bits of old diatom shells and glues them into an urn-shaped house, with an opening at the neck for its pseudopods.",
            body: .sandTest, behaviour: .creeper(pace: 12), radius: 46, abundance: .everywhere(4),
            deterrence: .within(140)),
        Species(
            id: "euglypha", title: "Glass-scale amoeba", icon: "🥚",
            plate: PlateTitle("Euglypha tuberculata", "Euglyphidae", "Testate amoeba · Cercozoa", "45–100 µm"),
            shell: "Hard shell · overlapping glass scales",
            fact: "Euglypha makes oval glass scales inside its cell and lays them out like roof tiles to build its shell. Before it divides, it makes a spare set for its daughter.",
            body: .scaleTest, behaviour: .creeper(pace: 18), radius: 40, abundance: .everywhere(4),
            deterrence: .within(140)),
        Species(
            id: "pinnularia", title: "Boat diatom", icon: "🛶",
            plate: PlateTitle("Pinnularia viridis", "Pinnulariaceae", "Pennate diatom", "0.1–0.2 mm"),
            shell: "Hard shell · glass (silica)",
            fact: "A boat-shaped diatom. It glides by pushing out mucus through a slit along its glass shell, called the raphe. You can see the rows of ribs across the shell.",
            body: .pennateDiatom, behaviour: .glider(pace: 14), radius: 60, abundance: .everywhere(4)),
        Species(
            id: "keratella", title: "Armoured rotifer", icon: "🛡️",
            plate: PlateTitle("Keratella cochlearis", "Brachionidae", "Rotifera · wheel animal", "0.1–0.2 mm"),
            shell: "Hard shell · armoured lorica",
            fact: "A tiny animal in armour. Its hard lorica has six spines at the front. A crown of beating cilia, the 'wheel organ', whirls bacteria and algae into its jaws.",
            body: .loricateRotifer,
            behaviour: .grazer(Grazer(pace: 22, gait: .steady, menu: [.coccus, .flagellate])),
            radius: 50, abundance: .everywhere(3),
            deterrence: .scares([.coccus, .flagellate])),
        Species(
            id: "tardigrade", title: "Water bear", icon: "🐻",
            plate: PlateTitle("Macrobiotus hufelandi", "Macrobiotidae", "Tardigrada · water bear", "0.3–0.7 mm"),
            shell: "Soft · flexible cuticle",
            fact: "Water bears walk on eight stubby, clawed legs. When the soil dries out, they curl into a 'tun' and can survive like that for years.",
            body: .tardigrade,
            behaviour: .grazer(Grazer(pace: 8, gait: .plodding, menu: [.flagellate, .ciliate])),
            radius: 75, abundance: .everywhere(2),
            deterrence: .scares([.flagellate])),
        Species(
            id: "nematode", title: "Roundworm", icon: "🪱",
            plate: PlateTitle("Caenorhabditis elegans", "Rhabditidae", "Nematoda · roundworm", "1 mm"),
            shell: "Soft · flexible cuticle",
            fact: "Roundworms are the most common animals in soil. Bacteria-eating nematodes release extra nitrogen that plants take up – and they will happily eat you!",
            body: .nematode,
            behaviour: .grazer(Grazer(pace: 18, gait: .tracking, menu: [.coccus])),
            radius: 95, abundance: .everywhere(3),
            deterrence: .scares([.coccus]), excretesNitrogen: true),
        Species(
            id: "vorticella", title: "Bell animalcule", icon: "🔔",
            plate: PlateTitle("Vorticella campanula", "Vorticellidae", "Ciliophora · bell animalcule", "bell 50–150 µm"),
            shell: "Soft · naked cell on a spring stalk",
            fact: "A bell-shaped ciliate on a stalk. When something disturbs it, a fibre in the stalk coils it up like a spring in a few thousandths of a second.",
            body: .stalkedBell, behaviour: .bellOnStalk, radius: 32, abundance: .everywhere(4)),

        // MARK: Colourful soil-water life: rusty spirals, red cysts, glass chains and needles, pollen, crustaceans
        Species(
            id: "ironBacteria", title: "Iron bacteria", icon: "🌀",
            plate: PlateTitle("Gallionella ferruginea", "Gallionellaceae", "Iron-oxidising bacterium", "cell 1–2 µm, stalk to 0.2 mm"),
            shell: "Soft cells · rusty iron-oxide stalks",
            fact: "Iron bacteria such as Gallionella get their energy from dissolved iron. They leave behind twisted ribbons of rust – and the rust binds poisons such as arsenic and heavy metals.",
            body: .ironStalk, behaviour: .poisonBinder, radius: 70, abundance: .everywhere(4)),
        Species(
            id: "haematococcus", title: "Blood-rain alga", icon: "🔴",
            plate: PlateTitle("Haematococcus pluvialis", "Haematococcaceae", "Green alga · resting cyst", "10–50 µm"),
            shell: "Hard · thick-walled resting cyst",
            fact: "A green alga that makes a red pigment (astaxanthin) as a sunscreen when life gets hard. In clean water rich in nutrients it turns green again.",
            body: .redCyst, behaviour: .glider(pace: 3), radius: 26, abundance: .everywhere(6)),
        Species(
            id: "melosira", title: "Chain diatom", icon: "🎞️",
            plate: PlateTitle("Melosira varians", "Melosiraceae", "Chain-forming diatom", "cells 10–30 µm"),
            shell: "Hard shell · glass (silica)",
            fact: "Melosira diatoms stay stuck together after they divide, forming long chains of glass cylinders packed with golden-brown chloroplasts.",
            body: .chainDiatom, behaviour: .glider(pace: 4), radius: 70, abundance: .everywhere(4)),
        Species(
            id: "synedra", title: "Needle diatom", icon: "📏",
            plate: PlateTitle("Ulnaria ulna (Synedra)", "Fragilariaceae", "Needle diatom", "up to 0.5 mm"),
            shell: "Hard shell · glass (silica)",
            fact: "A needle-shaped diatom, up to half a millimetre long – a giant among algae. Diatoms make about a fifth of the oxygen on Earth.",
            body: .needleDiatom, behaviour: .glider(pace: 14), radius: 85, abundance: .everywhere(4)),
        Species(
            id: "pollen", title: "Pollen grain", icon: "🌼",
            plate: PlateTitle("Betula pendula", "Betulaceae", "Pollen grain · silver birch", "20–25 µm"),
            shell: "Hard wall · sporopollenin, nature's toughest polymer",
            fact: "Pollen from the trees above rains down into the soil. Its tough wall resists decay, but bacteria and fungi slowly feast on it. It makes a good meal!",
            body: .pollen, behaviour: .food, radius: 16, sizeVariation: 0.875...1.125, abundance: .everywhere(15)),
        Species(
            id: "copepod", title: "Moss copepod", icon: "🦐",
            plate: PlateTitle("Bryocamptus sp.", "Canthocamptidae", "Crustacea · harpacticoid copepod", "0.4–0.7 mm"),
            shell: "Hard · jointed exoskeleton",
            fact: "Tiny crustaceans called harpacticoid copepods live in wet moss and soil. They hop along on their legs and store food as a bright orange oil droplet.",
            body: .copepod,
            behaviour: .grazer(Grazer(pace: 30, gait: .hopping, menu: [.coccus, .flagellate])),
            radius: 60, abundance: .everywhere(3),
            deterrence: .scares([.coccus, .flagellate])),
        Species(
            id: "waterMite", title: "Water mite", icon: "🕷️",
            plate: PlateTitle("Hydrachna geographica", "Hydrachnidae", "Arachnida · water mite", "2–8 mm"),
            shell: "Hard · armoured exoskeleton",
            fact: "Water mites are bright red relatives of spiders, with eight hairy legs for rowing. Their red colour warns fish that they taste bad.",
            body: .waterMite,
            behaviour: .grazer(Grazer(pace: 26, gait: .steady, menu: [.ciliate, .flagellate])),
            radius: 45, abundance: .everywhere(2),
            deterrence: .scares([.flagellate, .ciliate])),

        // MARK: Soil mesofauna (0.1–2 mm): litter and fungus eaters that open channels in the soil
        Species(
            id: "oribatidMite", title: "Box mite", icon: "🪲",
            plate: PlateTitle("Steganacarus magnus", "Phthiracaridae", "Acari · Oribatida", "0.6–1 mm"),
            shell: "Hard · armour hardened with calcium",
            fact: "Beetle mites are the most common arthropods in forest soil – tens of thousands live under one square metre. They chew dead leaves and fungi. This box mite folds its head shield down like a lid when threatened.",
            body: .boxMite,
            behaviour: .litterFeeder(LitterFeeder(pace: 9, defence: .foldShut, shredRate: 0.012, prefersLitter: true)),
            // Crowds the litter and topsoil, and climbs bark and moss on trees.
            radius: 62, abundance: Abundance([.ground: 4, .topsoil: 4, .roots: 2, .stems: 2, .branches: 2,
                                              .treetops: 1, .deepSoil: 1, .air: 0])),
        Species(
            id: "springtail", title: "Springtail", icon: "🦗",
            plate: PlateTitle("Folsomia candida", "Isotomidae", "Collembola", "1.5–3 mm"),
            shell: "Soft · water-repellent cuticle",
            fact: "Springtails graze on fungi and rotting leaves. A spring (the furcula) folded under the belly snaps down and flings them many body lengths away from danger.",
            body: .springtail,
            behaviour: .litterFeeder(LitterFeeder(pace: 20, defence: .jump)),
            radius: 80,
            abundance: Abundance([.ground: 4, .topsoil: 4, .roots: 2, .stems: 1, .branches: 1, .treetops: 1,
                                  .air: 0, .deepSoil: 0])),
        Species(
            id: "proturan", title: "Proturan", icon: "🐜",
            plate: PlateTitle("Acerentomon sp.", "Acerentomidae", "Protura · coneheads", "1–1.5 mm"),
            shell: "Soft · thin, pale cuticle",
            fact: "Proturans have no eyes and no antennae. They walk on four legs and hold their front legs up like feelers, sucking the juice out of fungal threads.",
            body: .proturan,
            behaviour: .litterFeeder(LitterFeeder(pace: 11, defence: .none, eatsLitter: false)),
            radius: 80, abundance: deepSoilFauna),
        Species(
            id: "pauropod", title: "Pauropod", icon: "🐛",
            plate: PlateTitle("Pauropus silvaticus", "Pauropodidae", "Myriapoda · Pauropoda", "0.5–1.5 mm"),
            shell: "Soft · thin, pale cuticle",
            fact: "Pauropods are tiny, pale relatives of millipedes, with nine pairs of legs and branched antennae. They dash through soil pores, eating fungi and mould.",
            body: .pauropod,
            behaviour: .litterFeeder(LitterFeeder(pace: 30, defence: .dash)),
            radius: 58, abundance: deepSoilFauna),

        // MARK: Cyanobacteria, and algae that live on bark and leaves
        Species(
            id: "nostoc", title: "Star jelly", icon: "📿",
            plate: PlateTitle("Nostoc commune", "Nostocaceae", "Cyanobacterium · colony in jelly", "cells 4–6 µm, colonies to a few cm"),
            shell: "Soft · cells in a tough jelly",
            fact: "Nostoc strings its cells like beads inside a tough jelly. The larger, pale beads are heterocysts: they take nitrogen gas from the air and turn it into fertiliser. Dried colonies look like black crusts on the ground and swell back to life within hours of rain.",
            body: .beadedFilament, behaviour: .glider(pace: 0), radius: 70,
            abundance: Abundance([.ground: 4, .topsoil: 2, .roots: 1, .stems: 1, .air: 1]),
            fixesNitrogen: true,
            source: "Bornet & Flahault, Révision des Nostocacées hétérocystées (1886–88)"),
        Species(
            id: "oscillatoria", title: "Swaying blue-green thread", icon: "〰️",
            plate: PlateTitle("Oscillatoria limosa", "Oscillatoriaceae", "Cyanobacterium · filament", "cells 11–20 µm wide"),
            shell: "Soft · thin slime sheath",
            fact: "Oscillatoria glides slowly forwards and waves its front end from side to side – that's where its name comes from. It has no flagella: it slides on slime it pushes out. Cyanobacteria like it invented the photosynthesis that filled Earth's air with oxygen.",
            body: .trichome, look: Look(count: 30), behaviour: .glider(pace: 8), radius: 85,
            abundance: Abundance([.ground: 3, .topsoil: 4, .roots: 2, .deepSoil: 1]),
            source: "Gomont, Monographie des Oscillariées (1892)"),
        Species(
            id: "gloeocapsa", title: "Jelly-coat cyanobacterium", icon: "🧿",
            plate: PlateTitle("Gloeocapsa sanguinea", "Microcystaceae", "Cyanobacterium · film on bark and rock", "cells 3–6 µm"),
            shell: "Soft · layer upon layer of jelly",
            fact: "After each division Gloeocapsa's cells stay wrapped in the old jelly coats, nested like Russian dolls. It forms dark films on bark and stone, and in strong sun its sheaths turn red, like a sunscreen.",
            body: .redCyst, look: Look(tint: RGB(0.88, 0.62, 0.55), accent: RGB(0.30, 0.52, 0.46), count: 4),
            anatomyLabels: ["Thick, glassy cyst wall": "Layered jelly sheaths, red in strong sun",
                            "Red astaxanthin – a sunscreen pigment": "Blue-green cells – no nucleus, no chloroplasts",
                            "Cells stay together in a packet": "Daughter cells stay inside the old jelly"],
            behaviour: .glider(pace: 2), radius: 24,
            abundance: Abundance([.stems: 3, .branches: 3, .treetops: 2, .ground: 2, .air: 1]),
            source: "Nägeli, Gattungen einzelliger Algen (1849)"),
        Species(
            id: "desmococcus", title: "Bark-green alga", icon: "🟩",
            plate: PlateTitle("Desmococcus olivaceus", "Prasiolaceae", "Green alga · film on bark and leaves", "cells 5–10 µm"),
            shell: "Soft · thick walls that survive drying out",
            fact: "The green powder on the damp side of tree trunks is mostly this tiny alga, once called Pleurococcus. Its cells stick together in packets of two to four and can dry out completely between showers, then carry on as soon as it rains.",
            body: .redCyst, look: Look(tint: RGB(0.80, 0.88, 0.70), accent: RGB(0.34, 0.58, 0.22), count: 4),
            anatomyLabels: ["Thick, glassy cyst wall": "Thick wall – survives drying out on bark",
                            "Red astaxanthin – a sunscreen pigment": "Chloroplast – green all year round",
                            "Cells stay together in a packet": "Cells stay together in packets of four"],
            behaviour: .glider(pace: 2), radius: 26,
            abundance: Abundance([.stems: 6, .branches: 6, .treetops: 4, .ground: 1, .air: 1]),
            source: "Cooke, British Fresh-water Algae (1882–84)"),
        Species(
            id: "trentepohlia", title: "Orange bark alga", icon: "🟠",
            plate: PlateTitle("Trentepohlia umbrina", "Trentepohliaceae", "Green alga · orange crust on bark", "cells 10–20 µm"),
            shell: "Soft · thick-walled cells full of orange oil",
            fact: "A green alga that isn't green: its cells are packed with orange oil (carotenoids) that shields them from strong light. It paints tree bark and old stones rusty orange, and one kind smells of violets when it gets wet.",
            body: .branchedFilament, behaviour: .glider(pace: 0), radius: 70,
            abundance: Abundance([.stems: 4, .branches: 4, .treetops: 2, .air: 1]),
            source: "Cooke, British Fresh-water Algae (1882–84)"),
        Species(
            id: "klebsormidium", title: "Hardy thread alga", icon: "🧵",
            plate: PlateTitle("Klebsormidium flaccidum", "Klebsormidiaceae", "Green alga · filament", "cells 5–8 µm wide"),
            shell: "Soft · thin cellulose walls",
            fact: "Its unbranched green threads survive frost, drought and acid soil, so it is one of the first algae to grow on bare soil, bark and leaves. Algae like it are close relatives of the first land plants.",
            body: .trichome,
            look: Look(tint: RGB(0.78, 0.88, 0.70), accent: RGB(0.30, 0.58, 0.22), count: 14, elongation: 1.6, depth: 0.3),
            behaviour: .glider(pace: 1), radius: 80,
            abundance: Abundance([.ground: 4, .topsoil: 3, .stems: 2, .branches: 2, .treetops: 1, .air: 1]),
            source: "West, A Treatise on the British Freshwater Algae (1904)"),
    ]
}

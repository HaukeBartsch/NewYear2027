# Microbe Dive: a data-driven species catalogue

## Why

Every organism in the Microbe Dive is a hard-coded enum case (`MicrobeDiscovery`
and `ParticleKind`). Its name, facts, size, abundance, behaviour, drawing, album
plate, anatomy labels and journal icon are spread over about 15 `switch`
statements in `MicrobeWorld`, `MicrobeDiveView`, `PlateLayout`, `FieldAlbum`
and `FieldAlbumView`. Adding one organism means touching all of them.

The goal is to make adding an organism mostly a matter of adding **one catalogue
entry**, and to grow the dive from 29 to roughly 60–100 hand-picked freshwater
and soil genera.

## Design

An organism is split into three parts:

| Part | What it is | Where |
|---|---|---|
| `Species` | Data: id, common and scientific name, family, group, size, facts, shell, journal icon, base radius, abundance per woodland layer, body plan, behaviour, diet | `Microbe/Species.swift` (types), `Microbe/SpeciesCatalog.swift` (entries) |
| `BodyPlan` | How it is **drawn**: the drawing routine, plate bounds, anatomy labels, motion study, idle motion on the album page, how meals show | `MicrobeDiveView`, `PlateLayout` (switch on body plan) |
| `Behaviour` | How it **lives**: glider, ambush predator, creeping hunter, roaming grazer, stalked filter feeder, poison binder, litter feeder, phage, spore, food grain – each with parameters (pace, gait, defence…) | `MicrobeWorld` (switch on behaviour) |

* `ParticleKind` keeps the non-organism kinds (poison, detritus, nutrient,
  litter, pellet) and the prey (coccus, flagellate, ciliate), and gets one new
  case `organism(Species)` instead of one case per organism.
* `MicrobeDiscovery` is replaced by `Species`. The mycelium and the large amoeba
  are species too (they are not particles, so their behaviour is `.mycelium` /
  `.amoeba` and the world handles them as before).
* `Species` is an immutable, `Sendable` final class, so a particle carries a
  pointer, comparisons are identity checks and the hot simulation loops stay fast.
* Things that were special-cased by name become data:
  * prey keep away from organisms that eat them → `Species.deterrence`
  * diatoms and desmids return when the water is clean → `Species.thrivesInCleanWater`
  * nematodes release nitrogen while digesting → `Species.excretesNitrogen`
  * Vorticella is anchored by its stalk → behaviour `.bellOnStalk`
  * the meals shown inside a cell (oil droplets, starch, food vacuoles) → `BodyPlan.mealStyle`

### Constraints

* **Saved albums keep working.** `Species.id` is the old `MicrobeDiscovery.rawValue`
  (`"diatom"`, `"tardigrade"`…), so `SpecimenSketch.discoveryID` in saved
  `FieldAlbum.json` files and in pages shared over the peer network still resolves.
* **Catalogue order = journal and album order**, the same as the old `allCases`.
* **Step 1 changes no behaviour.** Every number (sizes, paces, menus, abundances,
  ranges) is carried over exactly.

## Phases

### 1. Catalogue and conversion (no visible change) – done
- [x] `Species`, `BodyPlan`, `Behaviour` types; catalogue with the existing 29 entries.
- [x] `ParticleKind.organism(Species)`; simulation switches on behaviour.
- [x] Rendering, plates, anatomy, motion studies switch on body plan.
- [x] Journal, discovery card, album and plate titles read from `Species`.
- [x] Build, and check the dive, gallery and album previews look as before.

Only visible difference: in-game messages now use the species' common name
("A roundworm is nibbling at you" instead of "A nematode is…").

### 2. Parameterised body plans – done
Each species has a `Look` (tint, accent colour, count of ribs/lobes/cells/spines,
extra spines, elongation, pointed ends, depth of lobes/necks/appendages) so
several species can share a drawing routine and still look different – e.g.
*Navicula* vs *Pinnularia*, *Centropyxis* vs *Arcella*, *Lepadella* vs *Keratella*.
The table in `Species.swift` lists what each field means per body plan; the
"Species looks" preview in `MicrobeDiveView.swift` shows examples. Species can
also reword or drop a body plan's anatomy labels (`anatomyLabels`) and credit
the plate their drawing follows (`source`, shown on the album page).

Still drawn as they are (no `Look` yet): viruses, spores, pollen, iron bacteria,
tardigrade, copepod, water mite and the four soil mesofauna.

### 3. Prey as species
Make the free-swimming prey (bacteria, flagellates, ciliates) catalogue entries
with a `prey` role (swim speed, flocking, swim style: run-and-tumble, helical,
spiralling). This is where most of the visible variety is: *Euglena*, *Peranema*,
*Colpoda*, *Stylonychia*, *Coleps*, *Spirostomum*, spirilla, rods…

### 4. More organisms, in batches by body plan
About 60–100 genera that a naturalist would really find in woodland water films,
moss and soil. Candidates:

| Body plan | Candidates |
|---|---|
| Pennate diatom | *Navicula*, *Nitzschia*, *Surirella*, *Cymbella*, *Gomphonema* |
| Centric / chain diatom | *Aulacoseira*, *Stephanodiscus* |
| Desmid | *Closterium*, *Cosmarium*, *Staurastrum*, *Euastrum* |
| Test amoebae | *Centropyxis*, *Nebela*, *Trinema*, *Assulina*, *Hyalosphenia* |
| Ciliates | *Stentor*, *Colpoda*, *Euplotes*, *Coleps*, *Spirostomum*, *Lacrymaria* |
| Flagellates | *Euglena*, *Phacus*, *Peranema*, *Trachelomonas*, *Volvox* (colony) |
| Rotifers | *Philodina* (bdelloid, can dry up like a tardigrade), *Lecane*, *Lepadella* |
| Others | *Actinosphaerium*, gastrotrichs (*Chaetonotus*), enchytraeid worms, ostracods, soil mites (*Nothrus*, *Damaeus*), *Sminthurus* springtails |

**Batch 1 – cyanobacteria and algae of bark and leaves (done):** *Nostoc commune*
(fixes nitrogen), *Oscillatoria limosa*, *Gloeocapsa sanguinea*, *Desmococcus
olivaceus*, *Trentepohlia umbrina*, *Klebsormidium flaccidum*. New body plans:
`trichome`, `beadedFilament`, `branchedFilament` (`AlgaeDrawings.swift`). Each
entry lives mainly in its own woodland layers (bark algae on stems and branches).
Drawn after Gomont (1892), Bornet & Flahault (1886–88), Nägeli (1849), Cooke
(1882–84) and West (1904).

**Sources** – visuals from public-domain plates: Leidy, *Fresh-water Rhizopods
of North America* (1879); Ehrenberg, *Die Infusionsthierchen* (1838); Haeckel,
*Kunstformen der Natur* (1904), via the Biodiversity Heritage Library and
Wikimedia Commons. Sizes and speeds from BioNumbers and EOL TraitBank; facts
written in our own words. Each entry records its source plate.

### 5. Scaling the game
* **Per-dive selection – done:** each dive spawns all hand-drawn species plus a
  weighted sample of `MicrobeWorld.speciesPerDive` (14) data species that live in
  the dive's woodland layer (`MicrobeWorld.diveSelection`), so the frame rate
  stays up and each dive feels different.
* **Rarity – done:** `Species.rarity` (common 1, uncommon 0.4, rare 0.12,
  very rare 0.03) weights the per-dive sample.
* **Journal and album by group – done:** `SpeciesGroup` (`Microbe/SpeciesGroup.swift`)
  sorts each species into one of nine broad groups by keywords in its plate's
  group line. The dive's journal shows one chip per group with found/total;
  tapping a chip (or finding a new species) opens that group's icons. Album
  pages are ordered by group, then by when they were found, and a Contents
  menu jumps to each group. New sheets must use a group line the keywords
  recognise, or the species lands in "Others".

### 6. Toward ~3000 species: composite anatomy from data – started
Hand-written drawing routines do not scale to thousands of species. Species
described as data use a new body plan, `.composite(Anatomy)`, assembled from
the same kinds of parts the hand-drawn organisms use, drawn in the same style.

**Anatomy** (`Microbe/Anatomy.swift`, drawn by `Microbe/CompositeDrawings.swift`):
* **Body** – a spine from tail (−1) to head (+1) with a width `profile` (half
  widths at evenly spaced stations, interpolated), `ends` bluntness (the ends are
  rounded off inside the body with a fitted circle), `bend`, `segments`,
  `tint`/`accent`, and a `texture` (striae, ribs with twist, grains, plates, dots).
* **Appendages** attached at a position along the body, on the left, right, both
  sides or the axial ends: flagellum, cilia, cirri, spine, leg, antenna, corona,
  toes, pseudopods, filopodia, tentacle, bristles. Each has count, length, angle,
  joints, and a `beat` frequency and `sweep` so it moves.
* **Organelles** in body coordinates (along, across), clipped to the body:
  nucleus, macronucleus, beaded macronucleus, contractile vacuole, food vacuoles,
  chloroplasts, ribbon chloroplast, pyrenoids, eyespot, mitochondria, granules,
  crystals, gut, mastax, eyes, eggs, oil, colonies. `drift` lets them circulate.
* **Motion** – `undulation` (a wave running head to tail, for worms and
  flagellates that bend), `metaboly` (a bulge travelling along the body, as in
  *Euglena*), periodic `contraction` (*Stentor*, *Spirostomum*), `rocking`.
* Every part can carry a `label`; the album plate's anatomy labels and motion
  study are built from them.

**Data pipeline:**
1. `python3 -I Tools/fetch_reference_images.py /tmp/microbe-refs Euglena "Lacrymaria=Lacrymaria olor ciliate" …`
   finds a freely licensed photo or plate (PD, CC0, CC BY, CC BY-SA only) per
   taxon and downloads a thumbnail: first from the taxon's Wikimedia Commons
   category, then from photos on GBIF observation records (exact name matches;
   specimen records are skipped because their photos are mostly slide labels),
   then by Commons full-text search unless `--no-search` is given. The thumbnails are only
   looked at to read off the body shape; they are not shipped.
2. Describe the species in a sheet in `Tools/species/*.json` (names, size, fact
   in our own words, abundance per layer, rarity, behaviour, anatomy, reference
   with page, licence and author).
3. `python3 -I Tools/build_species_data.py` checks the sheets (required fields,
   ids not taken by hand-drawn species, known layers/behaviours/parts, free
   licence with an author) and writes `Microbe/SpeciesData.json`, which the app
   loads at start-up and appends to the hand-drawn catalogue. The album credits
   "Drawn after a photograph by *author* (*licence*)".
4. Check the "Species from data" preview in `CompositeDrawings.swift` and the
   "Newest plates" preview in `FieldAlbumView.swift`.

**Batch 2 – protists and small animals (done, 14):** *Euglena*, *Phacus*,
*Peranema*, *Closterium*, *Cosmarium*, *Stentor*, *Spirostomum*, *Euplotes*,
*Coleps*, *Colpoda*, *Philodina*, an ostracod, *Enchytraeus* and *Volvox*.
Plates are at genus level ("*Euglena* sp."). No suitable free image was found
yet for *Lecane*, *Chaetonotus* and *Aeolosoma*; *Lacrymaria* needs the search
override (the plain name matches a mushroom).

**Batch 3 – testate amoebae, diatoms and small animals (done, 15):** *Centropyxis*,
*Nebela*, *Trinema*, *Hyalosphenia papilio*; *Navicula*, *Nitzschia*, *Surirella*,
*Cymbella*, *Gomphonema*, *Hantzschia amphioxys*; the rotifers *Lecane*, *Rotaria*
and *Adineta*; the gastrotrich *Chaetonotus*; the worm *Aeolosoma*
(`Tools/species/02-testate-amoebae-diatoms-rotifers.json`). The image tool now
looks in the taxon's Commons category first, because full-text search is often
"too busy". Still without a usable free image: *Lepadella* (the match showed
only moss), *Cyphoderia*, *Assulina* and *Lacrymaria* (its category is the
mushroom genus).

**Batch 4 – ciliates, flagellates, mites and springtails (done, 15):** *Stylonychia*,
*Blepharisma*, *Litonotus*, *Frontonia*, *Halteria*, *Chilodonella*, *Didinium*;
*Trachelomonas*, *Chlamydomonas*, *Bodo*
(`Tools/species/03-ciliates-and-flagellates.json`); the mites *Nothrus* and
*Pergamasus* and the springtails *Entomobrya*, *Hypogastrura* and *Sminthurus*
(`Tools/species/04-mites-and-springtails.json`). Rejected matches: *Paramecium*
(a lab photo, a graph), *Didinium* by plain search (marine ciliates),
*Plectus* (embryos), *Aphelenchoides* (plant damage), *Isotoma* (a plant of the
same name); no free image yet for *Dorylaimus* or *Mononchus*, so soil nematodes
are still missing. Side appendages now stand square to the outline rather than
the axis, so bristles radiate from round bodies.

**Batch 5 – air, treetops, roots and deep soil (done, 11):** the air alga
*Stichococcus*; *Trichoderma* spores; *Streptomyces* spore chains; *Bacillus
subtilis*; *Pseudomonas fluorescens*; the archaeon *Nitrososphaera*; the vampire
amoeba *Vampyrella*; the ring nematode *Mesocriconema* (the first data
nematode); *Campodea* (Diplura); *Scutigerella* (Symphyla); and *Asarum*
pollen (`Tools/species/05-air-canopy-roots-deep-soil.json`). Data species can
now be spores (`"kind": "spore"` – they germinate into mycelium in good water)
or food grains (`"kind": "food"`); these are not part of the per-dive sample
but spawn by their abundance. Food grains are now topped up to 4/5 of their
abundance in the dive's layer (the birch pollen keeps its 12 per patch).
*Adineta*, *Entomobrya* and *Chlamydomonas* were also given a home in the
treetops. Data species per layer: air 4, treetops 6, branches 7, stems 18,
ground 47, topsoil 43, roots 15, deep soil 6.

**Batch 6 – nematodes, ciliates, desmids and golden algae (done, 16):** the
dorylaim nematode *Laimydorus*; the ciliates *Lacrymaria olor*, *Dileptus*,
*Loxodes striatus*, *Colpidium colpoda*, *Oxytricha* and *Paramecium bursaria*;
the desmids *Staurastrum*, *Euastrum* and *Pleurotaenium*; the flagellates
*Cryptomonas* and *Peridinium*; the golden algae *Dinobryon* and *Synura*; the
springtail *Onychiurus* and the mite *Eupodes*
(`Tools/species/06-nematodes-ciliates-desmids-golden-algae.json`). The image
tool has a `--no-search` option that only looks in Commons categories: when
the full-text search is busy, each lookup otherwise waits minutes for it.
Rejected: *Rhabditis* (a graph), *Tomocerus* (head only), *Tyrophagus* (leg
sketches), *Milnesium* (a range map); no category images for *Mononchus*,
*Cephalobus*, *Euchlanis*, *Habrotrocha*, *Neanura*. Data species per layer:
air 4, treetops 6, branches 9, stems 28, ground 61, topsoil 52, roots 18,
deep soil 9.

**Water-bear level of detail (done):** the anatomy gained the parts that make
the hand-drawn water bear look alive, so data animals can use them too:
`cuticle` (a glassy skin over a coloured body cavity with a shaded rim; the
`tint` becomes the cavity colour), `storageCells` (bubbly fat or storage cells
packed into the cavity), `claws` on legs and the new stubby `lobe` leg, and
`motion.peristalsis` (bulges running head to tail as the body crawls).
Applied to the mites, springtails, rotifers, nematodes, *Chaetonotus*, the
potworm, *Aeolosoma*, *Campodea* and *Scutigerella*; two new data water bears
use all of them: the hunter *Milnesium tardigradum* and the bark-dwelling
*Ramazzottius* (73 data species). All of it is drawn directly, without
offscreen layers, to keep the GPU cost down. Preview: "Detailed animals from
data" in `CompositeDrawings.swift`.

**Batch 7 – moss, bark, amoebae and deep soil (done, 15):** the rotifers
*Euchlanis*, *Habrotrocha*, *Lepadella* and *Macrotrachela*; the armoured
water bear *Echiniscus*; the bark mites *Carabodes* and *Scheloribates*; the
pincer-tailed dipluran *Japyx*; the amoebae *Thecamoeba*, *Acanthamoeba* and
the social amoeba *Dictyostelium*; the testate amoeba *Cyphoderia*; the ciliate
*Tetrahymena*; the stalked bacterium *Caulobacter*; and *Mucor* spores
(`Tools/species/07-moss-bark-amoebae-and-deep-soil.json`). Six of the images
came from GBIF observations. Several toes at one end now sit together on the
foot instead of fanning out round the end. Rejected: *Apatococcus*,
*Epicoccum* (macro photos), *Xenylla*, *Chlorella*, *Arthrobacter* (figures of
details or other subjects), *Aspergillus* (a culture dish), *Nitrospira*,
*Rhizobium*, *Naegleria*, *Frankia*, *Mortierella*. Data species per layer:
air 6, treetops 11, branches 16, stems 38, ground 74, topsoil 60, roots 22,
deep soil 11.

**Batch 8 – suctorians, pseudoscorpions, colonies and suns (done, 23):** the
stalked suctorian *Podophrya*; the ciliates *Aspidisca* and *Pleuronema*; the
green colonies *Gonium*, *Scenedesmus* and *Pediastrum*; the desmid *Netrium*;
the diatoms *Eunotia* and *Meridion*; the testate amoeba *Quadrulella*; the sun
animalcules *Acanthocystis* and *Clathrulina*; the gastrotrich *Lepidodermella*;
the worm *Chaetogaster*; the mites *Galumna*, *Bdella* and *Uropoda*; the
pseudoscorpions *Chthonius* and *Neobisium*; the springtails *Lepidocyrtus* and
*Dicyrtomina*; the water flea *Chydorus*; and *Spirillum*
(`Tools/species/08-suctorians-pseudoscorpions-colonies-and-suns.json`).
Stalks are long tentacles at the rear; pseudoscorpion pedipalps are wide
clawed front legs. Rejected: *Orchesella* (wrong subject, no author),
*Fusarium*, *Puccinia*, *Pandorina* (image of another organism); *Tokophrya*
and *Tabellaria* had no usable image. Data species per layer: air 6,
treetops 12, branches 21, stems 51, ground 97, topsoil 70, roots 23,
deep soil 12.

**Batch 9 – coils, discs, spicules and moss shells (done, 12):** prompted by a
plate of microfossils, the woodland relatives of its forms: the coiled testate
amoeba *Lesquereusia*; the litter snails *Punctum*, *Acanthinula* and
*Carychium*; the diatoms *Stephanodiscus*, *Aulacoseira* and *Diatoma*; the
heliozoan *Raphidiophrys*; the moss amoebae *Heleopera* and *Placocista*; the
spiral cyanobacterium *Arthrospira*; and the gemmule of the freshwater sponge
*Ephydatia* (`Tools/species/09-coils-discs-spicules-and-moss-shells.json`).
Two new textures: `radial` (rays with a central and a marginal ring) and
`spiral` (a logarithmic coil crossed by chamber walls), both placed with `at`
and `size`. Molluscs and sponges now sort under small animals. Rejected:
*Spongilla* (macro photo); no usable image for *Spirulina*, *Orthoseira*,
*Terpsinoë*, *Assulina*, *Trigonopyxis*, *Paraquadrula*, *Pontigulasia*,
*Cucurbitella*. Left out as marine: chambered foraminifera, radiolarians,
triradiate spicules. Data species per layer: air 6, treetops 12,
branches 21, stems 57, ground 109, topsoil 73, roots 24, deep soil 12.

The dive's water film now also holds **microbial mats** (`MicrobialMat`):
layered green / purple / dark patches with gliding cyanobacteria and oxygen
bubbles, slowing the cell but feeding it.

**Batch 10 – bark insects, trap fungi, flatworms and sulfur bacteria (done,
18):** the purple sulfur bacterium *Chromatium* (it belongs in the mats'
purple layer); the fungi *Cladosporium* (air spores), *Pilobolus* and the
nematode-trapping *Arthrobotrys*; the collar flagellate *Codosiga*, the
bouquet flagellate *Anthophysa* and the colonial bell ciliate *Epistylis*; the
flatworms *Mesostoma* and *Microstomum*; the lichen alga *Trebouxia*; the mites
*Camisia*, *Tectocepheus*, *Oppiella*, *Rhagidia* and *Trombidium*; and the
insects barklouse, booklouse (*Liposcelis*) and thrips
(`Tools/species/10-bark-insects-trap-fungi-flatworms-and-sulfur-bacteria.json`).
Aimed at the thin layers: air, treetops, branches, roots and deep soil.
Rejected: *Beggiatoa*, *Phormidium* (landscape photos of mats and springs),
*Macrobiotus*, *Meloidogyne* (cuticle details), *Glomus* (diagram),
*Alternaria* (leaf lesions), *Pratylenchus* (root damage), *Plectus*
(embryos), *Azotobacter* (culture dish), *Hypsibius* (collage), *Cunaxa* (a
map), *Coccomyxa*; no usable image for *Thiospirillum*, *Stenostomum*,
*Catenula*, *Steinernema*, *Panagrolaimus*, *Thiothrix*, *Lamprocystis*,
*Carchesium*, *Spathidium*, *Protaphorura*, pine, birch and hazel pollen,
horsetail spores. (Its *Cladosporium* entry was later dropped: the
hand-drawn catalogue already has it.)

**Batch 11 – filaments, colonies, tube rotifers and moss copepods (done,
21):** the ciliates *Urocentrum*, *Nassula* and *Zoothamnium*; the flagellates
*Chilomonas* and *Entosiphon*; the dinoflagellate *Ceratium*; the thread algae
*Spirogyra*, *Zygnema*, *Oedogonium*, *Ulothrix* and *Vaucheria*; the green
colonies *Coelastrum*, *Ankistrodesmus* and *Botryococcus*; the rotifers
*Brachionus*, *Collotheca*, *Floscularia* and *Cephalodella*; the copepod
*Canthocamptus*; and the mites *Veigaia* and *Anystis*
(`Tools/species/11-filaments-colonies-tube-rotifers-and-moss-copepods.json`).
Ribs with an `accent` colour now draw as pigment bands (Spirogyra's spiral
chloroplast). *Bryocamptus* was dropped as a duplicate of the hand-drawn
copepod. Rejected: *Paramecium caudatum* (a graph), *Bursaria* (another
organism), *Folsomia* (gut contents), *Isotoma* and *Hermannia* (plants of
the same name), *Alona*, *Tydeus* (unrelated pictures), *Damaeus* (detail),
*Erythraeus*; nothing usable for *Acineta*, *Neanura*, chironomid larvae.
Data species per layer: air 8, treetops 17, branches 28, stems 69,
ground 140, topsoil 87, roots 29, deep soil 16.

**Iconic species still missing** (checked against the whole catalogue of 196):
*Paramecium caudatum*, *Hydra*, *Daphnia*, *Cyclops*, a planarian
(*Dugesia*), the slime mould *Physarum*, baker's yeast (*Saccharomyces*),
*Anabaena* (heterocysts), *Myxococcus* (fruiting bodies), *Rhizobium*,
*Chlorella*, *Aspergillus*, and arbuscular mycorrhizal fungi (*Glomus*).

**Batch 12 – iconic microbes (done, 12):** *Paramecium caudatum*, the green
*Hydra*, *Daphnia*, *Cyclops*, the planarian *Dugesia*, the slime mould
*Physarum*, budding yeast, *Anabaena* (heterocysts), *Microcystis*,
*Chlorella*, *Aspergillus* and the mycorrhizal fungus *Rhizophagus*
(`Tools/species/12-iconic-microbes.json`). The image tool gained
`--gbif-first`, for taxa whose Commons category starts with a chart or a lab
photo. Cnidaria now sort under small animals. Still without a usable image:
*Myxococcus*, *Rhizobium*, *E. coli*.

**Batch 13 – ciliates (done, 17):** *Amphileptus*, the anaerobic *Caenomorpha*,
*Cinetochilum*, the green *Climacostomum*, the freshwater tintinnid
*Codonella*, *Condylostoma*, the loricate bells *Cothurnia* and *Vaginicola*,
*Cyclidium*, the soil hypotrichs *Gonostomum*, *Holosticha* and *Uroleptus*,
the worm-like *Homalozoon*, the colonies *Opercularia* and *Ophrydium*,
*Prorodon* and *Trithigmostoma*
(`Tools/species/13-ciliates-bells-vases-and-soil-walkers.json`). Rejected:
*Glaucoma* (the image shows people); *Mesodinium* and *Strombidium* figures are marine.

**Batch 14 – flagellates, colonies and amoebae (done, 18):** the colourless
euglenoids *Astasia* and *Polytoma*, the hitchhiking *Colacium*, the spindle
*Lepocinclis*, the naked dinoflagellate *Gymnodinium*, scaly *Mallomonas*, the
red cryptomonad *Rhodomonas*, the collar cells *Monosiga* and *Salpingoeca*,
the colonies *Eudorina* and *Pandorina*, the giant amoebae *Chaos* and
*Pelomyxa*, *Mayorella*, the fungus relative *Nuclearia*, the scaled
*Pinaciophora* and the shelled *Cryptodifflugia* and *Netzelia*
(`Tools/species/14-flagellates-colonies-and-amoebae.json`). Rejected:
*Cercomonas* (busy encyclopaedia plate), *Naegleria* (tissue slide),
*Vahlkampfia* (unidentified amoeba), and *Pleodorina* (same chart as *Eudorina*).

**Batch 15 – diatoms and desmids (done, 26):**
- Diatoms: *Achnanthidium*, the star *Asterionella*, *Caloneis*, the limpet
  *Cocconeis*, *Cymatopleura*, "rock snot" *Didymosphenia*, the
  nitrogen-fixing *Epithemia* and *Rhopalodia*, the ribbon *Fragilaria*,
  *Gyrosigma*, *Hannaea*, the soil diatom *Luticola*, *Rhoicosphenia*,
  *Stauroneis* and the zigzag *Tabellaria*.
- Desmids and relatives: *Actinotaenium*, the chains *Desmidium*,
  *Hyalotheca* and *Spondylosium*, the rods *Docidium*, *Gonatozygon* and
  *Triploceras*, *Penium*, *Tetmemorus*, the antelope *Xanthidium*, and the
  light-turning filament *Mougeotia*.

The sheet (`Tools/species/15-diatoms-and-desmids.json`) is generated from
helper templates. Rejected: *Bambusina* (dark, cluttered image); *Closterium
lunula* and *Cyclotella meneghiniana* duplicate existing species.

**Batch 16 – rotifers, hairybacks and nematodes (done, 19):**
- Rotifers: *Asplanchna*, *Colurella*, *Filinia*, *Hexarthra*,
  *Kellicottia*, *Monommata*, *Mytilina*, *Notommata*, *Polyarthra*,
  *Ptygura*, *Squatinella*, *Synchaeta* and *Trichocerca*.
- Gastrotrichs: *Heterolepidoderma*, *Ichthydium*, *Aspidiophorus* and
  *Polymerurus*.
- Nematodes: *Pristionchus* and the dagger nematode *Xiphinema*.

Sheet: `Tools/species/16-rotifers-hairybacks-and-nematodes.json`. Reminder:
`profile[0]` is the tail end. Nematode images are scarce on Commons and GBIF;
the candidates were embryos, plant symptoms or cuticle patterns
(*Aphelenchoides*, *Meloidogyne*, *Plectus*, *Pratylenchus*, *Ditylenchus*).

**Batch 17 – mites (done, 18):**
- Beetle mites: *Achipteria*, *Belba*, *Ceratozetes*, *Eremaeus*, the box
  mite *Euphthiracarus*, the aquatic *Hydrozetes*, *Hypochthonius*,
  *Liacarus*, *Oribatula*, the all-female *Platynothrus* and the mud-coated
  *Xenillus*.
- Other mites: the flour mite *Acarus siro*, the velvet mite
  *Allothrombium*, the clover mite *Bryobia*, the jumping *Nanorchestes*,
  the mammal-riding *Pygmephorus*, the deep-soil hunter *Rhodacarus* and
  *Tarsonemus*.

Sheet: `Tools/species/17-beetle-mites-hunters-and-hitchhikers.json`.
Rejected images: map, mythology and park photos for *Cunaxa*, *Tydeus* and
*Tetranychus*; a plant of the same name for *Hermannia*; setae close-ups for
*Damaeus* and *Macrocheles*; a wrong genus for *Erythraeus*; a leg-detail
plate for *Tyrophagus*.

**Batch 18 – springtails and tiny insects (done, 15):**
- Springtails: *Allacma*, *Anurida*, the snow flea *Ceratophysella*,
  *Dicyrtoma*, the predatory *Friesea*, *Isotoma viridis*, *Megalothorax*,
  *Mesaphorura*, *Podura aquatica*, the long-horned *Pogonognathellus*,
  *Pseudosinella* and *Sminthurides*.
- Tiny insects: the featherwing beetle *Acrotrichis*, fairyflies
  (Mymaridae) and egg wasps (Trichogrammatidae).

Sheet: `Tools/species/18-springtails-and-tiny-insects.json`. Rejected:
- Diagrams: *Heteromurus*, *Xenylla*, Pselaphinae.
- Mislabelled files: *Isotomurus* (shows *Isotoma anglicana*), *Orchesella*
  (shows *Onychiurus* on birch).
- A head close-up: *Tomocerus*.

**Batch 19 – moulds, spores and blue-greens (done, 14):**
- Air-borne spores: *Alternaria*, *Ulocladium*, *Torula*, powdery mildew
  (*Erysiphe*) and corn smut (*Ustilago*).
- Stalked moulds: grey mould (*Botrytis*), *Rhizopus*, *Cunninghamella*,
  *Mortierella* and *Syncephalastrum*.
- The water mould *Pythium*.
- Cyanobacteria: *Chroococcus*, *Merismopedia* and *Microcoleus*.

Sheet: `Tools/species/19-moulds-spores-and-blue-greens.json`. Still without
a usable free image: pollen of pine, hazel, alder, oak, grass, ragweed and
mugwort, and *Lycopodium* and *Equisetum* spores. Also unusable:
*Sporobolomyces*, *Micrococcus*, *Staphylococcus* and *Deinococcus* (only
charts and culture plates), *Epicoccum*, *Fusarium*, *Puccinia*, *Tilletia*,
*Plasmopara* and *Peronospora* (only plant symptoms), and *Candida* and
*Rhodotorula* (only lab equipment).

**Batch 20 – bark, galls and treetop life (done, 11):**
- Water bears: *Hypsibius* and *Bryodelphax*.
- The bdelloid rotifer *Dissotrocha* and the moss amoeba *Phryganella*.
- Bark algae and lichens: the bark alga *Apatococcus*, the dust lichen
  *Lepraria* and the bird-perch alga *Prasiola*.
- Leaf and bark animals: gall mites (*Aceria*), predatory phytoseiid mites,
  aphids and armoured scale insects.

Sheet: `Tools/species/20-bark-galls-and-treetop-life.json`. The image tool
now skips a taxon whose image host cannot be reached, instead of aborting
the whole run.

Rejected:
- Photos showing the plant rather than the organism: *Psylla*, *Coccomyxa*
  (a lichen photo).
- A culture dish: *Aureobasidium*.
- Already in the catalogue: *Paramecium bursaria*.

No usable image for *Paramacrobiotus*, *Minibiotus*, *Pseudechiniscus*,
*Diphascon*, *Mniobia*, *Assulina*, *Corythion*, *Plagiopyxis*,
*Leptopharynx* or *Grossglockneria*.

**Batch 21 – roots, nodules and deep soil (done, 11):**
- Bacteria: the sulfur thread *Beggiatoa*, the soybean-nodule
  *Bradyrhizobium*, the sulfate breather *Desulfovibrio*, the alder-nodule
  *Frankia* and the nitrite oxidiser *Nitrobacter*.
- Archaea: the methane maker *Methanosarcina*.
- Fungi: the giant-spored mycorrhizal *Gigaspora*, and the insect-killing
  *Beauveria*, *Metarhizium* and *Entomophthora*.
- Amoebae: the scaled pancake amoeba *Cochliopodium*.

Sheet: `Tools/species/21-roots-nodules-and-deep-soil.json`.

Left out:
- Centimetre-sized soil animals, too big for the microscope view:
  earthworm, *Geophilus*, *Lithobius*, *Glomeris*, *Polydesmus*.
- Near-duplicates of hand-drawn plates: *Allopauropus*, Protura,
  *Campodea staphylinus*.
- Only culture plates, protein structures, diagrams or symptoms:
  *Azotobacter*, *Clostridium*, *Glomus*, *Leptothrix* (a human PAP smear),
  *Plasmodiophora*, *Spongospora*, *Rhizoctonia*, *Tuber*.
- Only mushroom photos, no microscopic view: *Hebeloma*, *Laccaria*,
  *Pisolithus*.

**Batch 22 – filling the sorting table's empty cells (done, 12):**
Chosen so that every group has species of every rarity, in every layer and
in every size class (checked over the whole catalogue of 369 species).
- Bacteria: the compartmented *Gemmata obscuriglobus* (rare) and the
  chalk-grain giant *Achromatium oxaliferum* (very rare).
- Fungi: the amoeba-trapping *Stylopage hadra* (very rare, large) and the
  light-seeking pin mould *Phycomyces blakesleeanus* (giant).
- Flagellates: the giant *Euglena ehrenbergii* (very rare), the wind-borne
  *Bodo saltans* (air, treetops), *Spumella* of bark water films (branches)
  and *Rhynchomonas nasuta* (deep soil).
- Ciliates: the purse ciliate *Bursaria truncatella* (very rare).
- Small animals: the dwarf rotifer *Trichocerca pusilla* (tiny) and the
  freshwater jellyfish *Craspedacusta sowerbii* (very rare).
- Arthropods: the micro whip scorpion *Eukoenenia* (very rare, deep soil).

All 12 names are exact, accepted matches in the GBIF taxonomy.

Sheet: `Tools/species/22-filling-the-sorting-gaps.json`.

Replaced:
- *Pilobolus crystallinus* by *Phycomyces*: *Pilobolus* is already in the
  catalogue.
- *Ascomorpha ecaudis* by *Trichocerca pusilla*: no freely licensed image.

**Batch 23 – airborne life (done, 14, plus 7 existing species given the air layer):**
The air layer grows from 49 to 70 entries and now has very rare creatures.
- Bacteria: the rain-making *Pseudomonas syringae*, the indestructible
  *Deinococcus radiodurans* (very rare) and the pink leaf bacterium
  *Methylobacterium*.
- Fungal spores: *Epicoccum nigrum*, the canoe spores of *Fusarium*, the black
  yeast *Aureobasidium pullulans* and black stem rust *Puccinia graminis*.
- Pollen: hazel, alder, oak, timothy grass and nettle.
- Aerial plankton: the ballooning money spider *Erigone atra* (very rare) and
  the biting midge *Culicoides* (rare).
- Given the air layer (studies have caught them in the wind): *Colpoda*,
  *Adineta*, *Milnesium*, *Chlorella*, *Nostoc*, *Trentepohlia*,
  *Klebsormidium*.

All 14 names are accepted in GBIF. *Erigone atra*'s reference is Blackwall's
1864 plate of "Neriene longipalpis", a synonym of it.

Sheet: `Tools/species/23-airborne-life.json`.

Replaced:
- *Sporobolomyces roseus* (mirror yeast) by *Aureobasidium pullulans*: no free
  image could be found.
- *Methylobacterium extorquens* by the genus *Methylobacterium*: the only free
  image names just the genus.

Grass pollen uses a general Poaceae grain as its reference; Commons has none of
*Phleum* itself.

**Batch 24 – canopy and deep soil (done, 14):**
Aimed at the thin rows of the sorting table: flagellates, ciliates and shell
amoebae up in the canopy and down by the roots; algae, bacteria and fungi below
ground.
- Flagellates: the half-amoeba *Cercomonas*, the golden hunter *Ochromonas
  danica* (bark moss), the leaf-shaped euglenid *Petalomonas* and the
  deep-soil *Goniomonas*.
- Ciliates: the ribbed moss ciliate *Leptopharynx costatus* and the slime-tube
  ciliate *Cyrtolophosis mucicola*.
- Shell amoebae of bark moss: *Assulina muscorum*, *Corythion dubium*.
- Algae: the soil alga *Bracteacoccus* and the balloon alga *Botrydium
  granulatum*.
- Bacteria: the yellow leaf bacterium *Sphingomonas* and the ammonia-eating
  *Nitrosomonas*.
- Fungi: the orange twig lichen *Xanthoria parietina* and the cyclosporin
  fungus *Tolypocladium inflatum*.

All 14 names are accepted in GBIF.

Sheet: `Tools/species/24-canopy-and-deep-soil.json`.

Notes on references:
- *Goniomonas* uses Kent's 1880 plate of *Cyathomonas*, its old name.
- *Nitrosomonas* is kept at genus level, because the only free micrograph is
  of *N. eutropha*.

Dropped for want of any free image:
- *Pseudoplatyophrya nana*.
- *Xanthonema*: replaced by *Botrydium*.
- *Umbelopsis isabellina*: replaced by *Tolypocladium*.
- *Codosiga botrytis*: already in the catalogue as *Codosiga* sp.

**Batch 25 – life of the deep soil (done, 17, plus 23 existing species given the deep-soil layer):**
Deep soil grows from 66 to 106 species: flagellates from 3 to 12, ciliates from
4 to 12, amoebae from 7 to 12.
- Flagellates: the doubled, oxygen-free *Trepomonas agilis*, the colourless
  *Polytomella* and the three-lived *Tetramitus rostratus*.
- Amoebae: *Mastigamoeba* and *Naegleria gruberi*.
- Ciliates: the anaerobic *Metopus es* and *Plagiopyla nasuta*, with methane
  makers inside them, and the hunter *Spathidium spathula*.
- Bacteria: the electric *Geobacter sulfurreducens*, the drumstick *Clostridium
  acetobutylicum*, the compass bacterium *Magnetospirillum* and the
  wolf-pack *Myxococcus*.
- Truffles: *Tuber aestivum* and *Elaphomyces granulatus*.
- Animals: the potworm *Fridericia ratzeli*, and the groundwater crustaceans
  *Bathynella* (very rare) and *Niphargus aquilex* (very rare).
- Given the deep-soil layer: *Bodo* sp., *Bodo saltans*, *Chilomonas*,
  *Entosiphon*, *Astasia*, *Petalomonas*, *Colpoda*, *Spirostomum*,
  *Cyclidium*, *Gonostomum*, *Chilodonella*, *Trinema*, *Centropyxis*,
  *Thecamoeba*, *Dictyostelium*, *Trichoderma*, *Gigaspora*, *Metarhizium*,
  *Pythium*, the potworm *Enchytraeus*, *Pristionchus*, *Nitrobacter* and
  *Pseudomonas fluorescens*.

All 17 names are accepted in GBIF.

Sheet: `Tools/species/25-life-of-the-deep-soil.json`.

Notes on references:
- *Spathidium* uses Kahl's 1935 plate of its congener *S. furcatum*.
- *Myxococcus* is kept at genus level, because GBIF does not list
  *M. xanthus*.

Dropped:
- *Hexamita* and *Heteromita*: doubtful names in GBIF.
- *Vannella* and *Drepanomonas revoluta*: no free image.
- *Fridericia bulbosa*: replaced by *F. ratzeli*, which has a free photo.

**Batch 26 – famous microbes still missing (done, 21):**
Textbook organisms that were not yet in the catalogue, chosen for fame and for a
real place in the woods.
- Bacteria: *Rhizobium leguminosarum*, *Azotobacter vinelandii*, the
  bacterium-eating *Bdellovibrio bacteriovorus*, *Micrococcus luteus*,
  *Escherichia coli* and the sunscreen cyanobacterium *Scytonema*.
- Virus: tobacco mosaic virus, the first virus discovered.
- Fungi and water moulds: *Phytophthora ramorum* (sudden oak death), the honey
  fungus *Armillaria mellea*, *Neurospora crassa* and the dung fungus
  *Sordaria fimicola*.
- Pollen: spruce and lime.
- Animals: the trunk worm *Stylaria lacustris*, the moss animal *Plumatella
  repens*, the root-knot nematode *Meloidogyne hapla*, the tick *Ixodes
  ricinus* (larva) and the springtail *Orchesella cincta*.
- Protists: the bell-tree ciliate *Carchesium polypinum*, the suctorian
  *Acineta tuberosa* and the giant sun animalcule *Actinosphaerium
  eichhorni*.

*Rhizobium*, *Bdellovibrio* and *E. coli* are marked "doubtful" in GBIF's
backbone, a quirk of its bacterial sources; all three are validly named.
`SpeciesGroup` now counts Bryozoa as small animals.

Sheet: `Tools/species/26-famous-microbes-still-missing.json`.

Dropped:
- Beech pollen: no free micrograph.
- *Mononchus*: no free image.

**Still missing, for later batches:** added in batches 27 and 28, except
the ones dropped there and *Globodera* (potato cyst nematode), which is a
crop pest rather than a woodland animal.

**Batch 27 – well-known fungi, worms and water fleas (done, 24):**
The first half of the list left over from batch 26.
- Fungi and water moulds:
  - the fish water mould *Saprolegnia ferax*
  - *Chaetomium globosum*
  - the black mould *Stachybotrys chartarum*
  - the pink yeast *Rhodotorula mucilaginosa*
  - the chytrids *Rhizophydium* and *Synchytrium taraxaci*
  - the deceiver *Laccaria laccata*
  - the trumpet lichen *Cladonia fimbriata*
- Pollen: dandelion.
- Bacteria and virus:
  - phage lambda
  - *Agrobacterium tumefaciens*
  - *Spirochaeta*
- Worms:
  - the naidids *Nais communis* and *Dero digitata*
  - the sludge worm *Tubifex tubifex*
  - the chain flatworm *Stenostomum leucops*
  - the nematodes *Plectus*, *Rhabditis* and *Dorylaimus stagnalis*
- Arthropods:
  - the springtail *Tomocerus minor*
  - the bloodworm *Chironomus plumosus* (larva)
  - *Culex pipiens* (larva)
  - the water fleas *Bosmina longirostris* and *Simocephalus vetulus*

*Agrobacterium tumefaciens* is marked "doubtful" in GBIF, the same bacterial
quirk as before. *Spirochaeta*, *Plectus* and *Rhabditis* are genus entries.
GBIF's accepted *Spirochaeta* Ehrenberg and *Plectus* Bastian are valid; the
failed exact matches are homonyms.

Sheet: `Tools/species/27-well-known-fungi-worms-and-water-fleas.json`.

Dropped:
- Plantain (*Plantago lanceolata*) pollen: no free micrograph.

**Batch 28 – well-known protists, algae and cyanobacteria (done, 20):**
The second half of the list left over from batch 26.
- Ciliates:
  - the umbrella bell *Campanella umbellaria*
  - the wheel ciliate *Trichodina*
  - the suctorian *Tokophrya quadripartita*
  - *Trachelius ovum*
- Shell amoebae:
  - *Plagiopyxis callida*
  - *Bullinularia indica*
  - *Sphenoderia lenta*
  - the photosynthetic *Paulinella chromatophora*
- Green and red algae:
  - the water net *Hydrodictyon reticulatum*
  - *Tetraspora gelatinosa*
  - blanket weed *Cladophora glomerata*
  - *Draparnaldia mutabilis*
  - *Mucidosphaerium pulchellum*
  - the frogspawn alga *Batrachospermum gelatinosum*
- Cyanobacteria:
  - *Stigonema ocellatum*
  - *Tolypothrix tenuis*
  - *Rivularia biasolettiana*
  - *Gloeotrichia echinulata*
  - *Phormidium*
  - *Cylindrospermum*

Some names changed from the plan:
- *Draparnaldia glomerata* is a synonym, so the entry uses the accepted
  *D. mutabilis*.
- *Dictyosphaerium pulchellum* is now *Mucidosphaerium pulchellum*.
- In GBIF, the genus name *Rivularia* only matches a snail, so the entry is
  a species, *R. biasolettiana*.

The references for *Stigonema*, *Tolypothrix* and *Rivularia* are drawings of
the genus (Pentecost, Freshwater Biological Association).

Sheet: `Tools/species/28-well-known-protists-algae-and-cyanobacteria.json`.

Dropped:
- *Urostyla grandis* and *Tracheleuglypha dentata*: no free image.

**Batch 29 – more flagellates and amoebae (done, 29):**
These were the two smallest protist groups. Flagellates go from 30 to 45 and
amoebae from 40 to 54.
- Green euglenoids:
  - *Euglena viridis*
  - *Lepocinclis acus* and *L. oxyuris*
  - *Phacus longicauda*
  - *Monomorphina pyrum*
  - *Trachelomonas hispida* and *T. volvocina*
- Colourless euglenoids: *Heteronema acus*, *Menoidium pellucidum*,
  *Anisonema acinus*, *Urceolus cyclostomus* and *Ploeotia*.
- Other flagellates: *Paraphysomonas*, *Bicosoeca petiolata* and the
  cryptomonad *Chroomonas*.
- Shell amoebae:
  - *Difflugia corona*
  - *Arcella discoides*
  - *Cyclopyxis eurystoma*
  - *Trigonopyxis arcula*
  - *Nebela* (*Apodera*) *vas*
  - *Microchlamys patella*
  - *Heleopera petricola*
  - the alga-farming *Archerella flavum*
  - *Hyalosphenia elegans*
- Naked and sun amoebae: *Vermamoeba vermiformis* and *Pompholyxophrys
  punicea*.
- Slime moulds of dead wood: *Fuligo septica*, *Stemonitis fusca* and
  *Lycogala epidendrum*, drawn as spores or fruiting bodies.

Sheet: `Tools/species/29-more-flagellates-and-amoebae.json`.

Dropped, because there is no free image:
- *Distigma proteus*
- *Strombomonas verrucosa*
- *Rhabdomonas incurva*
- *Thaumatomonas*
- *Vannella*
- *Saccamoeba limax*
- *Vahlkampfia*: the only image is a generic amoeba
- *Polysphondylium violaceum*
- *Euglypha ciliata*
- *Pontigulasia*

Dropped, because the name is doubtful or missing in GBIF:
- *Hexamita inflata*
- *Katablepharis ovalis*
- *Dinema griseolum*
- *Leptomyxa reticulata*
- *Arachnula impatiens*
- *Heteromita globosa*

**Batch 30 – ponds, moss and bog pools (done, 23):**
A mixed batch, each species with a photo or plate found on GBIF or Commons.
- Ciliates:
  - the green, alga-farming *Stentor polymorphus*
  - *Stentor roeselii*
  - the leaf-blade hunter *Loxophyllum meleagris*
  - *Ophryoglena*
  - *Stichotricha secunda*
  - the hydra louse *Kerona pediculus*
- Rotifers and a nematode:
  - *Testudinella patina*
  - *Platyias quadricornis*
  - the tube-dweller *Limnias ceratophylli*
  - the crown rotifer *Stephanoceros fimbriatus*
  - the colony *Conochilus unicornis*
  - the predatory nematode *Mononchus*
- Crustaceans, a mite and a springtail:
  - the seed shrimp *Cypris pubera*
  - the water fleas *Polyphemus pediculus* and *Scapholeberis mucronata*
  - the water mite *Arrenurus*
  - the springtail *Neanura muscorum*
- Algae:
  - the diatoms *Frustulia rhomboides* and *Amphora ovalis*
  - the desmids *Bambusina borreri* and *Staurodesmus*
  - *Golenkinia radiata*
  - *Micractinium pusillum*

*Bambusina brebissonii* is a synonym, so the entry uses the accepted name
*B. borreri*.

Sheet: `Tools/species/30-ponds-moss-and-bog-pools.json`.

Dropped:
- *Paramacrobiotus richtersi*: its only free image could not be loaded to
  check it.
- *Tintinnidium fluviatile* and *Pseudomicrothorax dubius*: no free image.
- *Enchelys*: not in GBIF.
- *Craticula cuspidata*: its GBIF name is in flux.

**Next steps to ~3000:**
* Batches by group, each a sheet of 50–200 entries: testate amoebae, ciliates,
  flagellates, diatoms, desmids, rotifers, nematodes, mites, springtails.
  Within a genus, species differ only where trait data says so (size, profile,
  spines, colour), so variants stay truthful rather than invented.
* A species list per group from GBIF/checklists of European woodland soil and
  moss, with size ranges from trait databases, to seed the sheets.
* Fact templates per group, with one hand-written sentence per genus.

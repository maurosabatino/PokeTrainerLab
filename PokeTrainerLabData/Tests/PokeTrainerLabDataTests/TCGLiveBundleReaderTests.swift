import CryptoKit
import Foundation
import ImageIO
import PokeTrainerLabDomain
import Testing
@testable import PokeTrainerLabData

struct TCGLiveBundleReaderTests {
    @Test func rejectsInvalidBundle() {
        #expect(throws: TCGLiveBundleError.self) { try TCGLiveBundleReader.decode(Data("UnityFS".utf8)) }
    }

    @Test func decodesBC3SolidRed() throws {
        // Opaque alpha and both colors red. One 4x4 BC3 block.
        let bytes = Data([255, 255, 0, 0, 0, 0, 0, 0, 0, 248, 0, 248, 0, 0, 0, 0])
        let tex = TCGLiveTexture(width: 4, height: 4, format: 12, bytes: bytes)
        let result = try TCGLiveTextureDecoder.rgba(tex)
        #expect(result == Data(Array(repeating: [UInt8(255), 0, 0, 255], count: 16).flatMap { $0 }))
        #expect(throws: TCGLiveBundleError.self) {
            try TCGLiveTextureDecoder.rgba(.init(width: 4, height: 4, format: 12, bytes: Data()))
        }
    }

    /// Optional real CDN sample oracle produced locally by UnityPy.
    /// No game data is committed in this test target.
    @Test func realBundlePixelParity() throws {
        guard let path = ProcessInfo.processInfo.environment["PTL_LIVE_ORACLE"] else { return }
        struct Sample: Decodable {
            let bundle: String
            let textures: [String: String]
            let materials: Int
        }
        let url = URL(fileURLWithPath: path)
        let samples = try JSONDecoder().decode([Sample].self, from: Data(contentsOf: url))
        #expect(!samples.isEmpty)
        for sample in samples {
            let file = url.deletingLastPathComponent().appendingPathComponent(sample.bundle)
            let result = try TCGLiveBundleReader.decode(Data(contentsOf: file))
            #expect(result.materials.count == sample.materials)
            #expect(Set(result.textures.keys) == Set(sample.textures.keys))
            for (name, tex) in result.textures {
                let pixels = try TCGLiveTextureDecoder.rgba(tex)
                let digest = SHA256.hash(data: pixels).map { String(format: "%02x", $0) }.joined()
                #expect(digest == sample.textures[name], "\(sample.bundle) \(name)")
            }
        }
    }

    private func card(finish: String, language: CardLanguage = .italian, archetype: String = "0x4610268d") -> CardSummary {
        let id = finish == "reverse" ? "sv08.5-044_it-IT" : "sv08.5-044_it-IT__" + finish
        return CardSummary(
            id: id,
            identity: .init(
                variantID: id,
                functionalCardID: "munkidori",
                deckLimitID: "decklimit_pokemon_munkidori",
                localizedNameKey: "munkidori",
                archetypeID: archetype
            ),
            name: "Munkidori",
            cardType: .pokemon,
            language: language,
            setCode: "sv08.5",
            collectorNumber: .init(full: "044", numerator: "044", denominator: "", numeric: 44),
            foil: .init(type: finish),
            sourceProvider: .tcgDex,
            images: .init(front: nil)
        )
    }

    @Test func exactPrintingAndMaterialResolution() async throws {
        let poke = try #require(await TCGLiveMaterialArtwork.images(for: card(finish: "reverse+foil-pokeball")))
        let master = try #require(await TCGLiveMaterialArtwork.images(for: card(finish: "reverse+foil-masterball")))
        #expect(poke.opticalProfile == "Rainbow")
        #expect(master.etch != poke.etch)
        #expect(master.front == poke.front)
        let reverse = try #require(await TCGLiveMaterialArtwork.images(for: card(finish: "reverse")))
        let holo = try #require(await TCGLiveMaterialArtwork.images(for: card(finish: "holo")))
        #expect(reverse.opticalProfile == "FlatSilver" && reverse.etch == nil)
        #expect(holo.opticalProfile == "SvHolo" && holo.etch == nil)
        #expect(reverse.front == poke.front && holo.front == poke.front)
        #expect(try TCGLiveMaterialArtwork.request(#require(reverse.foil)).plan.material == "MaterialManifest_ph")
        #expect(try TCGLiveMaterialArtwork.request(#require(holo.foil)).plan.material == "MaterialManifest")
        let request = try TCGLiveMaterialArtwork.request(#require(poke.etch))
        #expect(request.plan.material == "MaterialManifest_sph")
        #expect(request.printing.asset == "sv8-5_it_044")
        #expect(await TCGLiveMaterialArtwork.images(for: card(finish: "reverse+foil-pokeball", language: .japanese)) == nil)
        #expect(await TCGLiveMaterialArtwork.images(for: card(finish: "reverse+foil-pokeball", archetype: "wrong")) == nil)
        #expect(await TCGLiveMaterialArtwork.images(for: card(finish: "holo+stamp-staff")) == nil)
        #expect(throws: TCGLiveBundleError.self) {
            try TCGLiveMaterialArtwork
                .request(#require(URL(string: "ptl-tcgl://sv08.5/sv08.5-044/wrong/sv08.5-044_it-IT__reverse+foil-pokeball/front")))
        }
        #expect(TCGLiveBundleService.matches(effect: "HoloFoil_Rainbow_Amplify_J", expected: "Rainbow"))
        #expect(!TCGLiveBundleService.matches(effect: "HoloFoil_FlatSilver_J", expected: "Rainbow"))
    }

    @Test func anniversaryPhysicalFinishWinsOverGameMaterial() throws {
        let archive = try CatalogArchive.bundled()
        let entry = try #require(archive.liveArtworkEntry(language: "it-IT", code: "30th"))
        let shard = try TCGLiveArtworkShard.decode(from: archive, entry: entry)
        let regular = try #require(shard.entries["30th-001"]?.variants["30th-001_it-IT"])
        #expect(regular.effect == "Rainbow")
        #expect(!regular.foil && !regular.etch)
        let moltres = try #require(shard.entries["30th-130"]?.variants["30th-130_it-IT"])
        #expect(moltres.foil)
        let gengar = try #require(shard.entries["30th-154"]?.variants["30th-154_it-IT"])
        #expect(gengar.foil && gengar.etch)
        let mep = try #require(archive.liveArtworkEntry(language: "it-IT", code: "mep"))
        let promos = try TCGLiveArtworkShard.decode(from: archive, entry: mep)
        let lunatone = try #require(promos.entries["mep-004"])
        #expect(lunatone.variants["mep-004_it-IT"]?.foil == true)
        #expect(lunatone.variants["mep-004_it-IT__holo+stamp-set-logo+stamp-staff"] == nil)
    }

    @Test func renumberedClassicRosterUsesExactMaterial() throws {
        let archive = try CatalogArchive.bundled()
        let entry = try #require(archive.liveArtworkEntry(language: "it-IT", code: "30th-c"))
        let classic = try TCGLiveArtworkShard.decode(from: archive, entry: entry)
        #expect(classic.entries.count == 30)
        #expect(Set(classic.entries.values.map(\.asset)).count == 30)
        #expect(classic.entries["30th-c-001"]?.asset == "me5-5c_it_002")
        #expect(classic.entries["30th-c-014"]?.asset == "me5-5c_it_001")
        #expect(classic.entries["30th-c-019"]?.asset == "me5-5c_it_016")
        #expect(classic.entries["30th-c-020"]?.asset == "me5-5c_it_017")
        #expect(classic.entries.values.allSatisfy {
            $0.variants.values.allSatisfy { $0.effect == "ClassicFoil" && $0.foil && $0.etch }
        })
    }

    /// Opt-in full audit: prove each Classic printing's three textures can
    /// be retrieved and decoded using the same service as the app.
    @Test func realClassicRosterMaterialService() async throws {
        guard ProcessInfo.processInfo.environment["PTL_LIVE_CLASSIC_TEST"] == "1" else { return }
        let archive = try CatalogArchive.bundled()
        let entry = try #require(archive.liveArtworkEntry(language: "it-IT", code: "30th-c"))
        let classic = try TCGLiveArtworkShard.decode(from: archive, entry: entry)
        let service = TCGLiveBundleService()
        for (base, printing) in classic.entries.sorted(by: { $0.key < $1.key }) {
            let id = try #require(printing.variants.keys.first)
            let plan = try #require(printing.variants[id])
            let summary = CardSummary(
                id: id, identity: .init(variantID: id, functionalCardID: base,
                                         deckLimitID: printing.deckLimitID, localizedNameKey: base),
                name: base, cardType: .pokemon, language: .italian, setCode: "30th-c",
                collectorNumber: .init(full: base, numerator: String(base.suffix(3)), denominator: "", numeric: nil),
                foil: .init(type: try #require(plan.finish)), sourceProvider: .tcgDex, images: .init(front: nil)
            )
            let images = try #require(await TCGLiveMaterialArtwork.images(for: summary))
            async let front = service.imageData(for: #require(images.front))
            async let mask = service.imageData(for: #require(images.foil))
            async let etch = service.imageData(for: #require(images.etch))
            let files = try await [(front, 733, 1024), (mask, 367, 512), (etch, 733, 1024)]
            for (png, width, height) in files {
                let source = try #require(CGImageSourceCreateWithData(png as CFData, nil))
                let image = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
                #expect(image.width == width && image.height == height, "\(base)")
            }
        }
        await service.clear()
    }

    @Test func realCDNMaterialService() async throws {
        guard ProcessInfo.processInfo.environment["PTL_LIVE_NETWORK_TEST"] == "1" else { return }
        let service = TCGLiveBundleService()
        let poke = try #require(await TCGLiveMaterialArtwork.images(for: card(finish: "reverse+foil-pokeball")))
        let master = try #require(await TCGLiveMaterialArtwork.images(for: card(finish: "reverse+foil-masterball")))
        let front = try #require(poke.front), white = try #require(poke.foil)
        let pokeEtch = try #require(poke.etch), masterEtch = try #require(master.etch)
        async let frontTask = service.imageData(for: front)
        async let whiteTask = service.imageData(for: white)
        async let pokeTask = service.imageData(for: pokeEtch)
        async let masterTask = service.imageData(for: masterEtch)
        let (frontPNG, whitePNG, pokePNG, masterPNG) = try await (frontTask, whiteTask, pokeTask, masterTask)
        #expect(pokePNG != masterPNG)
        let reverse = try #require(await TCGLiveMaterialArtwork.images(for: card(finish: "reverse")))
        let holo = try #require(await TCGLiveMaterialArtwork.images(for: card(finish: "holo")))
        let reversePNG = try await service.imageData(for: #require(reverse.foil))
        let holoPNG = try await service.imageData(for: #require(holo.foil))
        #expect(reversePNG != holoPNG && reversePNG != whitePNG && holoPNG != whitePNG)
        for png in [reversePNG, holoPNG] {
            let source = try #require(CGImageSourceCreateWithData(png as CFData, nil))
            let image = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
            #expect(image.width == 367 && image.height == 512)
        }
        for (png, width, height) in [(frontPNG, 733, 1024), (whitePNG, 367, 512), (pokePNG, 733, 1024), (masterPNG, 733, 1024)] {
            let source = try #require(CGImageSourceCreateWithData(png as CFData, nil))
            let image = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
            #expect(image.width == width && image.height == height)
        }
        await service.clear()
    }
}

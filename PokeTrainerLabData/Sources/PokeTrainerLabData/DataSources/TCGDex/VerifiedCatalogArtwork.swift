import Foundation
import PokeTrainerLabDomain

/// Exact-printing artwork for missing TCGdex scans. The Japanese artwork
/// is publisher-hosted except the three named RGB prints. Also applied on
/// read, so installed catalogs do not need to be rebuilt.
/// The key is the Japanese product code plus its own printed collector number;
/// there is deliberately no species matching or substitution across languages.
enum VerifiedCatalogArtwork {
    static func frontURL(
        _ upstream: URL?,
        provider: CardSourceProvider?,
        setCode: String,
        collectorNumber: String,
        language: CardLanguage
    ) -> URL? {
        if provider == .tcgDex, language == .appDefault,
           isItalianTotodileWithoutVerifiedArtwork(set: setCode, number: collectorNumber),
           upstream?.host?.lowercased() == "assets.tcgdex.net",
           upstream?.path.hasPrefix("/en/") == true {
            // The synthesized or upstream English picture is not an
            // Italian scan. Keep the slot visible without requesting
            // known-missing URLs or taking a future English image.
            return nil
        }
        guard provider == .tcgDex, language == .japanese else {
            return ClassicCollectionArtwork.frontURL(
                upstream, provider: provider, setCode: setCode,
                collectorNumber: collectorNumber, language: language
            )
        }
        guard upstream == nil else { return upstream }

        let number = collectorNumber.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        let key = Int(number).flatMap { (1...999).contains($0) ? String(format: "%03d", $0) : nil } ?? number
        let code = setCode.uppercased()
        if let filePath = officialDetailArtwork[code]?[key] {
            return URL(string: "https://www.pokemon-card.com\(filePath)")
        }
        switch code {
        case "MF":
            return mf[key].flatMap { URL(string: "https://www.pokemon-card.com/assets/images/card_images/large/MF/\($0)") }
        case "M5":
            return m5[key].flatMap { URL(string: "https://www.pokemon-card.com/ex/m5/assets/images/card/\($0).png") }
        case "M6":
            return m6[key].flatMap { URL(string: "https://www.pokemon-card.com/ex/m6/assets/images/card/\($0).png") }
        case "M6A":
            if key == "151" || key == "152" {
                // Both printings form the illustrated LEGEND on the publisher
                // page. The image pipeline recognizes these exact half markers.
                let composite = "https://www.30th.pokemon-card.com/images/m6a/cards/m6a_151152_49uhte7p.webp"
                return URL(string: "\(composite)#ptl-m6a-\(key)")
            }
            return m6a[key].flatMap { URL(string: "https://www.30th.pokemon-card.com/images/m6a/cards/\($0).webp") }
                ?? japaneseRGBArtwork(for: key)
        default:
            return nil
        }
    }

    // Exact set and collector numbers from the publisher's card detail
    // pages (not inferred from URL patterns). M6a 156 is the page's Mega
    // Gardevoir EX; the TCGdex name omits Mega, but its set/number identifies
    // this printing unambiguously on both official product and detail pages.
    private static let officialDetailArtwork: [String: [String: String]] = [
        "M5": [
            "082": "/assets/images/card_images/large/M5/050302_P_KARIKIRI.jpg",
            "083": "/assets/images/card_images/large/M5/050303_P_GURENARUMA.jpg",
            "084": "/assets/images/card_images/large/M5/050304_P_TOSAKINTO.jpg",
            "085": "/assets/images/card_images/large/M5/050305_P_ASHIRENU.jpg",
            "086": "/assets/images/card_images/large/M5/050306_P_RAIBORUTO.jpg",
            "087": "/assets/images/card_images/large/M5/050307_P_YADORAN.jpg",
            "088": "/assets/images/card_images/large/M5/050308_P_DADARIN.jpg",
            "089": "/assets/images/card_images/large/M5/050309_P_FUOKUSURAI.jpg",
            "090": "/assets/images/card_images/large/M5/050310_P_ZARUDO.jpg",
            "091": "/assets/images/card_images/large/M5/050311_P_TORIDEPUSU.jpg",
            "092": "/assets/images/card_images/large/M5/050312_P_DODEKABASHI.jpg",
            "093": "/assets/images/card_images/large/M5/050313_P_SHIRUVUADEI.jpg",
            "094": "/assets/images/card_images/large/M5/050314_P_RARANTESUEX.jpg",
            "095": "/assets/images/card_images/large/M5/050315_P_HOERUOEX.jpg",
            "096": "/assets/images/card_images/large/M5/050316_P_MZERAORAEX.jpg",
            "097": "/assets/images/card_images/large/M5/050317_P_MSHIXYANDERAEX.jpg",
            "098": "/assets/images/card_images/large/M5/050318_P_RAMUPARUDOEX.jpg",
            "099": "/assets/images/card_images/large/M5/050319_P_MDAKURAIEX.jpg",
            "100": "/assets/images/card_images/large/M5/050320_P_MORUPEKOEX.jpg",
            "101": "/assets/images/card_images/large/M5/050321_P_MDORIXYUUZUEX.jpg",
            "102": "/assets/images/card_images/large/M5/050322_T_AIANDEIFUENDA.jpg",
            "103": "/assets/images/card_images/large/M5/050323_T_ENERUGITSUKEKAE.jpg",
            "104": "/assets/images/card_images/large/M5/050324_T_KURASSHIXYUHANMA.jpg",
            "105": "/assets/images/card_images/large/M5/050325_T_DAKUBERU.jpg",
            "106": "/assets/images/card_images/large/M5/050326_T_GOUKAIBOMU.jpg",
            "107": "/assets/images/card_images/large/M5/050327_T_BUREIBUBANGURU.jpg",
            "108": "/assets/images/card_images/large/M5/050328_T_KASUMINOGENKI.jpg",
            "109": "/assets/images/card_images/large/M5/050329_T_GURAJIONOKESSEN.jpg",
            "110": "/assets/images/card_images/large/M5/050330_T_SABIGUMINOSHITAPPA.jpg",
            "111": "/assets/images/card_images/large/M5/050331_T_MUKU.jpg",
            "112": "/assets/images/card_images/large/M5/050332_P_MZERAORAEX.jpg",
            "114": "/assets/images/card_images/large/M5/050334_P_MDAKURAIEX.jpg",
            "115": "/assets/images/card_images/large/M5/050335_P_MORUPEKOEX.jpg",
            "116": "/assets/images/card_images/large/M5/050336_T_GURAJIONOKESSEN.jpg",
            "118": "/assets/images/card_images/large/M5/050338_P_MDAKURAIEX.jpg",
        ],
        "M6": [
            "077": "/assets/images/card_images/large/M6/050518_P_AMEMOSU.jpg",
            "078": "/assets/images/card_images/large/M6/050519_P_GADEI.jpg",
            "079": "/assets/images/card_images/large/M6/050520_P_BUBAN.jpg",
            "080": "/assets/images/card_images/large/M6/050521_P_KAIOGA.jpg",
            "081": "/assets/images/card_images/large/M6/050522_P_EREKIBURU.jpg",
            "082": "/assets/images/card_images/large/M6/050523_P_BACHINUNI.jpg",
            "083": "/assets/images/card_images/large/M6/050524_P_RABUTOROSU.jpg",
            "084": "/assets/images/card_images/large/M6/050525_P_GURADON.jpg",
            "085": "/assets/images/card_images/large/M6/050526_P_MAIKA.jpg",
            "086": "/assets/images/card_images/large/M6/050527_P_RURIRI.jpg",
            "087": "/assets/images/card_images/large/M6/050528_P_CHIRUTARISU.jpg",
            "088": "/assets/images/card_images/large/M6/050529_P_KAKUREON.jpg",
            "089": "/assets/images/card_images/large/M6/050530_P_MGUSOKUMUSHIXYAIEKKUSU.jpg",
            "090": "/assets/images/card_images/large/M6/050531_P_HITOROTOMUIEKKUSU.jpg",
            "091": "/assets/images/card_images/large/M6/050532_P_YOWASHIIEKKUSU.jpg",
            "092": "/assets/images/card_images/large/M6/050533_P_RAIKOUIEKKUSU.jpg",
            "093": "/assets/images/card_images/large/M6/050534_P_MGORUGUIEKKUSU.jpg",
            "094": "/assets/images/card_images/large/M6/050535_P_MKARAMANEROIEKKUSU.jpg",
            "095": "/assets/images/card_images/large/M6/050536_P_MREKKUUZAIEKKUSU.jpg",
            "096": "/assets/images/card_images/large/M6/050537_P_FUAIAROIEKKUSU.jpg",
            "097": "/assets/images/card_images/large/M6/050538_T_BOUKENNORANTAN.jpg",
            "098": "/assets/images/card_images/large/M6/050539_T_POKEMONKIXYATCHIXYA.jpg",
            "099": "/assets/images/card_images/large/M6/050540_T_TOKUCHIXYUUCHIXYOKKI.jpg",
            "100": "/assets/images/card_images/large/M6/050541_T_EMUSHINOMORIAGE.jpg",
            "101": "/assets/images/card_images/large/M6/050542_T_GIRI.jpg",
            "102": "/assets/images/card_images/large/M6/050543_T_HIGANANOSHINRAI.jpg",
            "103": "/assets/images/card_images/large/M6/050544_T_FUUTORANNOSHIXYUGIXYOU.jpg",
            "104": "/assets/images/card_images/large/M6/050545_E_GUROUKUSAENERUGI.jpg",
            "105": "/assets/images/card_images/large/M6/050546_E_NITOROHONOOENERUGI.jpg",
            "106": "/assets/images/card_images/large/M6/050547_E_BABURUMIZUENERUGI.jpg",
            "107": "/assets/images/card_images/large/M6/050548_P_MGUSOKUMUSHIXYAIEKKUSU.jpg",
            "108": "/assets/images/card_images/large/M6/050549_P_RAIKOUIEKKUSU.jpg",
            "109": "/assets/images/card_images/large/M6/050550_P_MGORUGUIEKKUSU.jpg",
            "110": "/assets/images/card_images/large/M6/050551_P_MREKKUUZAIEKKUSU.jpg",
            "111": "/assets/images/card_images/large/M6/050552_T_GIRI.jpg",
            "112": "/assets/images/card_images/large/M6/050553_T_HIGANANOSHINRAI.jpg",
            "113": "/assets/images/card_images/large/M6/050554_P_MREKKUUZAIEKKUSU.jpg",
        ],
        "M6A": [
            "119": "/assets/images/card_images/large/M6a/050949_P_JIXYARARANGA.jpg",
            "121": "/assets/images/card_images/large/M6a/050951_P_METAMON.jpg",
            "128": "/assets/images/card_images/large/M6a/050958_P_MIXYUUTSUIEKKUSU.jpg",
            "129": "/assets/images/card_images/large/M6a/050959_P_MIXYUUIEKKUSU.jpg",
            "131": "/assets/images/card_images/large/M6a/050961_P_GENGAIEKKUSU.jpg",
            "156": "/assets/images/card_images/large/M6a/050732_P_MSANAITOIEKKUSU.jpg",
        ],
    ]

    /// The publisher checklist does not include these exact secret
    /// printings. Use only the static catalog images identified in
    /// the DMM Myca product records 374885, 374875 and 374865.
    private static func japaneseRGBArtwork(for key: String) -> URL? {
        let asset: String
        switch key {
        case "B", "B/RGB": asset = "M6a_BLUE_w.jpg"
        case "G", "G/RGB": asset = "M6a_GREEN_w.jpg"
        case "R", "R/RGB": asset = "M6a_RED_w2.jpg"
        default: return nil
        }
        return URL(string: "https://static.mycalinks.io/app/item/image/card/M6a/\(asset)")
    }

    private static func isItalianTotodileWithoutVerifiedArtwork(set: String, number: String) -> Bool {
        let localNumber = Int(number.trimmingCharacters(in: .whitespacesAndNewlines))
        return (set.lowercased() == "2016xy" && localNumber == 5)
            || (set.lowercased() == "2021swsh" && localNumber == 18)
    }

    // Card detail pages in the official MF 30th Premium Deck checklist (pg=959).
    private static let mf: [String: String] = [
        "001": "050564_P_TOROPIUSU.jpg", "002": "050565_P_CHIERINBO.jpg",
        "003": "050566_P_CHIERIMU.jpg", "004": "050567_P_ROKON.jpg",
        "005": "050568_P_KIXYUUKON.jpg", "006": "050569_P_BIKUTEINI.jpg",
        "007": "050570_P_ZERAORA.jpg", "008": "050571_P_EREZUN.jpg",
        "009": "050572_P_SUTORINDA.jpg", "010": "050573_P_MIXYUUTSU.jpg",
        "011": "050574_P_MIXYUU.jpg", "012": "050575_P_MARIRU.jpg",
        "013": "050576_P_MARIRURI.jpg", "014": "050577_P_EFUIIEKKUSU.jpg",
        "015": "050578_P_KURESERIA.jpg", "016": "050579_P_KIXYUWAWA.jpg",
        "017": "050580_P_BURAKKIIEKKUSU.jpg", "018": "050581_P_YAMIKARASU.jpg",
        "019": "050582_P_ZOROA.jpg", "020": "050583_P_ZOROAKU.jpg",
        "021": "050584_P_MONOZU.jpg", "022": "050585_P_JIHEDDO.jpg",
        "023": "050586_P_SAZANDORA.jpg", "024": "050587_P_GARURA.jpg",
        "025": "050588_P_IBUI.jpg", "026": "050589_P_IBUI.jpg",
        "027": "050590_P_METENO.jpg", "028": "050595_T_KIZUGUSURI.jpg",
        "029": "050596_T_KURASSHIXYUHANMA.jpg", "030": "050597_T_HAIPABORU.jpg",
        "031": "050598_T_POKEPADDO.jpg", "032": "050599_T_POKEMONIREKAE.jpg",
        "033": "050600_T_POKEMONKIXYATCHIXYA.jpg", "034": "050601_T_AIRISUNOTOUSHI.jpg",
        "035": "050602_T_UETORESU.jpg", "036": "050603_T_GAI.jpg",
        "037": "050604_T_JIXYAJJIMAN.jpg", "038": "050605_T_TAKESHINOSUKAUTO.jpg",
        "039": "050606_T_BOSUNOSHIREI.jpg", "040": "050607_T_RIRIENOKESSHIN.jpg",
        "041": "050591_P_BIKUTEINI.jpg", "042": "050592_P_ZERAORA.jpg",
        "043": "050593_P_EFUIIEKKUSU.jpg", "044": "050594_P_BURAKKIIEKKUSU.jpg",
        "DAR": "050612_E_KIHONAKUENERUGI.jpg", "FIR": "050609_E_KIHONHONOOENERUGI.jpg",
        "GRA": "050608_E_KIHONKUSAENERUGI.jpg", "LIG": "050610_E_KIHONKAMINARIENERUGI.jpg",
        "PSY": "050611_E_KIHONCHIXYOUENERUGI.jpg"
    ]

    // Official Abyss Eye card-list data: /ex/m5/assets/json/cardlist.json.
    private static let m5: [String: String] = [
        "001": "m5-001d6ym4", "002": "m5-002zgy93",
        "003": "m5-003bmypi", "004": "m5-004juepi",
        "005": "m5-005zypea", "006": "m5-006fp2we",
        "007": "m5-007snnm3", "008": "m5-008y5kfx",
        "009": "m5-009bd8si", "010": "m5-010m8sic",
        "011": "m5-011m7hsh", "012": "m5-012yhu42",
        "013": "m5-013g8ux4", "014": "m5-014nchmz",
        "015": "m5-015uuby3", "016": "m5-0164xh2w",
        "017": "m5-017wsxze", "018": "m5-018pd7w2",
        "019": "m5-0193encu", "020": "m5-020tr4j4",
        "021": "m5-0215yrb2", "022": "m5-0225t6dp",
        "023": "m5-023gs2h8", "024": "m5-0247n9ug",
        "025": "m5-0254i7uy", "026": "m5-0269us97",
        "027": "m5-027un83w", "028": "m5-0283jad3",
        "029": "m5-029rs6hi", "030": "m5-030gb8cu",
        "031": "m5-031wknne", "032": "m5-032y48fe",
        "033": "m5-033hryk6", "034": "m5-034z6jb7",
        "035": "m5-035jnw46", "036": "m5-036u4gw7",
        "037": "m5-037sgjwx", "038": "m5-038eugs2",
        "039": "m5-039n9j42", "040": "m5-040rnpu4",
        "041": "m5-041b53pg", "042": "m5-042xtmnp",
        "043": "m5-043z7erf", "044": "m5-044fexw6",
        "045": "m5-045re5yg", "046": "m5-046h2n3b",
        "047": "m5-047t7ekt", "048": "m5-048hey8r",
        "049": "m5-04923h67", "050": "m5-050486rm",
        "051": "m5-051wmmfm", "052": "m5-052egk7b",
        "053": "m5-053y29sc", "054": "m5-0544a6h9",
        "055": "m5-0558idss", "056": "m5-0565f6j8",
        "057": "m5-0572kyxa", "058": "m5-058jyy8f",
        "059": "m5-059y6a9y", "060": "m5-060hhpam",
        "061": "m5-0619ski3", "062": "m5-0627ranc",
        "063": "m5-063weua2", "064": "m5-064fe7mz",
        "065": "m5-065mzxus", "066": "m5-066cj3tt",
        "067": "m5-067ug2hy", "068": "m5-068gtufc",
        "069": "m5-069tuk9p", "070": "m5-07058saz",
        "071": "m5-0712kj9c", "072": "m5-072f9pcr",
        "073": "m5-0739247d", "074": "m5-074a3bc9",
        "075": "m5-075xuhr4", "076": "m5-0768j259",
        "077": "m5-077b8i6d", "078": "m5-078puf3g",
        "079": "m5-079pdkhf", "080": "m5-080z2ekg",
        "081": "m5-08153ruw", "113": "m5-113ezf2c",
        "117": "m5-117sgpzd"
    ]

    // Official Storm Emeralda card-list data: /ex/m6/assets/json/cardlist.json.
    private static let m6: [String: String] = [
        "001": "m6-001-uwn9p", "002": "m6-002-t9br4",
        "003": "m6-003-i5axz", "004": "m6-004-achcu",
        "005": "m6-005-gjt59", "006": "m6-006-b7u2m",
        "007": "m6-007-amy3w", "008": "m6-008-c3t2t",
        "009": "m6-009-sxbub", "010": "m6-010-kxxt6",
        "011": "m6-011-wgtsy", "012": "m6-012-apnns",
        "013": "m6-013-pt5n2", "014": "m6-014-ffkfi",
        "015": "m6-015-tr2s5", "016": "m6-016-et599",
        "017": "m6-017-kxnyb", "018": "m6-018-ezy3t",
        "019": "m6-019-kcw7g", "020": "m6-020-wggzb",
        "021": "m6-021-z2agd", "022": "m6-022-izjxf",
        "023": "m6-023-adfmt", "024": "m6-024-y4266",
        "025": "m6-025-ydksm", "026": "m6-026-wcdr8",
        "027": "m6-027-erkbn", "028": "m6-028-bse4x",
        "029": "m6-029-rwfe4", "030": "m6-030-rh24r",
        "031": "m6-031-mjy5i", "032": "m6-032-u7987",
        "033": "m6-033-g8hda", "034": "m6-034-w99tc",
        "035": "m6-035-rj72s", "036": "m6-036-zsrxe",
        "037": "m6-037-bfngy", "038": "m6-038-sgfz9",
        "039": "m6-039-u2f25", "040": "m6-040-y5ugm",
        "041": "m6-041-e47fa", "042": "m6-042-hkkww",
        "043": "m6-043-kxb42", "044": "m6-044-jnsye",
        "045": "m6-045-ba2w8", "046": "m6-046-sbt8r",
        "047": "m6-047-i6xyz", "048": "m6-048-u5t2n",
        "049": "m6-049-te5ar", "050": "m6-050-mn5ey",
        "051": "m6-051-b3wa5", "052": "m6-052-hfr9c",
        "053": "m6-053-gx9it", "054": "m6-054-bn6mr",
        "055": "m6-055-psxae", "056": "m6-056-ngisz",
        "057": "m6-057-t5zrm", "058": "m6-058-y8x2s",
        "059": "m6-059-f36zz", "060": "m6-060-m62sj",
        "061": "m6-061-fwcxu", "062": "m6-062-ee4pf",
        "063": "m6-063-urnu7", "064": "m6-064-y23wa",
        "065": "m6-065-ymh9i", "066": "m6-066-z82ch",
        "067": "m6-067-fmete", "068": "m6-068-p3uci",
        "069": "m6-069-g2bt9", "070": "m6-070-mn5gg",
        "071": "m6-071-ix4ch", "072": "m6-072-krz8m",
        "073": "m6-073-djh4k", "074": "m6-074-xa4d2",
        "075": "m6-075-j2x27", "076": "m6-076-rx6n3"
    ]

    // Publisher checklist embedded in the Japanese 30th product page at /product/m6a.
    private static let m6a: [String: String] = [
        "001": "m6a_001_hc7df7eq", "002": "m6a_002_ytpx60wz",
        "003": "m6a_003_ey8n9pav", "004": "m6a_004_zw46f7bl",
        "005": "m6a_005_4zfjsx2a", "006": "m6a_006_isblvh2i",
        "007": "m6a_007_rj5sa808", "008": "m6a_008_odcy84e4",
        "009": "m6a_009_tgnlf9eg", "010": "m6a_010_wxxycl1a",
        "011": "m6a_011_qx1ec88j", "012": "m6a_012_3n12i2cu",
        "013": "m6a_013_ym04dfe1", "014": "m6a_014_2zanac0y",
        "015": "m6a_015_rno6etm0", "016": "m6a_016_i0zd5bub",
        "017": "m6a_017_h56jbaof", "018": "m6a_018_5kts9z6j",
        "019": "m6a_019_tkftvymt", "020": "m6a_020_mgb734dr",
        "021": "m6a_021_7gp9jv3z", "022": "m6a_022_7j7u7csv",
        "023": "m6a_023_daas4zqy", "024": "m6a_024_pqzz1twy",
        "025": "m6a_025_7iw11dns", "026": "m6a_026_wwptoi52",
        "027": "m6a_027_epa7ewzt", "028": "m6a_028_4t8xo2li",
        "029": "m6a_029_p3ndy2lm", "030": "m6a_030_mt8ktxb9",
        "031": "m6a_031_vx20q7qk", "032": "m6a_032_ymrw0ix2",
        "033": "m6a_033_3crgexv2", "034": "m6a_034_yuxf6flm",
        "035": "m6a_035_d8oefxm5", "036": "m6a_036_3spu1k36",
        "037": "m6a_037_6dg753p2", "038": "m6a_038_5l113pmo",
        "039": "m6a_039_3lvifuy7", "040": "m6a_040_by67ihg0",
        "041": "m6a_041_rcyg4uin", "042": "m6a_042_wazi33gs",
        "043": "m6a_043_u68bbz2j", "044": "m6a_044_x4um6kfj",
        "045": "m6a_045_bnonio2t", "046": "m6a_046_o2fspf6y",
        "047": "m6a_047_k6yv8e6n", "048": "m6a_048_9awx3zl0",
        "049": "m6a_049_3baiqorp", "050": "m6a_050_s447e8et",
        "051": "m6a_051_xyko86ej", "052": "m6a_052_te9g8axi",
        "053": "m6a_053_gv8858g7", "054": "m6a_054_76gew8dw",
        "055": "m6a_055_ad6dvoyv", "056": "m6a_056_ejvgeqfx",
        "057": "m6a_057_96knft7k", "058": "m6a_058_7gofmz46",
        "059": "m6a_059_qeqmyzr6", "060": "m6a_060_naivcf0z",
        "061": "m6a_061_rssvu4eb", "062": "m6a_062_lj14gtvs",
        "063": "m6a_063_m0lgnt3j", "064": "m6a_064_lcnb30gt",
        "065": "m6a_065_ia520j9k", "066": "m6a_066_1thpr3u6",
        "067": "m6a_067_64igtdqh", "068": "m6a_068_vjlaldtf",
        "069": "m6a_069_u45hupce", "070": "m6a_070_lubmkk18",
        "071": "m6a_071_b5nmhn1v", "072": "m6a_072_oywrntzo",
        "073": "m6a_073_6i6trcjm", "074": "m6a_074_j9ap64ot",
        "075": "m6a_075_yfz6qyoe", "076": "m6a_076_hb5rxbgh",
        "077": "m6a_077_wnnozi6p", "078": "m6a_078_ktyhqodm",
        "079": "m6a_079_a6tuon82", "080": "m6a_080_imphf1h1",
        "081": "m6a_081_ga3gexcy", "082": "m6a_082_2j5vgg16",
        "083": "m6a_083_ilr6v685", "084": "m6a_084_v61j1cep",
        "085": "m6a_085_ieocdin1", "086": "m6a_086_nhszoct1",
        "087": "m6a_087_m4rdu8j5", "088": "m6a_088_pl1agm4m",
        "089": "m6a_089_i1zozg0n", "090": "m6a_090_39v8gn4b",
        "091": "m6a_091_q2j1tgn6", "092": "m6a_092_qdps9rz5",
        "093": "m6a_093_itxfe4sh", "094": "m6a_094_fawrayal",
        "095": "m6a_095_dl0fwwpi", "096": "m6a_096_td4ncny1",
        "097": "m6a_097_7200po9e", "098": "m6a_098_5zcx2g5r",
        "099": "m6a_099_5kexac9j", "100": "m6a_100_1xj9h1s5",
        "101": "m6a_101_1wufog6y", "102": "m6a_102_ybcbf70d",
        "103": "m6a_103_m54ovaqn", "104": "m6a_104_wtwf8lme",
        "105": "m6a_105_1vugz2p2", "106": "m6a_106_kizt5zx8",
        "107": "m6a_107_j7bh2nsq", "108": "m6a_108_sudw26xt",
        "109": "m6a_109_ae67sejz", "110": "m6a_110_oacwz7zy",
        "111": "m6a_111_6a91uf8q", "112": "m6a_112_pcekpggz",
        "113": "m6a_113_4612818g", "114": "m6a_114_jx7biz6a",
        "115": "m6a_115_2ofc1owc", "116": "m6a_116_57rirpnq",
        "117": "m6a_117_gx5kfwza", "118": "m6a_118_bwrymr92",
        "120": "m6a_120_fz4onv4x", "122": "m6a_122_0qpxqty0",
        "123": "m6a_123_2hkuyafl", "124": "m6a_124_4cigmvlq",
        "125": "m6a_125_p40v4zkg", "126": "m6a_126_nwjyseh9",
        "127": "m6a_127_ji4tzv00", "130": "m6a_130_i60w4r3l",
        "132": "m6a_132_m2z8txae", "133": "m6a_133_3shs8zkm",
        "134": "m6a_134_o71unn9k", "135": "m6a_135_g2i0sfi4",
        "136": "m6a_136_ed4rm53k", "137": "m6a_137_ov1ta9dw",
        "138": "m6a_138_27pxj1k3", "139": "m6a_139_cjvkon6h",
        "140": "m6a_140_9ql7o1gu", "141": "m6a_141_a40xqoy2",
        "142": "m6a_142_a3jxu2i6", "143": "m6a_143_tkv9pnr9",
        "144": "m6a_144_o4ld91ij", "145": "m6a_145_1i3qu19p",
        "146": "m6a_146_7q1ri4wz", "147": "m6a_147_hultri51",
        "148": "m6a_148_dd49ioj9", "149": "m6a_149_qtbgchsx",
        "150": "m6a_150_afjdkhy2", "153": "m6a_153_his8neod",
        "154": "m6a_154_qr5wtsjv", "155": "m6a_155_nv863iwf",
        "157": "m6a_157_d6pq8jnu", "158": "m6a_158_an7yc6hm",
        "159": "m6a_159_u1b7a1nt", "160": "m6a_160_rrj8zrtn",
        "161": "m6a_161_kqjwcejr", "162": "m6a_162_rlm9pae6",
        "163": "m6a_163_s6x8ovr8", "164": "m6a_164_0ntdncsf",
        "165": "m6a_165_kdj1zvxj", "DAR": "m6a_dar_2jvwz3ej",
        "FIG": "m6a_fig_0845m8jp", "FIR": "m6a_fir_iwqrmi3p",
        "GRA": "m6a_gra_sdh4y5x9", "LIG": "m6a_lig_lhcirpr5",
        "MET": "m6a_met_i6fvaloo", "PSY": "m6a_psy_5il9ipen",
        "WAT": "m6a_wat_iwxcrcpp"
    ]
}

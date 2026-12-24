# Optional local TCG Live catalog and texture audit

This is a user-operated developer diagnostic for an existing installation of
Pokémon TCG Live on macOS, not a catalog provider shipped to iOS or a dependency
of normal app startup. It is read-only with respect to the game. It does not
inspect account folders, saved decks, credentials, logs, network traffic, or
modify the running application.

```sh
python3 -B scripts/test-audit-tcgl-local-cache.py
python3 -B scripts/audit-tcgl-local-cache.py --card-name Lunatone
python3 -B scripts/audit-tcgl-local-cache.py --export-catalog
```

For already downloaded card bundles, use the pinned UnityPy version in a
separate uv environment (without modifying the game's installation):

```sh
uv run --no-project --python 3.13 --with UnityPy==1.25.4 \
  python -B scripts/audit-tcgl-local-cache.py \
  --card-name Lunatone --bundle mebsp_it_004 --bundle me2-5_it_001 \
  --extract-textures
```

The optional catalog exports and decoded texture files are generated exclusively
in ignored `build/TCGLLocalAudit/`. Do not commit the game's raw tables, artwork,
shader code, or extracted textures, and do not distribute them. The diagnostic
has no network requests; the isolated Python dependency installation is separate.
Downloading further assets should take place through normal use of the game.

## Observed format

The local game config cache includes card-database JSON envelopes with a Base64
binary table. They consist of a format marker, length-prefixed UTF-8 table name,
little-endian column count and name/type pairs, row count and explicitly typed
cells with a null marker. The parser rejects unsupported types, malformed
lengths, incomplete data and trailing bytes. TCGL's signed 32-bit archetype
ID maps to Malie's hex through its original little-endian bytes. The local
export uses an explicit catalog-field allowlist; it excludes quantities and
private information, and quarantines conflicting projections for the same
language/card ID rather than choosing an arbitrary revision.

The cache includes UnityFS bundles. A material manifest explicitly associates
the front texture, optical mask, etch texture and type of material, including
separate parallel variants. Whiteprint/mask channels must be interpreted
according to their material definition; do not assume every whiteprint is a
ready-to-use RGBA foil overlay. The texture atlas needs an aligned crop before
displaying on a card-shaped mesh.

## Verified initial audit, 2026-12-23

- 322/322 card tables decoded, 77,629 table rows across revisions.
- 112 Italian and 106 English set codes; 51,017 distinct language/card IDs.
- The allowlisted export retained 46,384 records, quarantining 4,633 with
  contradictory field projections across cached versions.
- 672 card-like bundles (512 full-size across 19 set codes, 160 thumbnails).
  Counts are cache inventory, not a proof of complete physical coverage.
- Lunatone MEG 074, ASC 105, MEP 004 share the same archetype bytes as Malie.
  MEG has standard and parallel data; ASC has standard plus two separately
  identified parallel variants; MEP has the standard promo. The local game
  is not a source for every physical stamped or region-specific variant.
- MEP 004's existing bundle yields an Italian front texture and a 512px
  mask, whose manifest identifies the SvHolo material. ASC 001's bundle
  yields two distinct masks, one with an Energy symbol and one with a Ball.
  MEG 003 includes an additional 1024px etch texture. In the first audit
  MEG 074 and ASC 105 full-resolution bundles were not yet downloaded.

This validates the feasibility of an optional, local-only importer using data
the player already has. It does not establish full source completeness,
physical-printing applicability, entitlement to redistribute assets, or that
all material effects can be rendered accurately without more work. For a
future adapter, reconcile explicit card/set/number/variant IDs and material
references before using any texture; keep gameplay identity, physical printing
and variant identity separate. Keep existing public sources as independent
fallbacks and leave missing or conflicting data visible.

## Normal game download follow-up, 2026-12-23

Opening MEG 074 and ASC 105 in the game's deck editor populated both
full-size cache bundles. Each includes the shared Italian 1024px front and
all of its digital variant masks in the same bundle:

| Card | Material manifests | Textures | Verified parallel mask |
|---|---:|---:|---|
| MEG 074 | 2 | 3 | `ph` = reverse |
| ASC 105 | 3 | 4 | `ph` = Fighting Energy; `ph2` = Dusk Ball |

The ASC motif was verified visually in both extracted 512px masks, not inferred
from the suffix. This is a useful candidate for a generic material mapping
workflow; do not assume every set or card uses the same suffix mapping.

The installed game's serialized GameVersion asset declares the CDN origin
`https://cdn.studio-prod.pokemon.com/`. The managed asset manifest code
uses the platform-specific `osxplayer_contentpath` configuration key,
a dated directory, and a manifest name. The cached manifest lists dated
directories but does not contain the remote content path. No exact bundle
URL was found in the accessible asset catalogue or asset-related log URLs.
The origin is therefore confirmed, but an independently retrievable URL
is not. Do not construct speculative requests, replay account tokens,
intercept encrypted account traffic, or treat a blocked response as a
public asset. Continue using the local-only import route unless a public
URL can be validated.

The follow-up on Prismatic Evolutions confirmed that opening only Munkidori
PRE 044's regular printing downloaded all four digital material manifests:
standard holo, reverse, Poké Ball, Master Ball. Its bundle contains seven
textures: one shared front, four whiteprint masks and two separate etch
textures. In fact the two Ball whiteprints have identical decoded PNG
SHA-256 digests, while their 1024px etch textures differ. Budew PRE 004
likewise has four material manifests and six textures (standard non-foil
needs no whiteprint). A per-printing bundle cache can therefore deduplicate
shared fronts and identical layers by content hash, without merging physical
variant IDs or guessing from rarity.

## Public CDN verified (later follow-up, 2026-12-23)

The earlier negative result above was resolved without traffic interception,
account tokens, or guessing bundle URLs. The installed client's
GameSettingsEndpointSettings method defines the public configuration path using
the installed app version. For version 1.45.1, the anonymous GET to
[GameSettings.json](https://cdn.studio-prod.pokemon.com/rainier/GameSettings/1.45.1/GameSettings.json)
returned HTTP 200. Its `osxplayer_contentpath` field identifies the versioned
Mac asset directory. Use the actual installed version, not a hardcoded latest
version. The dated directory list is the local, non-account
`asset-bundle-manifest_0.0.json` configuration document. The client composes
`{contentpath}{date}/manifest_{locale}_{date}`, and each manifest's asset
entry contains the name, folder, Hash128, CRC and dependencies.

```sh
python3 -B scripts/test-audit-tcgl-cdn.py
uv run --offline --no-project --python 3.13 --with UnityPy==1.25.4 \
  python -B scripts/audit-tcgl-cdn.py
```

The Python environment must already have been provisioned for `--offline`.
The script obtains the official settings, reads the installed game's list of
dates, downloads only the named manifest bundles (cacheable, refreshable
with `--refresh-manifests`), and writes the local reference inventory to
`build/TCGLLocalAudit/cdn-index/audit.json`. It keeps all hash versions
rather than inventing a winner when the published manifest references
disagree. It stops on access denial/rate limit; a missing locale manifest
is recorded explicitly. There is no bulk card-image download. An optional
bounded list of `--bundle` names downloads precisely those published
card assets and compares them against installed cache versions.

```sh
uv run --offline --no-project --python 3.13 --with UnityPy==1.25.4 \
  python -B scripts/audit-tcgl-cdn.py --date 10101_0000 \
  --bundle me1_it_074 --bundle me2-5_it_105 \
  --bundle mebsp_it_004 --bundle sv8-5_it_044
```

The base Italian manifest alone enumerates 15,633 full card bundle names
in 106 set codes. All **17/17** published Italian manifests were retrieved;
the complete local reference inventory identifies **16,001** full card
bundle names in 110 set codes, plus 15,999 thumbnails. No competing
Hash128 versions of these card asset names were observed in that snapshot.
These counts cover digital card assets, not proof of completeness for
every physical edition, distribution, or language.

The sample entries in the baseline manifest match the local Unity cache
version hashes. All four remote bundle URLs returned HTTP 200 anonymously.
Although the remote UnityFS container bytes differ from the locally cached
containers, their decoded texture pixels and material-role records coincide
exactly:

| Bundle | Remote bytes | Cached bytes | Textures | Materials |
|---|---:|---:|---:|---:|
| `me1_it_074` | 253,921 | 459,870 | 3 | 2 |
| `me2-5_it_105` | 262,619 | 478,281 | 4 | 3 |
| `mebsp_it_004` | 250,147 | 451,691 | 2 | 1 |
| `sv8-5_it_044` | 768,198 | 1,517,906 | 7 | 4 |

For example, the verified direct URL is
[Italian Lunatone ASC 105](https://cdn.studio-prod.pokemon.com/rainier/Content/StandaloneOSX/1.45.1/10101_0000/me2-5_it_105).
It serves a UnityFS bundle, not a card PNG. A future adapter can use
exact identity and material manifests, download one compact bundle per
printing, deduplicate identical texture layers by hash, and crop/prepare
them lazily into a bounded disk cache. No third-party artwork belongs
in the compiled app bundle or source repository.

### Comparison with Malie

Five already-cached Malie images for Munkidori PRE 044 were compared with
the extracted Italian Live originals: front, two Ball whiteprints and
two etches. After a centered crop, RGB channels of every visible pixel
(including partially transparent edges) were identical. Malie adds rounded
transparent corners, without changing color or reducing vertical resolution:

| Resource | Original Live | Prepared Malie |
|---|---|---|
| Front and each etch | 1024 × 1024 | 733 × 1024 |
| Whiteprint | 512 × 512 | 367 × 512 |

The two prefabricated Ball masks also share identical decoded pixels, but their
etches differ. Thus the main benefit of the official CDN is direct availability,
per-printing bundled variants, compact transfer and fewer source dependencies,
not inherently better resolution. Our Malie registry already contains four
Munkidori PRE finishes and MEG Lunatone standard/reverse, but only ASC
Lunatone's standard holo. The latter is a registry-coverage gap, not proof
that Malie's upstream data lacks those masks: Malie's CDN returned HTTP 403
during the current comparison, so no additional Malie requests were attempted.
Do not conflate digital material coverage with every physical variant.

The offline comparison is reproducible with:

```sh
uv run --offline --no-project --python 3.13 --with Pillow==12.2.0 \
  python -B scripts/compare-tcgl-malie-assets.py --self-check
uv run --offline --no-project --python 3.13 --with Pillow==12.2.0 \
  python -B scripts/compare-tcgl-malie-assets.py --mapping build/TCGLLocalAudit/malie-comparison/pairs.json
```

The optional local mapping file lists pairs of existing paths
(`live`, `malie`, optional `label` and `offset`); the five-pair run on
Munkidori PRE checked 2,624,136 visible pixels with zero channel differences.
Paths are intentionally not committed. The comparison tool detects differing
pixels, never resamples, and checks only RGB in the visible area rather than
assuming the transparent corners are meaningful color data.

## Native runtime integration (Italian physical catalogue)

The app uses its **own Metal shaders** with the publisher's matching artwork,
whiteplate and etch layers, not Unity or the game's shader binaries. Local
Player.log identified Unity 6000.3.5f2 with the Metal renderer on Apple M4;
the game material manifests identify distinct shader families (SvHolo,
FlatSilver, Rainbow, SvUltra, Cosmos, SunPillar and related effects).
PTL translates the observed families to its own directional optical response;
it does not claim pixel-identical rendering of the game.

The immutable per-set `Catalog/live-artwork/international/it-IT/sets/`
shards contain **only references**, material names, physical identity and
finish selectors. Their descriptors/size/SHA-256 are in Catalog/index.json.
Current snapshot: **27 sets, 4,898 printing identities, 8,435 physical
variant IDs**, approximately 2.2 MB. This is metadata correspondence, not
an exhaustive successful CDN decode of all 4,898 bundles.

Reproduce the index with the installed game's non-account catalog and the
public manifest inventory (no LLM or hand-edited per-card mapping):

```sh
python3 -B scripts/audit-tcgl-local-cache.py --export-catalog \
  --output-dir build/TCGLLocalAudit/catalog-only
uv run --no-project --python 3.13 --with UnityPy==1.25.4 \
  python -B scripts/audit-tcgl-cdn.py
uv run --no-project --python 3.13 --with UnityPy==1.25.4 \
  python -B scripts/audit-tcgl-parallel-motifs.py \
  --cdn-audit build/TCGLLocalAudit/cdn-index/audit.json \
  --output build/TCGLLocalAudit/asc-parallel/motifs.json
python3 -B scripts/generate-tcgl-artwork-index.py \
  --local-catalog build/TCGLLocalAudit/catalog-only/catalog.json \
  --cdn-audit build/TCGLLocalAudit/cdn-index/audit.json \
  --parallel-audit build/TCGLLocalAudit/asc-parallel/motifs.json --write
python3 -B scripts/test-generate-tcgl-artwork-index.py
python3 -B scripts/catalog_layout.py --check
swift run --package-path PokeTrainerLabData PokeTrainerDataCLI validate-catalog-resources
```

The correspondence requires exact set/collector number, canonical archetype,
unambiguous source/asset and a compatible physical finish. English tables
can corroborate identity only when the independently validated Malie
crosswalk agrees; artwork is still from the Italian manifest. In particular:

- PRE Poké Ball and Master Ball use explicitly named long-form rarities,
  separate `sph`/`mph` material roles, no inference from the card name.
- MEG Lunatone 074 has standard and reverse; ASC 105 has standard; MEP
  Lunatone 004 has the standard prerelease logo front, not the staff version.
- Verified 30C standard fronts contain the anniversary stamp (001, 130,
  154). Game regulars may have digital holo effects; physical regulars
  retain **no mask and no etch**. The official 130 and 154 holo records
  have their actual mask/material. No variant is created by the renderer.
- ASC Energy/Ball variants have identical FlatSilver/Reverse row labels.
  The reproducible motif audit compares the original whiteplate's centered
  motif against six verified family templates, ignores black text and its
  anti-aliased edges, requires sufficient overlap and a margin over all
  alternative families, and pairs the distinct Energy mask only when the
  physical archive supplies both named finishes. It verified all 140
  printings (280 physical named finishes). Mapping is keyed to the exact
  manifest hash; there are no per-card exceptions. The generic reverse
  row is not silently assigned a named motif.
- Black Bolt / White Flare Poké Ball and Master Ball use explicitly named
  ReverseLaminate masks in the game table and a shared composite texture.
  When the Italian table omits a parallel, the English row can corroborate
  it only through the exact independent archetype crosswalk. The actual
  Italian bundle must also declare the corresponding composite field.
  The 303 mapped variants use the original TEX_SVPokeBall or
  TEX_SVMasterBall atlas from the verified publisher shadersbundle.
  BLK Victini 012 has no Poké Ball material in that bundle; no substitutions.
  The native reader selects only the two BC7 textures, checks the shared
  bundle SHA-256, retains 2 MiB of compressed textures, and combines each
  original motif with the printing's own whiteplate. No texture bytes
  are stored in the repository or app bundle. Optical response is ours.
  Other unresolved special stamps and material families retain fallback.
- The 30th Anniversary Classic Collection has a different physical collector
  order from Live's me5-5c roster. The generator requires a complete, unique
  roster correspondence using normalized names, HP, card category and known
  attack/ability names, including both halves of LEGEND cards. All 30 Italian
  identities resolve to the original ClassicFoil / Etched material; no
  per-card exceptions or collector-number guesses. The physical ID and finish
  remain unchanged. The opt-in realClassicRosterMaterialService test fetched
  and decoded 30 fronts, 30 whiteplates and 30 etch textures (90/90 roles).
  Reproduce with PTL_LIVE_CLASSIC_TEST=1 and PTL_LIVE_NETWORK_TEST=1,
  PTL_LIVE_ORACLE pointing at the generated CDN oracle, then
  swift test --package-path PokeTrainerLabData --filter TCGLiveBundleReaderTests.

The Data SPM package contains a bounded UnityFS v8 reader, serialized-file
v22 type-tree reader, BC1/BC3/BC7 decoder (pinned MIT bcdec for BC7) and a minimal public-domain LZMA SDK
decoder (upstream revision and checksums in Sources/PTLLzma/UPSTREAM.md).
PNG crops align with the verified 733/1024 card UV and 367/512 mask UV.
Compressed source bundles are fetched anonymously on demand by the existing
bounded HTTP helper, no redirects, 16 MiB ceiling, exact manifest URL.
Decoded compressed-texture bundles are coalesced and retained for at most two
printings/24 MiB. Prepared PNG files share the existing capped disk LRU;
fronts share a key across finishes, etches/masks retain separate keys.
Malformed, missing or unsupported data keeps existing artwork. No raw game
assets are shipped, persisted in the catalogue or committed. No change to
collection, database schema, deck legality, or grid browsing.

The real pixel oracle is generated independently with UnityPy:

```sh
uv run --no-project --python 3.13 --with UnityPy==1.25.4 \
  python -B scripts/verify-tcgl-native-decoder.py \
  build/TCGLLocalAudit/cdn/{me1_it_074,me2-5_it_105,mebsp_it_004,sv8-5_it_044}.bundle \
  --out build/TCGLLocalAudit/cdn/oracle.json
PTL_LIVE_ORACLE="$PWD/build/TCGLLocalAudit/cdn/oracle.json" \
PTL_LIVE_NETWORK_TEST=1 swift test --package-path PokeTrainerLabData \
  --filter TCGLiveBundleReaderTests
```

Sample bundles can be obtained via the CDN audit's repeatable `--bundle`
option; rename the hash-qualified files in the local build folder to the
sample names above. 16 texture RGBA digests matched UnityPy on four remote
bundles; real service tests exercised PRE 044 front, whiteplate and two
different etches with the native decoder. The UI Release test
`PhysicalExpansionUITests/testPrismaticFoilVariantsInFullscreen` traverses
PRE 001 and switches both Ball finishes. Check the original PNGs in the
simulator's existing ImageCache to distinguish a successful CDN load from
a fallback. Shader tests on a real iPhone are still necessary for optical
appearance, battery and touch motion quality.

### Standard foil visibility
The physical iPhone test confirmed that PRE 044 Munkidori's four exact
whiteplate files (Holo, Reverse, Poké Ball, Master Ball) were already in
the image cache. Holo and Reverse lacked sufficient visible reflection,
rather than missing data. FlatSilver now uses a stronger neutral response
and SvHolo/SwHolo use directional spectral bands within the verified
whiteplate. The existing Rainbow response and Ball etch layers remain
unchanged. Standard foil preview and reduced-motion rendering also retain
a visible material response without animation. No catalog mapping changed.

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

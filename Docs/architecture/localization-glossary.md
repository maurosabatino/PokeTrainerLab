# Localization glossary and QA

Source language: Italian. Supported languages (all 6 required for every
key): `it`, `en`, `de`, `es`, `fr`, `pt`. Catalog:
`Resources/Localizable.xcstrings` (+ `Resources/InfoPlist.xcstrings` for
bundle name and camera usage description, also 6 languages).

## QA check

```bash
tools/verify-l10n.sh              # strict checks + advisories
tools/verify-l10n.sh --strict-only
```

Strict (exit 1): a `String(localized:)` key missing from the catalog
(multiline call sites and the Widget/Shared targets included), a key
without all 6 languages in `translated` state, format specifiers that
differ from the Italian source, and bare `%d` (Swift `Int` is 64-bit:
always `%lld` for integers, `%@` for strings). Advisory: short Italian
labels (8-40 chars) whose translation is over 1.8x and 25 chars longer
(tab/chip/button truncation risk), and orphan catalog keys.

QA pass on PR #14 (2026-12-17, static, no device): 654 keys, 6/6
languages on every key, 0 placeholder mismatches after fixing two bare
`%d` keys (`decks.detail.alternative_printing_owned`,
`settings.profile.language.progress`) to `%lld` in all languages, 0
length-risk labels by the rule above, 0 orphans once multiline call
sites and the widget target are scanned. Length risk that remains is
real but bounded: German/French/Spanish labels run longer (e.g. prize
labels), so tabs, chips and segmented controls still need a Dynamic
Type pass on device in `de`/`fr`.

## TCG glossary (use these terms, do not invent synonyms)

| Concept | it | en | de | es | fr | pt |
|---|---|---|---|---|---|---|
| deck | mazzo | deck | Deck | mazo | deck | baralho |
| decklist | decklist | decklist | Deckliste | decklist | decklist | decklist |
| card | carta | card | Karte | carta | carte | carta |
| printing | stampa | printing | Druck | impresión | impression | impressão |
| expansion | espansione | expansion | Erweiterung | expansión | extension | expansão |
| collection | collezione | collection | Sammlung | colección | collection | coleção |
| Trainer (card type) | Trainer | Trainer | Trainer | Entrenador | Dresseur | Treinador |
| Energy | Energia | Energy | Energie | Energía | Énergie | Energia |
| Pokémon | Pokémon | Pokémon | Pokémon | Pokémon | Pokémon | Pokémon |
| Basic Pokémon | Pokémon Base | Basic Pokémon | Basis-Pokémon | Pokémon Básico | Pokémon de Base | Pokémon Básico |
| Prize card | carta Premio | Prize card | Preiskarte | carta de Premio | carte Récompense | carta de Prêmio |
| match / game | partita | match | Spiel / Match | partida | match | partida |
| format | formato | format | Format | formato | format | formato |
| Standard / Expanded | Standard / Expanded | Standard / Expanded | Standard / Expanded | Standard / Expanded | Standard / Expanded | Standard / Expanded |
| ban list | ban list / carte bandite | ban list | Bannliste | lista de prohibidas | liste de bannies | lista de banidas |
| regulation mark | marca di regolazione | regulation mark | Regulierungsmarke | marca de regulación | marque de régulation | marca de regulação |
| rotation | rotazione | rotation | Rotation | rotación | rotation | rotação |
| archetype | archetipo | archetype | Archetyp | arquetipo | archétype | arquétipo |
| meta / metagame | meta | meta | Meta | meta | méta | meta |
| league | lega | league | Liga | liga | ligue | liga |
| ownership / owned | possesso / possedute | owned | Besitz / besessen | en propiedad | possédées | possuídas |
| missing cards | carte mancanti | missing cards | fehlende Karten | cartas que faltan | cartes manquantes | cartas em falta |

Never translate: Pokémon species and card names, set names and
abbreviations, `ACE SPEC`, `Radiant`, `Pokémon ex/V/VMAX/VSTAR`,
`Gym Leader Challenge`, `PTCG Live` / `PTCGL`, `Limitless`, `RK9`,
`Battle Log`, `mulligan`, `deckLimitID` and other code identifiers.

Portuguese note: the catalog mixed `deck` and `baralho`; the glossary
term is `baralho` (tab included) and the QA pass normalized the UI
strings. `decklist` stays as the loanword players use.

## Register

Informal singular address everywhere: it `tu`, en `you`, de `du`,
es `tú`, fr `tu`, pt `tu` (European Portuguese vocabulary where a
choice exists: `Definições`, `Porta-chaves`, `ecrã`). Known residual
debt, declared rather than silently half-fixed: parts of the French
catalog use `vous` and parts of the Portuguese catalog use `você` /
Brazilian vocabulary (`Ajustes`, `Chaveiro`) from earlier translation
rounds. New strings must follow the register above; a full register
normalization needs a native-speaker pass, not a find-and-replace.

## Adding a string

1. Add the `L10n.*` accessor in the owning feature's `L10n+Feature.swift`
   (typed format functions for placeholders, `Int64(...)` for counts).
2. Add the key to the catalog in all 6 languages in the same commit.
3. Run `tools/verify-l10n.sh`; keep labels short enough for tabs/chips
   in German and French, or shorten the Italian source too.

#!/usr/bin/env python3
"""Read-only, deterministic catalog metadata/identity audit; no user ownership is read.

The physical database is opened mode=ro/query_only in one transaction, Pocket
is verified from the bundled index. No provider traffic unless --probe is used.
The report distinguishes detected malformed data, suspected gaps and coverage.
"""
import argparse
import collections as C
import csv
import datetime
import hashlib
import json
import pathlib
import re
import sqlite3
import time
import sys
import unicodedata
import urllib.error
import urllib.parse
import urllib.request
import zipfile
import io
sys.dont_write_bytecode = True
import catalog_layout

ROOT = catalog_layout.ROOT
CATALOG = catalog_layout.CATALOG
ENERGY = set("grass fire water lightning psychic fighting darkness metal dragon fairy colorless unknown".split())
TYPES = {"pokemon", "trainer", "energy"}
MARKS = set("pokemonEx megaPokemonEx pokemonV pokemonVMAX pokemonVSTAR pokemonGX radiant aceSpec ancient future prismStar unknown".split())
BUNDLE_FIELDS = ("name card_type regulation_mark collector_number_full collector_number_numerator "
                 "collector_number_denominator collector_number_numeric rarity_designation rarity_icon foil_type foil_mask "
                 "illustrator functional_card_id deck_limit_id localized_name_key archetype_id source_provider "
                 "pokemon_details_json trainer_details_json energy_details_json rule_marks_json rules_json").split()

TRAINER = set("item supporter stadium tool technicalMachine unknown".split())
RULES = {"attack", "ability", "textBox", "reminder", "unknown"}
INT_LANG = {"it-IT", "en-US", "en-GB", "fr-FR", "de-DE", "es-ES", "pt-PT", "pt-BR"}
COLS = ["scope", "severity", "code", "language", "set", "card_id", "printing_id",
        "category", "field", "evidence", "current", "remediation", "false_positive_conditions",
        "source_url", "source_status", "source_sha256"]
PRICE_FIELDS = "low mid high average trend marketPrice directLow average1 average7 average30".split()
META_COLS = ["scope", "language", "set_code", "id", "printing_id", "name", "category",
             "number", "rarity", "finish", "provider", "archetype", "synthetic", "issue_count"]
JAPANESE = re.compile(r"[\u3040-\u30ff\u3400-\u9fff]")
KANA = re.compile(r"[\u3040-\u30ff]")
# Entire clauses only; Pokémon and attack names are often identical in IT/EN.
ENGLISH_CLAUSE = re.compile(r"\b(?:your opponent(?:'s)?|this pok[eé]mon|your deck|draw \w+ cards?|discard an energy|flip a coin|during your next turn)\b", re.I)


def json_value(x):
    return json.loads(x) if x is not None else None


def canonical(x):
    return json.dumps(x, sort_keys=True, ensure_ascii=False, separators=(",", ":"), allow_nan=False)


def norm(x):
    return " ".join(unicodedata.normalize("NFKC", x or "").casefold().split())


def blank(x):
    return not isinstance(x, str) or not x.strip()


def integer(x):
    return type(x) is int


def safe(x):
    """No full gameplay prose or URLs with query strings/credentials in export."""
    if not isinstance(x, str):
        x = canonical(x)
    x = " ".join(x.split())
    x = re.sub(r"https?://[^\s]+", "[URL]", x)
    return x[:160]


def base_id(row):
    sep = "_" + row["language"]
    a, match, suffix = row["id"].partition(sep)
    return a if match and (not suffix or suffix.startswith("__")) else None


def identity(row):
    return (row["language"], row["set_code"], row["collector_number_full"], row["functional_card_id"])


def printable(row):
    return "|".join(identity(row))


def synthetic(row):
    return "__dex_" in row["id"] or "__dex_" in row["variant_id"]


def natural(s):
    return (not s.isascii() or not s.isdigit(), tuple((0, int(x)) if x.isascii() and x.isdigit()
            else (1, x.casefold()) for x in re.findall(r"\d+|\D+", s)), s)


def field_shape(d, field, expected):
    return field not in d or d[field] is None or (
        type(d[field]) is expected if expected is int else isinstance(d[field], expected))


class Audit:
    def __init__(self):
        self.issues = []
        self.inventory = []
        self.sets = []
        self.rules = C.Counter()
        self.by_entity = C.Counter()
        self.stats = C.Counter()
        self.scope_stats = C.defaultdict(C.Counter)
        self.evidence = {}

    def add(self, row, severity, code, field, evidence, current=None, remedy="Verify exact TCGdex card and official archive; repair ingestion, not the row.",
            exceptions="", scope="paper"):
        lang = row.get("language", "")
        card = row.get("id", "")
        key = (scope, lang, row.get("set_code", row.get("code", "")), card)
        pid = printable(row) if scope == "paper" and "functional_card_id" in row else card
        source_url=""
        if scope=="paper" and lang:
            if card and "_"+lang in card:
                source_url="https://api.tcgdex.net/v2/"+lang[:2]+"/cards/"+urllib.parse.quote(card.split("_"+lang,1)[0],safe="")
            elif key[2]:
                source_url="https://api.tcgdex.net/v2/"+lang[:2]+"/sets/"+urllib.parse.quote(key[2],safe="")
        self.issues.append(dict(zip(COLS, [scope, severity, code, lang, key[2], card, pid,
                           row.get("card_type", ""), field, safe(evidence), safe(current),
                           remedy, exceptions, source_url, "candidate_not_probed" if source_url else "", ""])))
        self.rules[code] += 1
        self.by_entity[key] += 1

    def paper_card(self, row, sets, crosswalk, prices):
        self.scope_stats[row["language"]]["variant_rows"] += 1
        if synthetic(row):
            self.scope_stats[row["language"]]["derived_dex_variants"] += 1
        else:
            self.scope_stats[row["language"]]["public_variants"] += 1
        category = row["card_type"]
        self.scope_stats[row["language"]]["category_"+category]+=1
        for field in ("name", "id", "variant_id", "functional_card_id", "deck_limit_id",
                      "localized_name_key", "set_code", "collector_number_full", "collector_number_numerator"):
            if blank(row[field]):
                self.add(row, "error", "REQUIRED_FIELD_EMPTY", field, "Nonoptional identity/display field empty", row[field])
        if category not in TYPES:
            self.add(row, "error", "UNKNOWN_CATEGORY", "card_type", "Unsupported physical category", category)
        if row["source_provider"] not in ("tcgDex", "malie"):
            self.add(row, "error", "UNKNOWN_SOURCE", "source_provider", "Unrecognized CardSourceProvider", row["source_provider"])
        if row["id"] != row["variant_id"]:
            self.add(row, "error", "ID_VARIANT_MISMATCH", "variant_id", "Composite PK differs from ownership identity", row["variant_id"])
        base = base_id(row)
        if row["source_provider"] == "tcgDex" and base is None:
            self.add(row, "error", "ID_LANGUAGE_BOUNDARY", "id", "TCGdex id does not encode printed language boundary", row["id"])
        setrow = sets.get((row["language"], row["set_code"]))
        if setrow is None:
            self.add(row, "error", "SET_ORPHAN_CARD", "set_code", "Missing exact-language card_set row", row["set_code"])
        elif row["set_abbreviation"] != setrow["abbreviation"]:
            self.add(row, "review", "SET_ABBREVIATION_MISMATCH", "set_abbreviation", "Cached card abbreviation differs from set", row["set_abbreviation"],
                     exceptions="Aliases, merged anniversary subsets and late set renaming can be legitimate; compare canonical set mapping.")
        num = row["collector_number_numerator"]
        if num.isascii() and num.isdigit() and row["collector_number_numeric"] not in (None, int(num)):
            self.add(row, "error", "NUMBER_NUMERIC_MISMATCH", "collector_number_numeric", "Numeric numerator differs from persisted numeric key", row["collector_number_numeric"])
        if row["collector_number_full"].split("/", 1)[0] != num:
            self.add(row, "review", "NUMBER_FULL_MISMATCH", "collector_number_full", "Full number prefix differs from numerator", row["collector_number_full"],
                     exceptions="Provider's historic alphanumeric number representation; retain printed identity.")
        # Latin-only Pokémon names can be shared across languages, so no inverse rule for JP.
        if row["language"] in INT_LANG and KANA.search(row["name"] or ""):
            self.add(row, "review", "NAME_SCRIPT_MISMATCH", "name", "Japanese kana in an international card name", row["name"],
                     exceptions="Intentional Japanese-language decorative cards may exist; require exact regional printing evidence.")
        if blank(row["illustrator"]):
            self.add(row, "coverage", "ILLUSTRATOR_ABSENT", "illustrator", "No credited artist available for artist search", None,
                     "Use card's exact TCGdex/official printed credit where present.", "Basic Energy, uncredited artwork and some historic promos may omit the credit.")
        if blank(row["rarity_designation"]):
            self.add(row, "coverage", "RARITY_ABSENT", "rarity_designation", "No source rarity designation", None,
                     "Compare official rarity legend for this release.", "No-rarity Japanese early prints, decks, energy and promos can be intentional.")
        if row["regulation_mark"] is not None and not re.fullmatch(r"[A-Z]", row["regulation_mark"]):
            self.add(row, "review", "REGULATION_MARK_SHAPE", "regulation_mark", "Unexpected mark shape", row["regulation_mark"],
                     exceptions="Legacy records predate regulation marks; absence is legitimate.")
        self.check_malie(row, base, crosswalk)
        # Nil finish is the normal base representation. Rarity and finish are separate.
        suffix = row["id"].split("__", 1)[1] if "__" in row["id"] else None
        if suffix and not synthetic(row) and row["foil_type"] and suffix != row["foil_type"]:
            self.add(row, "review", "FINISH_ID_TEXT_MISMATCH", "foil_type", "Variant suffix differs from persisted finish label", [suffix, row["foil_type"]],
                     "Compare exact source variant, correction index and display finish resolver.", "Legacy display labels, ordering and JP correction can be intentional; not a rarity/foil assumption.")
        details = {}
        for typ in TYPES:
            field = typ + "_details_json"
            try:
                value = json_value(row[field])
            except (TypeError, ValueError):
                self.add(row, "error", "INVALID_JSON", field, "Detail JSON fails to parse", None)
                value = None
            if value is not None and not isinstance(value, dict):
                self.add(row, "error", "DETAIL_SHAPE", field, "Expected detail object", type(value).__name__)
                value = None
            if typ != category and value is not None:
                self.add(row, "error", "CATEGORY_DETAIL_MISMATCH", field, "Non-category detail payload exists", list(value))
            details[typ] = value
        d = details.get(category)
        if category in TYPES and d is None:
            self.add(row, "error", "CATEGORY_DETAIL_ABSENT", category+"_details_json", "Category detail payload missing")
            d = {}
        if d is None:
            d = {}
        self.check_details(row, d, category)
        rules = self.check_rules(row, d, category)
        self.check_price(row, prices.get(row["id"]))
        return d, rules

    def check_malie(self, row, base, crosswalk):
        if row["language"].split("-",1)[0] in ("it","en","fr","es","de","pt") and base in crosswalk:
            expected_name, expected_arch = crosswalk[base]
            if expected_name != row["deck_limit_id"]:
                self.add(row, "review", "MALIE_GUARD_REJECTED", "deck_limit_id", "Exact source crosswalk has a different canonical name", [expected_name, row["deck_limit_id"]],
                         "Check canonical English identity before assigning any archetype.", "Guard intentionally rejects uncertain joins; never bypass it.")
            elif row["archetype_id"] != expected_arch:
                self.add(row, "review" if synthetic(row) else "error",
                         "MALIE_DERIVED_ARC_UNAVAILABLE" if synthetic(row) else "MALIE_ARC_MISMATCH",
                         "archetype_id", "Guarded pinned crosswalk differs", [expected_arch, row["archetype_id"]],
                         "Check inherited base metadata during deterministic Dex import." if synthetic(row) else
                         "Re-run deterministic guarded crosswalk enrichment.",
                         "Derived variants are not source catalog failures; preserve imported identity and ownership." if synthetic(row) else "")
            else:
                self.scope_stats[row["language"]]["malie_exact_variants"] += 1
        if row["archetype_id"]:
            self.scope_stats[row["language"]]["archetyped_variants"] += 1
        # Older TCGL families and JP have no universal crosswalk, absence is not an error.

    def types_check(self, row, vals, field, nonempty=False):
        if not isinstance(vals, list) or (nonempty and not vals):
            self.add(row, "error" if not isinstance(vals,list) else "review", "ENERGY_TYPES_SHAPE", field, "Expected energy types array" + (" with at least one type" if nonempty else ""), vals,
                     exceptions="Zero attack cost is valid; some historical source data lacks a typed field.")
            return
        if any(not isinstance(x,str) or x not in ENERGY for x in vals):
            self.add(row, "error", "ENERGY_TYPE_INVALID", field, "EnergyType decoder would not recognize value", vals)
        elif "unknown" in vals:
            self.add(row, "review", "ENERGY_TYPE_UNKNOWN", field, "Source mapper produced unknown EnergyType", vals,
                     exceptions="Historical special rules may not map to a normal energy icon.")

    def check_details(self, row, d, category):
        if category == "pokemon":
            hp = d.get("hp")
            if hp is None:
                self.add(row, "review", "HP_ABSENT", "pokemon.hp", "Source has no HP", hp,
                         exceptions="Split cards and historical special forms can omit HP on one half; verify exact card.")
            elif not integer(hp) or hp < 0:
                self.add(row, "error", "HP_INVALID", "pokemon.hp", "HP must be a nonnegative integer", hp)
            elif hp == 0 or hp > 500 or hp % 10:
                self.add(row, "review", "HP_UNUSUAL", "pokemon.hp", "Unusual printed HP; not a format assertion", hp,
                         exceptions="Special promos, oversized/joke cards and split cards may legitimately depart from ordinary HP.")
            self.types_check(row, d.get("types", []), "pokemon.types", True)
            if blank(d.get("stage")) and blank(d.get("stageText")):
                self.add(row, "coverage", "STAGE_ABSENT", "pokemon.stage", "No source stage metadata", None,
                         exceptions="Historic mechanics, special split/legend cards and source omissions; verify exact card.")
            ret = d.get("retreatCost")
            if ret is not None and (not integer(ret) or ret < 0):
                self.add(row, "error", "RETREAT_INVALID", "pokemon.retreatCost", "Retreat must be nonnegative integer", ret)
            dex = d.get("dexIDs", [])
            if not isinstance(dex, list) or any(not integer(x) or x <= 0 for x in dex):
                self.add(row, "error", "DEX_IDS_INVALID", "pokemon.dexIDs", "Dex IDs must be positive integers", dex)
            elif not dex:
                self.add(row, "coverage", "DEX_IDS_ABSENT", "pokemon.dexIDs", "No source species key; cannot link Pokédex safely", None,
                         "Enrich using official exact identity or guarded source mapping; not name guessing.", "Source never declared dexId, trainer-like cards or special historical printing.")
            elif len(dex) != len(set(dex)) or dex != sorted(dex):
                self.add(row, "review", "DEX_IDS_NOT_CANONICAL", "pokemon.dexIDs", "Expected sorted unique dexIDs", dex)
            for field in ("weakness","resistances"):
                value = d.get(field)
                if value is None:
                    continue
                groups = [value] if field == "weakness" else value
                if not isinstance(groups, list) or any(not isinstance(g,dict) for g in groups):
                    self.add(row,"error","WEAKNESS_RESISTANCE_SHAPE", "pokemon."+field,"Expected typed weakness object(s)",value)
                    continue
                for item in groups:
                    self.types_check(row,item.get("types"),"pokemon."+field+".types",True)
                    if item.get("amount") is not None and not integer(item["amount"]):
                        self.add(row,"error","WEAKNESS_RESISTANCE_AMOUNT","pokemon."+field+".amount","Amount should be integer",item["amount"])
        elif category == "trainer":
            subtype = d.get("subtype")
            if subtype not in TRAINER:
                self.add(row, "error", "TRAINER_SUBTYPE_INVALID", "trainer.subtype", "Unexpected TrainerSubtype", subtype)
            elif subtype == "unknown":
                self.add(row, "review", "TRAINER_SUBTYPE_UNKNOWN", "trainer.subtype", "Subtype not recognized by mapper", d.get("rawSubtype"),
                         exceptions="Pre-Supporter trainer, fossil, stadium or historical subtype may legitimately be unclassified.")
        elif category == "energy":
            kind = d.get("kind")
            if not isinstance(kind, dict) or set(kind) not in ({"basic"},{"special"},{"unknown"}):
                self.add(row, "error", "ENERGY_KIND_INVALID", "energy.kind", "Expected EnergyCardKind tagged object", kind)
            elif "unknown" in kind:
                self.add(row, "review", "ENERGY_KIND_UNKNOWN", "energy.kind", "Basic/special classification unresolved; deck limit depends on it", kind,
                         "Use exact source energy category and name metadata, never assume basic.", "Historic promotional/special and incomplete upstream records.")

    def check_rules(self, row, d, category):
        try:
            rules = json_value(row["rules_json"])
            marks = json_value(row["rule_marks_json"])
        except (ValueError,TypeError):
            self.add(row, "error", "RULE_JSON_INVALID", "rules", "Invalid rules or marks JSON")
            return []
        if not isinstance(marks, list):
            self.add(row,"error","RULE_MARKS_SHAPE","rule_marks_json","Expected array",type(marks).__name__)
        else:
            for mark in marks:
                if not isinstance(mark,dict) or len(mark)!=1 or next(iter(mark)) not in MARKS:
                    self.add(row,"error","RULE_MARKS_TAG","rule_marks_json","Unknown CardRuleMark Codable tag",mark)
        if not isinstance(rules,list):
            self.add(row,"error","RULES_SHAPE","rules_json","Expected array",type(rules).__name__)
            return []
        attacks = abilities = effects = 0
        for i, block in enumerate(rules):
            if not isinstance(block,dict) or len(block)!=1 or next(iter(block)) not in RULES:
                self.add(row,"error","RULE_BLOCK_TAG","rules."+str(i),"Unknown CardRuleBlock tag",block)
                continue
            tag,box = next(iter(block.items()))
            p=box.get("_0") if isinstance(box,dict) else None
            if not isinstance(p,dict):
                self.add(row,"error","RULE_BLOCK_SHAPE","rules."+str(i),"Expected tagged Codable _0 payload",box)
                continue
            if tag in ("attack","ability") and blank(p.get("name")):
                self.add(row,"error","RULE_NAME_EMPTY",f"rules.{i}.name","Required rule name missing",p.get("name"))
            if tag == "attack":
                attacks += 1
                self.types_check(row,p.get("cost",[]),f"rules.{i}.cost")
                damage=p.get("damage")
                if damage is not None:
                    if not isinstance(damage,dict) or not field_shape(damage,"amount",int) or not field_shape(damage,"rawValue",str):
                        self.add(row,"error","DAMAGE_INVALID",f"rules.{i}.damage","Invalid Codable CardDamage payload",damage)
                    elif isinstance(damage.get("amount"),int) and damage["amount"] < 0:
                        self.add(row,"review","DAMAGE_NEGATIVE",f"rules.{i}.damage","Negative damage amount",damage,exceptions="Unusual attack effect; compare printed raw damage.")
            if tag == "ability":
                abilities += 1
                if blank(p.get("text")):
                    self.add(row,"review","ABILITY_TEXT_EMPTY",f"rules.{i}.text","Named ability has no effect text",None)
            if tag in ("textBox","reminder","unknown") and blank(p.get("kind")):
                self.add(row,"error","RULE_TEXTBOX_KIND",f"rules.{i}.kind","Text box missing required kind",p.get("kind"))
            if tag=="textBox" and p.get("kind")=="effect" and not blank(p.get("text")):
                effects += 1
            if row["language"] in INT_LANG and any(KANA.search(p.get(k,"") or "") for k in ("text","name")):
                self.add(row,"review","RULE_SCRIPT_MISMATCH",f"rules.{i}","Japanese kana in international rules field",p.get("text") or p.get("name"),
                         exceptions="Intentional Japanese decorative text; compare source and declared locale.")
            if row["language"]=="it-IT" and ENGLISH_CLAUSE.search(p.get("text","") or ""):
                self.add(row,"review","RULE_ENGLISH_CLAUSE",f"rules.{i}.text","English gameplay phrase in IT card text",p.get("text"),
                         "Check IT source; use explicit EN fallback if necessary.", "Quotes and source-declared fallback can be legitimate; not a language classifier.")
        if category == "pokemon" and attacks+abilities==0:
            self.add(row,"review","POKEMON_GAMEPLAY_ABSENT","rules","No attack or ability present",len(rules),
                     "Resolve exact card source; prefer verified English fallback, not guessed moves.",
                     "Some split LEGEND/V-UNION halves and special promos have no attacks/abilities; source omission vs legitimate design must be distinguished.")
        if category=="trainer" and effects==0:
            self.add(row,"review","TRAINER_EFFECT_ABSENT","rules","No nonempty effect block",len(rules),
                     "Compare exact Trainer text in IT/EN/JP sources; map historical subtype consistently.",
                     "Legacy technical machines can encode their effect as attack, some novelty cards lack conventional effect.")
        if category=="energy" and isinstance(d.get("kind"),dict) and "special" in d["kind"] and effects==0:
            self.add(row,"review","SPECIAL_ENERGY_EFFECT_ABSENT","rules","Special Energy has no effect block",len(rules),
                     exceptions="Basic Energy is explicitly excluded. Verify historical custom rule layouts.")
        return rules

    def check_price(self,row,price):
        lang = row["language"]
        if price is None:
            self.scope_stats[lang]["no_price_cache_variant"] += 1
            return
        self.scope_stats[lang]["price_cache_variant"] += 1
        self.scope_stats[lang]["price_source_"+str(price["source_provider"])]+=1
        if not price.get("refreshed_at"):
            self.scope_stats[lang]["price_cache_without_refresh_timestamp"]+=1
        if price["language"] != lang:
            self.add(row,"error","PRICE_LANGUAGE_MISMATCH","card_pricing.language","Pricing key matches ID but language differs",price["language"])
        try:
            entries=json_value(price["entries_json"])
        except (ValueError,TypeError):
            entries=None
        if not isinstance(entries,list):
            self.add(row,"error","PRICE_ENTRIES_SHAPE","card_pricing.entries_json","Invalid price entry array")
            return
        markets=set()
        for e in entries:
            if not isinstance(e,dict) or e.get("market") not in {"cardmarket","tcgPlayer"}:
                self.add(row,"error","PRICE_MARKET_SHAPE","card_pricing.entries_json","Unknown market entry",e)
                continue
            m=e["market"]; markets.add(m)
            expected="EUR" if m=="cardmarket" else "USD"
            if e.get("currencyCode")!=expected:
                self.add(row,"review","PRICE_CURRENCY_MISMATCH","card_pricing.currencyCode","Unexpected market currency",e.get("currencyCode"))
            for k in PRICE_FIELDS:
                n=e.get(k)
                if n is not None and (type(n) not in (int,float) or n<0):
                    self.add(row,"error","PRICE_INVALID_AMOUNT","card_pricing."+k,"Negative or nonnumeric price",n)
        for m in markets:
            self.scope_stats[lang]["price_market_"+m] += 1
        for provider, col in (("cm","cardmarket_product_ids_json"),("ct","cardtrader_blueprint_ids_json")):
            if col not in price or price[col] is None:
                continue
            try: mapping=json_value(price[col])
            except (ValueError,TypeError): mapping=None
            if provider=="cm" and mapping=="unverified-printing":
                self.scope_stats[lang]["cardmarket_unverified_printing"]+=1
                self.add(row,"review","MARKET_IDENTITY_UNVERIFIED","card_pricing."+col,
                         "Provider price/printing association explicitly quarantined",
                         remedy="Corroborate exact product and stamp with independent source; never guess a replacement.")
                continue
            if not isinstance(mapping,dict):
                self.add(row,"error","MARKET_MAP_SHAPE","card_pricing."+col,"Expected exact mapping JSON dictionary")
                continue
            # Previous app encoded both markets in the original CM column. Current
            # RecordMappers.domain decodes [String:Int] and returns [:] on error:
            # valid nested IDs are lost, not intrinsically malformed IDs.
            if col=="cardmarket_product_ids_json" and set(mapping)<= {"cardmarket","cardTrader"} and mapping and all(isinstance(v,dict) for v in mapping.values()):
                self.scope_stats[lang]["legacy_nested_market_map_variants"]+=1
                self.add(row,"error","MARKET_MAP_LEGACY_NESTED","card_pricing."+col,
                         "Legacy nested markets are incompatible with current [String:Int] decoder; fallback becomes empty",
                         {k:len(v) for k,v in mapping.items()},
                         "Provide deterministic compatibility decoding or regenerate/invalidate only price cache; verify exact IDs and preserve catalog/ownership.")
                continue
            if mapping:
                self.scope_stats[lang]["nonempty_exact_map_"+provider]+=1
            for key, val in mapping.items():
                if not integer(val) or val<=0:
                    self.add(row,"error","MARKET_ID_INVALID","card_pricing."+col,"Provider product/blueprint id must be positive integer",[key,val])
                if "_"+lang not in key:
                    self.add(row,"review","MARKET_MAP_LANGUAGE_KEY","card_pricing."+col,"Mapping key not scoped to exact printed language",key,
                             exceptions="Legacy price mapping might use a source key; check resolver contract.")
            if row["id"] in mapping and integer(mapping[row["id"]]) and mapping[row["id"]]>0:
                self.scope_stats[lang]["exact_current_variant_"+provider]+=1

    def physical_inventory(self, db, catalog):
        db.row_factory=sqlite3.Row
        db.execute("PRAGMA query_only=ON")
        db.execute("BEGIN")
        quick=[r[0] for r in db.execute("PRAGMA quick_check")]
        foreign=sum(1 for _ in db.execute("PRAGMA foreign_key_check"))
        self.evidence.update({"quick_check":quick,"foreign_key_violations":foreign,
                          "migrations":[r[0] for r in db.execute("select identifier from grdb_migrations order by identifier")]})
        if quick != ["ok"] or foreign:
            self.add({},"error","SQLITE_INTEGRITY","database","Database integrity or foreign key violation", [quick,foreign])
        sets={(r["language"],r["code"]):dict(r) for r in db.execute("select * from card_set order by language,code")}
        series={r["id"]:dict(r) for r in db.execute("select * from series order by id")}
        prices={r["variant_id"]:dict(r) for r in db.execute("select * from card_pricing")}
        crosswalk=catalog_layout.read(catalog.parent/"Resources/malie-reprints-v1.json")
        index=catalog_layout.read(catalog/"index.json")
        self.evidence["catalog_revision"]=index["revision"]
        self.evidence["complete_global_catalog"]=index["completeGlobalCatalog"]
        self.evidence["malie_crosswalk_entries"]=len(crosswalk)
        self.evidence["malie_crosswalk_sha256"]=hashlib.sha256((catalog.parent/"Resources/malie-reprints-v1.json").read_bytes()).hexdigest()
        # Compare actual rows against checked-in qualified snapshot; no duplicate snapshot copy.
        bundled={}
        bundle_fields={}
        for entry in index["paper"]["sets"]:
            doc=catalog_layout.verified(catalog,entry["file"])
            key=(doc["language"],doc["setCode"])
            bundled[key]={c["id"] for c in doc["cards"]}
            for c in doc["cards"]:
                bundle_fields[(key[0],c["id"])]={
                    k:hashlib.sha256(canonical(c.get(k)).encode()).hexdigest() for k in BUNDLE_FIELDS}
        self.evidence["bundle_compared_fields"]=BUNDLE_FIELDS
        self.evidence["bundled_paper_shards"]=len(bundled)
        self.evidence["bundled_paper_variants"]=sum(map(len,bundled.values()))
        by_set=C.defaultdict(list)
        by_print=C.defaultdict(list)
        by_archetype=C.defaultdict(list)
        by_number=C.defaultdict(list)
        by_market=C.defaultdict(list)
        seen_ids=set()
        actual_public=C.defaultdict(set)
        for record in db.execute("select * from pokemon_card order by language,set_code,id"):
            row=dict(record)
            self.stats["physical_variants"]+=1
            by_set[(row["language"],row["set_code"])].append(row)
            seen_ids.add(row["id"])
            if not synthetic(row):
                actual_public[(row["language"],row["set_code"])].add(row["id"])
                expected_fields=bundle_fields.get((row["language"],row["id"]))
                if expected_fields is not None:
                    changed=[]
                    for field in BUNDLE_FIELDS:
                        try:
                            value=json_value(row[field]) if field.endswith("_json") else row[field]
                        except (ValueError,TypeError):
                            value=None
                        if hashlib.sha256(canonical(value).encode()).hexdigest()!=expected_fields[field]:
                            changed.append(field)
                    if changed:
                        self.scope_stats[row["language"]]["bundle_metadata_diff_variants"]+=1
                        self.add(row,"review","BUNDLE_METADATA_DIFF","metadata","Current DB metadata differs from SHA-verified embedded exact-ID record",changed,
                                 "Check source revision and deterministic refresh/corrections, not raw string replacement.",
                                 "Newer sync, updated credits/card text and corrected variants can legitimately differ.")
            d,rules=self.paper_card(row,sets,crosswalk,prices)
            # Keep compact fingerprints, not another copy of the entire game data.
            try:
                marks=json_value(row["rule_marks_json"])
            except (ValueError,TypeError):
                marks=None
            sig=hashlib.sha256(canonical([row["card_type"],d,rules,marks]).encode()).hexdigest()
            by_print[identity(row)].append((row,sig))
            by_number[(row["language"],row["set_code"],row["collector_number_numerator"])].append(row)
            if row["archetype_id"]:
                # HP/type differences across the same verified family are candidates,
                # not proof: special card layouts or source omissions can differ.
                types=d.get("types",[])
                shape=(row["card_type"],d.get("hp") if integer(d.get("hp")) else None,
                       tuple(sorted(x for x in types if isinstance(x,str))) if isinstance(types,list) else (),
                       d.get("stage") if isinstance(d.get("stage"),str) else None)
                by_archetype[(row["language"],row["archetype_id"])].append((row,shape))
            p=prices.get(row["id"])
            if p:
                for col in ("cardmarket_product_ids_json","cardtrader_blueprint_ids_json"):
                    try: mapping=json_value(p.get(col)) or {}
                    except (ValueError,TypeError): mapping={}
                    if isinstance(mapping,dict) and integer(mapping.get(row["id"])):
                        by_market[(col,row["language"],mapping[row["id"]])].append(row)
        for key,group in by_print.items():
            lng=key[0]
            self.scope_stats[lng]["browser_printings"]+=1
            if any(r["id"] in prices for r,_ in group):
                self.scope_stats[lng]["browser_printings_with_cached_price_record"]+=1
            if any(not synthetic(r) for r,_ in group):
                self.scope_stats[lng]["public_browser_printings"]+=1
            signatures={sig for _,sig in group}
            if len(signatures)>1:
                for row,sig in group:
                    self.add(row,"review","SAME_PRINT_GAMEPLAY_DIVERGENCE","rules","Rows grouped into one browsing printing have different serialized gameplay fingerprints",sig[:12],
                             "Compare exact source variant records; preserve ownership and separate genuinely distinct mechanics.",
                             "Flavor text, dex IDs, localized text or historical source differences can change fingerprint; compare semantic rules, not hash alone.")
            finishes=C.defaultdict(list)
            for row,sig in group:
                if not synthetic(row):
                    finishes[norm(row["foil_type"]) or "normal"].append(row)
            for finish,rows in finishes.items():
                if len(rows)>1:
                    for row in rows:
                        self.add(row,"review","SAME_PRINT_FINISH_DUPLICATE","foil_type",f"{len(rows)} public rows share normalized finish within a browsing printing",finish,
                                 "Check source explicit variants/alias policy; no deletion by label.",
                                 "Distinct stamps, alternate image/credit, historical aliases can share finish. Do not equate foil with variant.")
        for key,rows in by_number.items():
            ids={r["functional_card_id"] for r in rows if not synthetic(r)}
            if len(ids)>1:
                for row in rows:
                    self.add(row,"review","COLLECTOR_NUMBER_MULTIPLE_IDENTITIES","collector_number_numerator","One exact-language set/number has multiple functional identities",len(ids),
                             "Verify official numbered checklist and preserve genuine variant artwork.", "Some promo/checklist sets intentionally reuse numbers; IDs and artwork can differ.")
        for key,group in by_archetype.items():
            kinds={r["card_type"] for r,_ in group}
            hp_types={(shape[1],shape[2]) for _,shape in group if shape[0]=="pokemon" and shape[1] is not None and shape[2]}
            if len(kinds)>1 or len(hp_types)>1:
                for row,shape in group:
                    self.add(row,"review","ARCHETYPE_MECHANICS_CONFLICT","archetype_id","Same upstream family has multiple nonempty HP/type shapes or categories",shape,
                             "Validate Malie family and exact official rules; do not merge on name.",
                             "Upstream errata, special halves or reprints with missing details; flag only evidence, no automatic repair.")
        for (col,lang,marketid),rows in by_market.items():
            if len({(r["set_code"],r["collector_number_numerator"]) for r in rows})>1:
                for row in rows:
                    self.add(row,"review","MARKET_ID_MULTI_PRINTING","card_pricing."+col,"One exact market id maps to more than one set/number",marketid,
                             "Verify Cardmarket idProduct / CardTrader blueprint with exact expansion, language, number and finish.",
                             "Merged reprints or aliases may legitimately share market id; never infer exact ids from name.")
        all_sets=set(sets)|set(by_set)|set(bundled)
        for key in sorted(all_sets):
            s=sets.get(key); rows=by_set.get(key,[])
            lang,code=key
            pseudo={"language":lang,"set_code":code}
            nums={r["collector_number_numerator"] for r in rows if not synthetic(r)}
            expected=max(s["records_count"],s["total_count"]) if s else None
            self.scope_stats[lang]["sets"]+=int(s is not None)
            self.scope_stats[lang]["distinct_set_numbers"]+=len(nums)
            empty=not nums
            delta=expected-len(nums) if expected is not None else None
            if s:
                if s["series_id"] not in series:
                    self.add(pseudo,"error","SET_SERIES_ORPHAN","series_id","Missing declared series",s["series_id"])
                for fld in ("name","abbreviation"):
                    if blank(s[fld]):
                        self.add(pseudo,"error","SET_FIELD_EMPTY",fld,"Mandatory set field blank")
                if not s["release_date"]:
                    self.add(pseudo,"coverage","SET_RELEASE_DATE_ABSENT","release_date","No source date")
                elif not re.match(r"^\d{4}-\d{2}-\d{2}",s["release_date"]):
                    self.add(pseudo,"review","SET_DATE_SHAPE","release_date","Non-ISO release date",s["release_date"])
                if expected<0:
                    self.add(pseudo,"error","SET_COUNT_NEGATIVE","records_count","Negative catalogue set count",expected)
                elif empty and expected>0:
                    self.add(pseudo,"coverage","SET_ROSTER_EMPTY","cards","Set metadata exists but no public card rows",expected,
                             "Resolve provider-declared missing roster via exact official archive; do not invent entries.",
                             "Pinned snapshot deliberately scoped; provider-declared structural gaps are not an app crash.")
                elif delta>0:
                    self.add(pseudo,"coverage","SET_BELOW_DECLARED_COUNT","cards","Distinct exact numerator count below max source count",{"actual":len(nums),"expected":expected},
                             "Compare official checklist and TCGdex roster before adding missing numbers.",
                             "Provider count includes alternate printings or secret rares; not proof of missing individual cards.")
            if s and not empty:
                self.scope_stats[lang]["nonempty_sets"]+=1
            missing=bundled.get(key,set())-actual_public[key]; extra=actual_public[key]-bundled.get(key,set())
            for id_ in sorted(missing):
                self.add({**pseudo,"id":id_},"review","BUNDLE_ID_NOT_IN_DB","id","Exact qualified public ID present in verified embedded snapshot but absent from current DB",id_,
                         "Check catalog revision, update sync, intentional corrections.", "Bundle is a scoped snapshot, not global reference; corrected aliases can be absent intentionally.")
            for id_ in sorted(extra):
                self.add({**pseudo,"id":id_},"coverage","DB_ID_NOT_IN_BUNDLE","id","Public DB ID absent from versioned snapshot",id_,
                         "Compare sync revision and regenerate qualified snapshot if expected.", "Newer sync and source revisions can add valid cards.")
            self.sets.append({"scope":"paper","language":lang,"set_code":code,"series":s["series_id"] if s else "",
                              "name":s["name"] if s else "", "release_date":s["release_date"] if s else "",
                              "sort_order":s["sort_order"] if s else None,"declared":expected,
                              "public_variants":sum(not synthetic(r) for r in rows),"distinct_numbers":len(nums),
                              "browser_printings":len({identity(r) for r in rows}),"derived_variants":sum(synthetic(r) for r in rows),
                              "declared_minus_numbers":delta,"bundle_missing_ids":len(missing),"bundle_extra_ids":len(extra),
                              "first_number":min(nums,key=natural) if nums else "", "last_number":max(nums,key=natural) if nums else ""})
        self.evidence["orphan_price_cache_ids"]=len(set(prices)-seen_ids)
        for id_ in sorted(set(prices)-seen_ids):
            p=prices[id_]
            self.add({"language":p["language"],"id":id_},"review","PRICE_ORPHAN","card_pricing.variant_id","Cached price has no matching local catalog card",id_,
                     "Invalidate obsolete cache by identity rather than deleting card data.", "Stale cache from removed/renamed alias may be retained.")
        for key,rows in sorted(by_set.items()):
            for row in sorted(rows,key=lambda r:(natural(r["collector_number_numerator"]),r["id"])):
                self.inventory.append(dict(zip(META_COLS,["paper",row["language"],row["set_code"],row["id"],
                    printable(row),row["name"],row["card_type"],row["collector_number_numerator"],row["rarity_designation"],
                    row["foil_type"],row["source_provider"],row["archetype_id"],synthetic(row),
                    self.by_entity[("paper",row["language"],row["set_code"],row["id"])]])))
        self.evidence["materialized_languages"]=sorted(set(k[0] for k in sets))
        supported={"it-IT","en-US","fr-FR","de-DE","es-ES","pt-BR","ja-JP","ko-KR","zh-TW"}
        self.evidence["supported_copy_languages_not_materialized"]=sorted(supported-set(k[0] for k in sets))
        self.evidence["db_public_id_parity"]={
            "missing_from_db":sum(len(bundled.get(k,set())-actual_public[k]) for k in all_sets),
            "extra_in_db":sum(len(actual_public[k]-bundled.get(k,set())) for k in all_sets)}
        db.rollback()

    def pocket_inventory(self,catalog):
        index=catalog_layout.read(catalog/"index.json")["pocket"]
        self.evidence["pocket_sources"]=index["sources"]
        for entry in index["sets"]:
            doc=catalog_layout.verified(catalog,entry["file"])
            code=doc["code"]; rows=doc["cards"]; seen=set()
            pseudo={"language":"it+en","code":code}
            if len(rows)!=entry["cardCount"]:
                self.add(pseudo,"error","POCKET_SET_COUNT_MISMATCH","cards","Verified shard count differs from index",len(rows),scope="pocket")
            if blank(doc.get("name")) or blank(doc.get("englishName")):
                self.add(pseudo,"error","POCKET_SET_NAME_EMPTY","name","Missing localized/EN set name",scope="pocket")
            for r in rows:
                n=r.get("number"); kind=r.get("cardType"); pid=f"{code}:{n}"
                row={"language":"it+en","set_code":code,"id":pid,"card_type":kind}
                def issue(sev,rule,field,why,value=None,except_=""):
                    self.add(row,sev,rule,field,why,value,
                             "Verify exact Pocket roster and localized card metadata, never join to paper IDs.",except_,scope="pocket")
                if not integer(n):
                    issue("error","POCKET_NUMBER_INVALID","number","Digital identity must be an integer",n)
                elif n<=0:
                    # Independent roster explicitly uses signed animation entries;
                    # PocketCard.id is Int and does not impose positive cardinality.
                    issue("coverage","POCKET_NONPOSITIVE_SOURCE_ID","number","Source-signed digital identity",n,
                          "Independent animated variants use signed IDs; number is not necessarily a printed collector number.")
                if n in seen:
                    issue("error","POCKET_DUPLICATE_NUMBER","number","Repeated digital collector number",n)
                seen.add(n)
                for k in ("name","englishName"):
                    if blank(r.get(k)):
                        issue("error","POCKET_NAME_EMPTY",k,"Missing display name")
                if kind is None:
                    issue("coverage","POCKET_CATEGORY_ABSENT","cardType","No extra source category; gameplay model incomplete")
                if not r.get("rarity"):
                    issue("coverage","POCKET_RARITY_ABSENT","rarity","No declared digital rarity")
                if kind=="pokemon":
                    hp=r.get("health")
                    if not integer(hp) or hp<=0:
                        issue("review","POCKET_HP_ABSENT_INVALID","health","Missing or invalid Pokémon HP",hp,"Verify source and card type.")
                    if blank(r.get("stage")):
                        issue("coverage","POCKET_STAGE_ABSENT","stage","Missing source stage")
                    if r.get("element") not in ENERGY:
                        issue("review","POCKET_TYPE_UNKNOWN","element","Missing or unknown digital type",r.get("element"))
                    ret=r.get("retreatCost")
                    if ret is not None and (not integer(ret) or ret<0):
                        issue("error","POCKET_RETREAT_INVALID","retreatCost","Invalid retreat",ret)
                if KANA.search(r.get("name") or ""):
                    issue("review","POCKET_IT_NAME_SCRIPT","name","Kana in Italian display name",r["name"],"Shared names can be valid; check source.")
                # Pocket bundle model deliberately does not expose gameplay effects or pricing;
                # record as scope-level architectural coverage, not false per-card errors.
                self.inventory.append(dict(zip(META_COLS,["pocket","it+en",code,pid,pid,r.get("name"),kind,n,r.get("rarity"),
                    None,"bundledPocketRoster",None,False,self.by_entity[("pocket","it+en",code,pid)]])))
                self.stats["pocket_cards"]+=1
                self.scope_stats["Pocket IT+EN"]["digital_"+str(kind)]+=1
            self.sets.append({"scope":"pocket","language":"it+en","set_code":code,"series":doc.get("series"),"name":doc.get("name"),
                "release_date":doc.get("releaseDate"),"declared":entry["cardCount"],"distinct_numbers":len(seen),"public_variants":len(rows),
                "declared_minus_numbers":entry["cardCount"]-len(seen),"first_number":min(seen) if seen else "", "last_number":max(seen) if seen else ""})
        self.scope_stats["Pocket IT+EN"]["sets"]=len(index["sets"])
        self.evidence["pocket_fields_not_in_model"]=["attacks","abilities","effects","illustrator","market pricing","physical ownership","physical archetype"]

    def corroborate_japanese(self,path):
        data=json.loads(path.read_bytes())
        by_code={r["code"]:r for r in data["sets"]}
        empty={r["set_code"] for r in self.sets if r["scope"]=="paper" and r["language"]=="ja-JP" and r["distinct_numbers"]==0 and (r["declared"] or 0)>0}
        result=[]
        for code in sorted(empty):
            prior=by_code.get(code)
            result.append({"set":code,"prior_status":prior.get("status") if prior else "not_audited",
                           "roster_count":prior.get("rosterCount") if prior else None,
                           "source":prior.get("roster") if prior else None,
                           "reason":prior.get("reason") if prior else None,
                           "text_source":prior.get("text") if prior else None,
                           "text_count":prior.get("textCount") if prior else None,
                           "coverage":prior.get("coverage") if prior else None})
        coverage=C.Counter()
        for row in result: coverage.update(row.get("coverage") or {})
        self.evidence["prior_japanese_empty_set_check"]={"candidate_text_coverage":dict(coverage),"sha256":hashlib.sha256(path.read_bytes()).hexdigest(),
            "public_revision":data.get("publicRevision"),"counts":dict(C.Counter(r["prior_status"] for r in result)),
            "sets":result,"limitation":"Prior alternate roster confirms candidate identity only; roster-only or missing gameplay cannot establish safe import."}

    def corroborate_pocket(self,path):
        data=json.loads(path.read_bytes())
        actual={r["set_code"]:r["distinct_numbers"] for r in self.sets if r["scope"]=="pocket"}
        self.evidence["prior_pocket_comparison"]={"sha256":hashlib.sha256(path.read_bytes()).hexdigest(),
            "independent":data["independent"],"source_counts":data["tcgdex"],
            "per_set_count_differences":{k:actual.get(k,0)-data["per_set"].get(k,0) for k in sorted(actual.keys()|data["per_set"].keys()) if actual.get(k,0)!=data["per_set"].get(k,0)}}

    def probe(self,limit,out):
        """One serial, bounded pass, deterministic sample per issue class and language.
        No raw source prose retained. Stop on 403 or 429; no retries or bypass.
        """
        target_codes=("SET_ORPHAN_CARD","SET_ROSTER_EMPTY","POKEMON_GAMEPLAY_ABSENT","TRAINER_EFFECT_ABSENT",
                      "ENERGY_KIND_UNKNOWN","HP_ABSENT","RULE_ENGLISH_CLAUSE","DEX_IDS_ABSENT")
        requests=[]
        # Prioritize the independently consequential missing set.
        for code in target_codes:
            for lang in ("it-IT","ja-JP"):
                matches=[i for i in self.issues if i["code"]==code and i["scope"]=="paper" and i["language"]==lang
                         and ("__dex_" not in i["card_id"])]
                if not matches: continue
                chosen=sorted(matches,key=lambda i:(i["set"],i["card_id"]))[0]
                locale=lang[:2]
                if code in ("SET_ORPHAN_CARD","SET_ROSTER_EMPTY"):
                    resource="sets/"+urllib.parse.quote(chosen["set"],safe="")
                else:
                    base=chosen["card_id"].split("_"+lang,1)[0]
                    resource="cards/"+urllib.parse.quote(base,safe="")
                for l in ([locale,"en"] if locale=="it" and code not in ("SET_ROSTER_EMPTY",) else [locale]):
                    req=(l,resource,code)
                    if req not in requests: requests.append(req)
        results=[]
        for locale,resource,code in requests[:limit]:
            url=f"https://api.tcgdex.net/v2/{locale}/{resource}"
            result={"url":url,"issue":code}
            try:
                request=urllib.request.Request(url,headers={"User-Agent":"PokeTrainerLab metadata audit/1","Accept":"application/json"})
                with urllib.request.urlopen(request,timeout=12) as response:
                    raw=response.read(2*1024*1024+1)
                    if len(raw)>2*1024*1024: raise ValueError("metadata response too large")
                d=json.loads(raw)
                result.update(status="ok",sha256=hashlib.sha256(raw).hexdigest(),
                    id=d.get("id"),name=d.get("name"),category=d.get("category"),hp=d.get("hp"),
                    trainerType=d.get("trainerType"),energyType=d.get("energyType"),
                    types=d.get("types"),dexId=d.get("dexId"),illustrator=d.get("illustrator"),
                    attacks=len(d.get("attacks") or []),abilities=len(d.get("abilities") or []),
                    hasEffect=bool(d.get("effect")),cards_count=len(d.get("cards") or []),cardCount=d.get("cardCount"),
                    hasCardsField="cards" in d)
            except urllib.error.HTTPError as error:
                result.update(status="http_error",http=error.code)
                results.append(result)
                if error.code in (403,429): break
                time.sleep(.5)
                continue
            except (OSError,ValueError) as error:
                result.update(status="inconclusive",error=type(error).__name__)
            results.append(result)
            (out/"probe-progress.json").write_text(json.dumps(results,ensure_ascii=False,indent=2)+"\n")
            time.sleep(.5)
        self.evidence["bounded_tcgdex_probes"]=results

    def write(self,out):
        out.mkdir(parents=True,exist_ok=True)
        self.issues.sort(key=lambda i:(i["scope"],i["language"],i["set"],i["card_id"],i["code"],i["field"]))
        def csv_out(name,fields,rows):
            with (out/name).open("w",encoding="utf-8-sig",newline="") as f:
                w=csv.DictWriter(f,fieldnames=fields,extrasaction="ignore")
                w.writeheader()
                for row in rows:
                    # Guard spreadsheet formula injection, including names with leading plus.
                    w.writerow({k:("'"+v if isinstance(v,str) and v.startswith(("=", "+", "-", "@")) else v) for k,v in row.items()})
        csv_out("issues.csv",COLS,self.issues)
        csv_out("cards.csv",META_COLS,self.inventory)
        setfields=list(dict.fromkeys(k for row in self.sets for k in row))
        csv_out("sets.csv",setfields,self.sets)
        with (out/"issues.jsonl").open("w",encoding="utf-8") as f:
            for i in self.issues: f.write(canonical(i)+"\n")
        severity=C.Counter(i["severity"] for i in self.issues)
        by_rule={}
        for i in self.issues:
            stat=by_rule.setdefault(i["code"],{"events":0,"cards":set(),"printings":set(),"sets":set(),"severity":i["severity"],"example":i})
            stat["events"]+=1
            stat["derived_events"]=stat.get("derived_events",0)+int("__dex_" in i["card_id"])
            stat["sets"].add((i["scope"],i["language"],i["set"]))
            if i["card_id"]: stat["cards"].add((i["scope"],i["language"],i["card_id"]))
            if i["printing_id"]: stat["printings"].add((i["scope"],i["printing_id"]))
        for v in by_rule.values():
            for n in ("cards","printings","sets"): v[n]=len(v[n])
        severity_distinct={}
        for sev in severity:
            relevant=[i for i in self.issues if i["severity"]==sev]
            severity_distinct[sev]={"events":len(relevant),
                "public_card_ids":len({(i["scope"],i["language"],i["card_id"]) for i in relevant if i["card_id"] and "__dex_" not in i["card_id"]}),
                "derived_card_ids":len({(i["scope"],i["language"],i["card_id"]) for i in relevant if "__dex_" in i["card_id"]}),
                "set_level_events":sum(not i["card_id"] for i in relevant)}
        result={"stats":dict(self.stats),"scopes":dict(self.scope_stats),"severity":severity,
                "severity_distinct":severity_distinct,"rules":by_rule,"evidence":self.evidence,
                "disclaimer":"Review/coverage are not proven defects. Counts are variant rows unless explicitly qualified; public synthetic variants excluded from provider completeness. Price cache is not marketplace coverage. No fallback names, rarity/foil assumptions, or missing optional weakness/resistance/retreat defects inferred."}
        (out/"summary.json").write_text(json.dumps(result,ensure_ascii=False,indent=2,sort_keys=True)+"\n")
        md=["# Catalog metadata and identity audit","",
            "Read-only QA SQLite transaction + SHA-256-verified bundled Pocket/paper catalog. No ownership/user data read. Findings are triage evidence, not automatic fixes.","",
            "## Scope / denominator",""]
        for lang,stats in sorted(self.scope_stats.items()):
            md += [f"### {lang}", "", "| Metric | Count |","|---|---:|"]+[f"| {k} | {v:,} |" for k,v in sorted(stats.items())]+[""]
        md += ["## Integrity and coverage conclusions","",
               f"- Input main/WAL latest modification: {self.evidence.get('qa_db_latest_mtime_utc')}; bundle revision: {self.evidence.get('catalog_revision')}.",
               f"- SQLite quick-check: {self.evidence.get('quick_check')}; foreign-key violations: {self.evidence.get('foreign_key_violations')}.",
               f"- Exact public ID parity vs embedded paper manifest: {self.evidence.get('db_public_id_parity')}; metadata differences across selected fields: {by_rule.get('BUNDLE_METADATA_DIFF',{}).get('events',0)}.",
               f"- Missing materialized copy languages (not tested for catalog completeness): {', '.join(self.evidence.get('supported_copy_languages_not_materialized',[]))}.",
               "- Source provider is persisted, but no field-level localized/English fallback provenance is present in the physical row. The language heuristic is review-only.",
               "", "## Findings","","The same card may have multiple findings; variant events are not additive distinct cards. `error` is a structural/contract violation; `review` needs source corroboration; `coverage` is unavailable metadata (often legitimate source limitation).","",
               "| Severity | Code | Events | IDs | Printings | Sets |","|---|---|---:|---:|---:|---:|"]
        for code,v in sorted(by_rule.items(),key=lambda kv:({"error":0,"review":1,"coverage":2}[kv[1]["severity"]],-kv[1]["events"],kv[0])):
            md.append(f"| {v['severity']} | {code} | {v['events']:,} | {v['cards']:,} | {v['printings']:,} | {v['sets']:,} |")
        md += ["","### Distinct affected entities by severity","",
               "| Severity | Total events | Public/digital IDs | Derived Dex IDs | Set-level events |","|---|---:|---:|---:|---:|"]
        for sev,val in sorted(severity_distinct.items()):
            md.append(f"| {sev} | {val['events']:,} | {val['public_card_ids']:,} | {val['derived_card_ids']:,} | {val['set_level_events']:,} |")
        md += ["","## Priority for remediation","",
               "1. **P1 price cache decoding.** Current RecordMappers decodes flat [String:Int] per market, so legacy nested values decode to an empty map. Compatibility decoding or targeted price-cache regeneration is preferable to a destructive card DB reset.",
               "2. **P1 identity/source linkage.** Re-run only the guarded Malie crosswalk for matching public rows, and reconcile orphan set metadata with verified regional release/provenance (not an automatic relabel). Preserve derived Dex identities.",
               "3. **P1 gameplay coverage.** Check actual missing attacks/effects and energy kind against exact TCGdex IT/EN/JP sources; use source-declared fallback with explicit provenance rather than guessing mechanics.",
               "4. **P2 empty/underfilled rosters.** Rank verified alternate exact-number text candidates first; no insert for merely matched roster names or unverified gameplay.",
               "5. **P2 collection metadata.** Recover artist/dex links, rarity and exact finish using declared source data. Review same-finish aliases and rule divergence before changing grouping.",
               "", "## Prior and live source evidence",""]
        prior=self.evidence.get("prior_japanese_empty_set_check")
        if prior:
            md += [f"- Prior pinned CardCorpus empty JP set statuses: {prior['counts']}; candidate text coverage: {prior['candidate_text_coverage']}. Structural coverage is not identity/legal validation."]
        prior_pocket=self.evidence.get("prior_pocket_comparison")
        if prior_pocket:
            md += [f"- Pocket pinned roster per-set differences: {prior_pocket['per_set_count_differences']}; prior TCGdex EN/IT coverage: {prior_pocket['source_counts']['en']['sets']}/{prior_pocket['source_counts']['it']['sets']} sets, {prior_pocket['source_counts']['en']['reported_cards']}/{prior_pocket['source_counts']['it']['reported_cards']} reported cards."]
        for probe in self.evidence.get("bounded_tcgdex_probes",[]):
            if probe.get("status")=="ok":
                md += [f"- {probe['url']} (SHA-256 {probe['sha256'][:12]}): cards={probe.get('cards_count')}, attacks={probe.get('attacks')}, effect={probe.get('hasEffect')}, HP={probe.get('hp')}."]
            else:
                md += [f"- {probe['url']}: {probe.get('status')} {probe.get('http','')}"]
        md += ["","## Evidence limits","","- Only languages materialized in the QA database are audited as physical cards. Other supported international languages are *not* represented as 100% complete.",
               "- Set declared counts are hints, not proof of missing exact IDs (secret rares, numbered subsets, repeated promo numbers and alternate printings).",
               "- Missing weakness, resistance, retreat, abilities or attack damage/cost are not independently treated as defects: zero/no-cost/effect-only cards and historic rules may be legitimate.",
               "- Rarity icon is derivable; absent icon is not an error. Finish and rarity are separate; historical aliases require exact source evidence.",
               "- Missing archetype ID outside the guarded Malie index is not an error. Different gameplay fingerprints and shared marketplace IDs are review candidates, never a join rule.",
               "- Pocket is an isolated digital catalog with two display languages, no physical prices, decks or ownership. Full effect text/artist are outside the current model. Signed source IDs may distinguish animations.",
               "- Cache absence is counted, not a proof of missing listings. No external marketplace calls performed. Optional bounded probes are TCGdex metadata only.",
               "", "## Files","","- `cards.csv`: all physical variants and digital cards, ordered deterministically by set and natural collector number.",
               "- `sets.csv`: all materialized and bundled set scopes, declared count and exact ID parity.","- `issues.csv` / `issues.jsonl`: full qualified row-level findings with evidence, remediation and false-positive conditions.",
               "- `summary.json`: counts, denominators, evidence sources and example per rule.",""]
        (out/"SUMMARY.md").write_text("\n".join(md),encoding="utf-8")
        (out/"checkpoint.json").write_text(json.dumps({"state":"complete","physical_variants":self.stats["physical_variants"],
             "pocket_cards":self.stats["pocket_cards"],"issue_events":len(self.issues)},indent=2)+"\n")
        return result



def public_archive(out):
    """Private Library backup of public-catalog findings only (not DB/user rows).
    Aggregate derived counts are harmless; individual derived IDs are excluded.
    Raw rule excerpts are replaced with a presence marker; no art or prices.
    """
    if not out.resolve().is_relative_to((ROOT/"build").resolve()):
        raise ValueError("archive source must be in ignored build/")
    rows=[]
    for line in (out/"issues.jsonl").read_text().splitlines():
        row=json.loads(line)
        if "__dex_" in row.get("card_id",""):
            continue
        if row["code"] in ("RULE_ENGLISH_CLAUSE","RULE_SCRIPT_MISMATCH","RULE_BLOCK_TAG","RULE_BLOCK_SHAPE"):
            row["current"]="[rule excerpt retained only in local QA report]"
        rows.append(row)
    summary=json.loads((out/"summary.json").read_text())
    for item in summary["rules"].values():
        example=item["example"]
        if "__dex_" in example.get("card_id",""):
            item["example"]={"note":"Derived import example retained only in local QA report."}
        elif example.get("code") in ("RULE_ENGLISH_CLAUSE","RULE_SCRIPT_MISMATCH","RULE_BLOCK_TAG","RULE_BLOCK_SHAPE"):
            example["current"]="[rule excerpt retained only in local QA report]"
    buffer=io.StringIO(newline="")
    writer=csv.DictWriter(buffer,fieldnames=COLS)
    writer.writeheader()
    for row in rows:
        writer.writerow({k:("'"+v if isinstance(v,str) and v.startswith(("=", "+", "-", "@")) else v) for k,v in row.items()})
    target=out/"PokeTrainerLab-metadata-audit-public.zip"
    payloads={
        "SUMMARY.md":(out/"SUMMARY.md").read_bytes(),
        "summary.json":(json.dumps(summary,ensure_ascii=False,indent=2,sort_keys=True)+"\n").encode(),
        "issues-public.csv":buffer.getvalue().encode("utf-8-sig"),
        "issues-public.jsonl":"".join(canonical(r)+"\n" for r in rows).encode(),
        "sets.csv":(out/"sets.csv").read_bytes(),
        "README.txt":b"Public catalog findings only; derived Dex rows and raw rule text excluded. Aggregate counts include separately labeled derived rows. No artwork, ownership, decks or user records. Full private QA output remains local.\n"}
    with zipfile.ZipFile(target,"w",compression=zipfile.ZIP_DEFLATED,compresslevel=6) as z:
        for name,value in sorted(payloads.items()):
            # Fixed entry timestamp keeps the archive deterministic.
            info=zipfile.ZipInfo(name,date_time=(1980,1,1,0,0,0))
            info.compress_type=zipfile.ZIP_DEFLATED
            z.writestr(info,value)
    with zipfile.ZipFile(target) as z:
        if z.testzip() is not None: raise ValueError("archive integrity check failed")
    return target

def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--db",type=pathlib.Path)
    parser.add_argument("--archive-only",action="store_true",help="Repackage existing completed report; no DB/network")
    parser.add_argument("--out",required=True,type=pathlib.Path)
    parser.add_argument("--catalog",default=CATALOG,type=pathlib.Path)
    probes=parser.add_mutually_exclusive_group()
    probes.add_argument("--probe",type=int,default=0,help="Bounded maximum number of TCGdex GETs (0-16), serial exact matches")
    probes.add_argument("--probe-evidence",type=pathlib.Path,help="Replay existing bounded probe JSON; no network")
    parser.add_argument("--prior-jp-audit",type=pathlib.Path,help="Optional existing CardCorpus roster audit, only set evidence imported")
    parser.add_argument("--prior-pocket-audit",type=pathlib.Path,help="Optional existing Pocket source audit, only source inventory imported")
    args=parser.parse_args()
    if not args.out.resolve().is_relative_to((ROOT/"build").resolve()):
        parser.error("--out must remain in ignored build/")
    args.out.mkdir(parents=True,exist_ok=True)
    if args.archive_only:
        print(public_archive(args.out))
        return
    if args.db is None:
        parser.error("--db required unless --archive-only")
    (args.out/"checkpoint.json").write_text('{"state":"running"}\n')
    audit=Audit()
    wal=pathlib.Path(str(args.db)+"-wal")
    latest=max([args.db.stat().st_mtime]+([wal.stat().st_mtime] if wal.exists() else []))
    audit.evidence["qa_db_latest_mtime_utc"]=datetime.datetime.fromtimestamp(latest,datetime.timezone.utc).isoformat()
    with sqlite3.connect(args.db.resolve().as_uri()+"?mode=ro",uri=True) as db:
        audit.physical_inventory(db,args.catalog)
    (args.out/"checkpoint.json").write_text('{"state":"physical_done"}\n')
    audit.pocket_inventory(args.catalog)
    if args.prior_jp_audit:
        audit.corroborate_japanese(args.prior_jp_audit)
    if args.prior_pocket_audit:
        audit.corroborate_pocket(args.prior_pocket_audit)
    if args.probe:
        if not 0<=args.probe<=16:
            parser.error("--probe must be 0..16")
        audit.probe(args.probe,args.out)
    elif args.probe_evidence:
        audit.evidence["bounded_tcgdex_probes"]=json.loads(args.probe_evidence.read_bytes())
    # Annotate source-proven roster orphan/empty without inventing regional identity.
    probe_by_url={r["url"]:r for r in audit.evidence.get("bounded_tcgdex_probes",[])}
    for finding in audit.issues:
        url=finding.get("source_url")
        proof=probe_by_url.get(url)
        if proof:
            finding["source_status"]=proof.get("status","inconclusive")
            finding["source_sha256"]=proof.get("sha256","")
        if finding["code"].startswith("MALIE_"):
            finding["source_url"]="PokeTrainerLabData/Sources/PokeTrainerLabData/Resources/malie-reprints-v1.json"
            finding["source_status"]="verified_versioned_crosswalk"
            finding["source_sha256"]=audit.evidence["malie_crosswalk_sha256"]
        if finding["code"]=="POKEMON_GAMEPLAY_ABSENT" and proof and proof.get("status")=="ok" and (proof.get("attacks",0)+proof.get("abilities",0)>0):
            finding["evidence"]="Current exact TCGdex source now provides attacks/abilities absent from QA metadata"
            finding["remediation"]="Refresh exact card from current source by deterministic ingestion; verify locale/identity and gameplay; no hand-entered data."
        if finding["code"] in ("TRAINER_EFFECT_ABSENT","SPECIAL_ENERGY_EFFECT_ABSENT") and proof and not proof.get("hasEffect") and finding["language"]=="it-IT":
            fallback=probe_by_url.get((url or "").replace("/v2/it/","/v2/en/"))
            if fallback and fallback.get("status")=="ok" and fallback.get("hasEffect"):
                finding["evidence"]="IT source lacks effect; matched EN exact card has effect"
                finding["source_url"]=fallback["url"]
                finding["source_status"]="verified_english_fallback_candidate"
                finding["source_sha256"]=fallback["sha256"]
                finding["remediation"]="Enrich missing gameplay from exact verified EN source, disclose fallback language instead of fabricating translation."
        if finding["code"] not in ("SET_ORPHAN_CARD","SET_ROSTER_EMPTY"): continue
        url="https://api.tcgdex.net/v2/"+finding["language"][:2]+"/sets/"+urllib.parse.quote(finding["set"],safe="")
        local=probe_by_url.get(url)
        en=probe_by_url.get("https://api.tcgdex.net/v2/en/sets/"+urllib.parse.quote(finding["set"],safe=""))
        if finding["code"]=="SET_ORPHAN_CARD" and local and local.get("http")==404 and en and en.get("status")=="ok":
            finding["evidence"]=f"Local set endpoint 404; EN source has {en['cards_count']} exact roster entries; app lacks local set metadata"
            finding["remediation"]="Verify regional publication and fallback provenance; intentionally represent as EN if only English printing exists, or quarantine; never relabel EN as IT."
            finding["source_url"]=en["url"]
            finding["source_sha256"]=en["sha256"]
            finding["source_status"]="verified_EN_roster_IT_404"
            finding["false_positive_conditions"]="Source language gap, not necessarily a missing physically published Italian set. Current DB rows are orphaned in qualified inventory."
        if finding["code"]=="SET_ROSTER_EMPTY" and local and local.get("status")=="ok" and local.get("cards_count")==0:
            finding["evidence"]="TCGdex exact locale set probe confirms declared count but empty source roster"
    result=audit.write(args.out)
    print(canonical({k:result[k] for k in ("stats","scopes","severity")}))


if __name__=="__main__":
    main()

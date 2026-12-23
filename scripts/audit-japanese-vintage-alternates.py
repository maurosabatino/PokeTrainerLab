#!/usr/bin/env python3
"""Resolve missing Japanese scans from independent vintage catalogue metadata.

Inputs: read-only catalogue audit, previous exact CardCorpus pointer report
and pinned roster files, and Pokeka Chart public roster. A source number
alone is not identity: Japanese vintage sets may have different ordering.
Only use exact names (including corroborated CardCorpus authentic names), or
a set-wide aligned number with matching artist and category. Editions are
separate and only declared variants are emitted. Keep downloaded scans in a
local ignored cache and publish metadata only.
"""
import argparse
import collections
import hashlib
import importlib.util
import json
import re
import sqlite3
import unicodedata
import urllib.parse
import urllib.error
from pathlib import Path

helper = importlib.util.spec_from_file_location("gallery", Path(__file__).with_name("audit-japanese-vintage-gallery.py"))
gallery = importlib.util.module_from_spec(helper)
helper.loader.exec_module(gallery)

SOURCE = "https://pokeka-chart.com/data/cards_all.js?v=20260712-audit"
BASE = "https://pokeka-chart.com/"
SET_NAMES = {
    "PMCG1":"第1弾 拡張パック", "PMCG3":"第3弾 拡張パック「化石の秘密」",
    "PMCG5":"ジム拡張第1弾「リーダーズスタジアム」", "PMCG6":"ジム拡張第2弾「闇からの挑戦」",
    "neo1":"第1弾「金、銀、新世界へ...」", "neo2":"第2弾「遺跡をこえて...」",
    "neo3":"第3弾「めざめる伝説」", "neo4":"第4弾「闇、そして光へ...」",
    "VS1":"第1弾「リーダーズポケモン」",
}
TYPE_NAMES = {"pokemon":"ポケモン", "trainer":"トレーナー", "energy":"エネルギー"}


def norm(value):
    return "".join(c for c in unicodedata.normalize("NFKC", value or "").casefold() if c.isalnum())


def parse_number(value):
    component = value.split("/")[0]
    return int(component) if component.isdigit() else None


def aligned_numbers(db, code, entries):
    names = collections.defaultdict(set)
    sources = collections.defaultdict(set)
    for name, number in db.execute("SELECT DISTINCT name, collector_number_numerator FROM pokemon_card "
                                   "WHERE set_code=? AND language='ja-JP'", (code,)):
        if number.isdigit():
            names[norm(name)].add(int(number))
    for value in entries:
        number = parse_number(value["card_number"])
        if number is not None:
            sources[norm(value["name_ja"])].add(number)
    anchors = [(next(iter(numbers)), next(iter(sources[name]))) for name, numbers in names.items()
               if len(numbers) == 1 and len(sources.get(name, [])) == 1]
    matches = sum(left == right for left, right in anchors)
    return {"anchors":len(anchors), "matches":matches, "aligned":len(anchors)>=5 and matches==len(anchors)}


def artist_match(corpus, source):
    credited = norm(source.get("illustrator"))
    artists = [norm(x.get("name")) for x in corpus.get("artists", [])]
    return bool(credited and any(x and x in credited for x in artists))


def rarity_compatible(corpus, source):
    rarity = norm(corpus.get("rarity"))
    symbol = source.get("rarity")
    expected = {"common":"●","uncommon":"◆","rare":"★","holorare":"★"}.get(rarity)
    return expected is None or symbol == expected


def edition_urls(rows, source, full_slot_count):
    variants = source.get("image_variants") or {}
    for row in rows:
        foil = row.get("foil_type") or ""
        if "subtype-no-rarity" in foil:
            if variants.get("first") and variants["first"] != variants.get("unlimited"):
                yield row, variants["first"], "sourceDeclaredNoRarity"
        elif "stamp-1st-edition" in foil:
            # Source's "first" label is specifically No Rarity for Base Set;
            # only accept named edition metadata for an explicitly stamped variant.
            if variants.get("first_edition") and variants["first_edition"] != variants.get("unlimited"):
                yield row, variants["first_edition"], "sourceDeclaredFirstEdition"
        elif not foil or foil in {"normal","regular","holo"}:
            if variants.get("unlimited"):
                yield row, variants["unlimited"], "sourceDeclaredUnlimited"
            elif full_slot_count == 1 and source.get("image_url"):
                yield row, source["image_url"], "uniquePhysicalPrinting"


def run(args):
    args.cache.mkdir(parents=True, exist_ok=True)
    data = gallery.get(SOURCE, args.cache, ".js")
    text = data.read_text(encoding="utf-8")
    if not text.startswith("window.POKECA_ALL = "):
        raise ValueError("unexpected source format")
    source = json.loads(text.split("=",1)[1].strip().rstrip(";"))["cards"]
    previous = json.loads(args.prior.read_text())["cards"]
    missing = json.loads(args.gallery_report.read_text())["cards"]
    db = sqlite3.connect(args.database.resolve().as_uri() + "?mode=ro&immutable=1", uri=True)
    rosters = {}
    report = {"schemaVersion":1,"source":SOURCE,"sourceSHA256":hashlib.sha256(data.read_bytes()).hexdigest(),
              "cardCorpusBridgeSHA256":hashlib.sha256(args.prior.read_bytes()).hexdigest(),
              "alignment":{},"cards":{}}
    by_set = {code:[c for c in source if c["set"]==name] for code,name in SET_NAMES.items()}
    for code, entries in by_set.items():
        report["alignment"][code] = aligned_numbers(db,code,entries)
    overlay = {"schemaVersion":1,"cards":{},"branding":{},"printings":{}}
    blocked = False
    for key, entry in sorted(missing.items()):
        rows = entry["rows"]
        set_code = rows[0]["set_code"]
        evidence = {"rows": [r["variant_id"] for r in rows], "status":"unmatched"}
        report["cards"][key] = evidence
        if set_code not in by_set:
            continue
        pointers = [p["pointer"] for p in previous.get(key,[]) if p.get("locale")=="ja" and p.get("pointer")]
        if len(pointers)!=1:
            evidence["status"]="uncertainCardCorpusPointer";continue
        ptr=pointers[0]
        if not re.fullmatch(r"japanese/[a-z0-9-]+",ptr["set"]):
            raise ValueError("invalid pinned roster path")
        if ptr["set"] not in rosters:
            rosterpath=args.rosters/(ptr["set"]+".json")
            roster=json.loads(rosterpath.read_text())
            rosters[ptr["set"]]=(roster,hashlib.sha256(rosterpath.read_bytes()).hexdigest())
        roster, digest=rosters[ptr["set"]]
        found=[c for c in roster["cards"] if c["id"]==ptr["id"] and c.get("language")=="ja"]
        if len(found)!=1:
            evidence["status"]="ambiguousPinnedCard";continue
        corpus=found[0]
        evidence.update(pointer=ptr,rosterSHA256=digest,authenticName=corpus.get("name"),englishName=corpus.get("englishName"))
        types=TYPE_NAMES.get(corpus.get("cardType"))
        entries=[x for x in by_set[set_code] if x["card_type"]==types and rarity_compatible(corpus,x)]
        names={norm(rows[0]["name"]),norm(corpus.get("name")),norm(corpus.get("englishName"))}-{""}
        matches=[x for x in entries if norm(x["name_ja"]) in names or norm(x.get("name_en")) in names]
        method="uniqueNameAndSet"
        if not matches:
            # Printed trainer device names may include a trailing model code
            # omitted by the catalog, e.g. a HANDY model with digits.
            # Require exact prefix, unique result and independent illustrator.
            matches=[x for x in entries if any(
                norm(x["name_ja"]).startswith(name)
                and re.fullmatch(r"[a-z]+[0-9]+", norm(x["name_ja"])[len(name):])
                and len(name) >= 4
                for name in names) and artist_match(corpus,x)]
            method="exactNamePlusModelCodeAndArtist"
        if len(matches)!=1 and report["alignment"][set_code]["aligned"]:
            number=rows[0]["collector_number_numerator"]
            matches=[x for x in entries if parse_number(x["card_number"])==parse_number(number) and artist_match(corpus,x)]
            method="alignedNumberAndArtist"
        # Series 1 Starter Pack shares the 1996 Base Set release and contains
        # its six unnumbered basic Energy cards. CardCorpus lists one standard
        # printing; those cards have no rarity symbol in either run. Do not
        # claim a distinguishable No Rarity copy from the same unmarked scan.
        starter_energy = False
        if not matches and set_code == "PMCG1" and types == TYPE_NAMES["energy"]:
            standard = corpus.get("variants", [])
            if len(standard) == 1 and standard[0].get("role") == "standard" and not corpus.get("rarity"):
                basic = norm(rows[0]["name"]).removeprefix(norm("基本"))
                date = corpus.get("released", {}).get("date")
                matches = [x for x in source
                           if x["set"]=="第1弾 スターターパック"
                           and x.get("release_date")==date
                           and x["card_type"]==types and x["rarity"]=="-"
                           and parse_number(x["card_number"]) is None
                           and norm(x["name_ja"])==basic]
                if len(matches)==1:
                    starter_energy=True
                    method="sameReleaseUnnumberedBasicEnergy"
        if len(matches)!=1:
            evidence.update(status="ambiguousIdentity" if len(matches)>1 else "noExactIdentity")
            continue
        source_card=matches[0]
        # If both metadata sources have artist information, conflicting values
        # are a meaningful red flag even for an exact name.
        if corpus.get("artists") and source_card.get("illustrator") and not artist_match(corpus,source_card):
            evidence["status"]="conflictingArtist";continue
        full_slot_count=db.execute("SELECT count(*) FROM pokemon_card WHERE language='ja-JP' "
                                   "AND set_code=? AND collector_number_numerator=?",
                                   (set_code,rows[0]["collector_number_numerator"])).fetchone()[0]
        selected=list(edition_urls(rows,source_card,full_slot_count))
        if starter_energy:
            selected=[(row,source_card["image_url"],"singleDocumentedStandard")
                      for row in rows if not row.get("foil_type")]
        evidence.update(sourceID=source_card["id"],sourcePage=source_card.get("source_url"),
                        sourceNumber=source_card["card_number"],sourceName=source_card["name_ja"],
                        method=method,results=[],status="editionsUnconfirmed" if not selected else "checked")
        for row,relative,edition in selected:
            if not re.fullmatch(r"assets/card-images/[a-z0-9-]+\.jpg",relative):
                raise ValueError("invalid source image path")
            url=urllib.parse.urljoin(BASE,relative)
            item={"variantID":row["variant_id"],"edition":edition,"url":url}
            evidence["results"].append(item)
            if blocked:
                item["status"]="providerBlocked";continue
            try:
                path=gallery.get(url,args.cache,".jpg")
                width,height=gallery.decode(path)
                item.update(status="verified",width=width,height=height,bytes=path.stat().st_size,
                            sha256=hashlib.sha256(path.read_bytes()).hexdigest())
                overlay["printings"][key+"|"+row["variant_id"]]=[url]
            except urllib.error.HTTPError as exc:
                item.update(status="providerBlocked" if exc.code in (403,429) else "httpError",http=exc.code)
                if exc.code in (403,429):
                    blocked=True
            except (OSError,ValueError) as exc:
                item.update(status="invalidOrUnavailable",error=str(exc))
        args.report.write_text(json.dumps(report,ensure_ascii=False,sort_keys=True,indent=2)+"\n")
        args.output.write_text(json.dumps(overlay,ensure_ascii=False,sort_keys=True,separators=(",",":"))+"\n")
    args.report.write_text(json.dumps(report,ensure_ascii=False,sort_keys=True,indent=2)+"\n")
    args.output.write_text(json.dumps(overlay,ensure_ascii=False,sort_keys=True,separators=(",",":"))+"\n")
    print(collections.Counter(x["status"] for x in report["cards"].values()))
    print(collections.Counter(x["status"] for row in report["cards"].values() for x in row.get("results",[])))
    print(len(overlay["printings"]),"exact physical printings")


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    for name in ("database","prior","rosters","gallery-report","cache","report","output"):
        parser.add_argument("--"+name,type=Path,required=True)
    run(parser.parse_args())


if __name__=="__main__":
    main()

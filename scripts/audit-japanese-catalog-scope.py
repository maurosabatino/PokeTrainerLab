#!/usr/bin/env python3
"""Read-only JP catalogue scope reconciliation against existing public evidence.

Only set/product metadata, never images or the user's Dex backups. A publisher
product is not automatically a unique card set: deck kits, promo groupings and
variant products overlap. Evidence tiers do not authorize ingestion.
"""
import argparse
import collections
import csv
import datetime as dt
import hashlib
import html
import json
from pathlib import Path
import re
import unicodedata
from urllib.parse import urljoin

import catalog_layout as layout

ROOT=layout.ROOT
PUBLISHER="https://www.pokemon-card.com/products/resultAPI.php"


def normalized(text):
    return "".join(c for c in unicodedata.normalize("NFKC",html.unescape(text or "")).casefold() if c.isalnum())


def publisher_titles(title):
    title=unicodedata.normalize("NFKC",title or "")
    plain=re.sub(r"<[^>]+>","",title)
    names=re.findall(r"「([^」]+)」",plain)
    return {normalized(plain),*(normalized(x) for x in names),
            normalized(re.sub(r"^第\d+弾\s*","",plain))}


def publisher_date(value):
    match=re.match(r"\s*(\d{4})年\s*(\d{1,2})月\s*(\d{1,2})日",value or "")
    if not match:return None
    return dt.date(*map(int,match.groups())).isoformat()


def sha(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def source_match(local,cc):
    name=normalized(local["name"])
    remote=normalized(cc.get("name"))
    if not name or name!=remote:return False
    return ((cc.get("code") or "").casefold()==local["code"].casefold()
            or bool(local.get("release_date") and cc.get("released",{}).get("date")==local["release_date"]))


def publisher_matches(title,date,products):
    if not date or not title:return []
    name=normalized(title)
    return [p for p in products if p["date"]==date and name in p["titles"]]


def load_products(cache):
    pages=[];products=[];seen=set()
    by_kind=collections.defaultdict(list)
    for path in sorted(cache.glob("*.php")):
        data=layout.read(path)
        if data.get("result")!=1 or not isinstance(data.get("products"),list):
            raise ValueError(f"invalid cached publisher metadata: {path.name}")
        kinds={p.get("productType") for p in data["products"]}
        if len(kinds)!=1:raise ValueError("ambiguous product page kind")
        kind=next(iter(kinds));by_kind[kind].append((data["thisPage"],data["maxPage"],data["hitCnt"]))
        evidence={"file":path.name,"sha256":sha(path),"size":path.stat().st_size,"kind":kind,
                  "page":data["thisPage"],"page_count":data["maxPage"],"declared_total":data["hitCnt"],
                  "row_count":len(data["products"]),
                  "local_mtime_utc":dt.datetime.fromtimestamp(path.stat().st_mtime,dt.timezone.utc).isoformat()}
        pages.append(evidence)
        for p in data["products"]:
            key=(p["productTitle"],p["releaseDate"],p["productType"])
            if key in seen:raise ValueError("duplicate exact publisher product")
            seen.add(key)
            link=p.get("link_cardList")
            # Only same-publisher card search routes as candidate evidence.
            cardlist=urljoin("https://www.pokemon-card.com",link) if isinstance(link,str) and link.startswith("/card-search/") else None
            products.append({"title":p["productTitle"],"type":p["productType"],"date":publisher_date(p["releaseDate"]),
                             "titles":publisher_titles(p["productTitle"]),"cardlist":cardlist,
                             "page_evidence":evidence["file"]})
    completeness={}
    for kind,rows in by_kind.items():
        counts={x[1] for x in rows};totals={x[2] for x in rows}
        complete=len(counts)==1 and len(totals)==1 and {x[0] for x in rows}==set(range(1,next(iter(counts))+1))
        actual=sum(p["type"]==kind for p in products)
        completeness[kind]={"pages":len(rows),"declared":next(iter(totals)) if len(totals)==1 else None,
                            "rows":actual,"complete_cached_pages":complete and actual==next(iter(totals))}
    return products,pages,completeness


def compact_product(p):
    return {k:v for k,v in p.items() if k!="titles"}


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output-dir",type=Path,required=True)
    parser.add_argument("--publisher-cache",type=Path,default=ROOT/"build/Recovery/japanese-branding/cache")
    parser.add_argument("--cardcorpus-audit",type=Path,default=ROOT/"build/JapaneseEmptySets/audit.json")
    args=parser.parse_args();out=args.output_dir.resolve()
    if not out.is_relative_to((ROOT/"build").resolve()):raise ValueError("output must be ignored build/")
    out.mkdir(parents=True,exist_ok=True)
    index=layout.read(layout.CATALOG/"index.json")
    jp=[]
    for entry in index["paper"]["sets"]:
        if entry["language"]!="ja-JP" or entry["name"] is None:continue
        row=layout.verified(layout.CATALOG,entry["file"])["set"]
        jp.append({**row,"coverage":entry["coverage"]})
    prior=layout.read(args.cardcorpus_audit)
    proof=prior["index"]
    corpusfile=args.cardcorpus_audit.parent/"public"/prior["publicRevision"]/(hashlib.sha256(proof["url"].encode()).hexdigest()+".json")
    if sha(corpusfile)!=proof["sha256"]:raise ValueError("CardCorpus cached index checksum mismatch")
    corpus=layout.read(corpusfile)["sets"]
    corpus=[r for r in corpus if r.get("catalog")=="japanese" and r.get("language")=="ja"]
    if len({r["id"] for r in corpus})!=len(corpus):raise ValueError("duplicate CardCorpus set ID")
    old={r["code"]:r for r in prior["sets"]}
    # Existing verified exact-set branding evidence adds a second title/code
    # witness. Only consume identity metadata, not asset bytes.
    branding_path=ROOT/"scripts/catalog-evidence/japanese-set-branding-v1.json"
    branding=layout.read(branding_path)["sets"]
    evidence_by_cc=collections.defaultdict(set)
    for local in jp:
        known=branding.get(local["code"],{})
        if normalized(known.get("name"))!=normalized(local["name"]) or known.get("releaseDate")!=local.get("release_date"):
            continue
        for candidate in known.get("candidates",[]):
            identity=candidate.get("identity",{})
            cc_id=identity.get("id","")
            if cc_id.startswith("japanese/") and identity.get("releaseDate")==local.get("release_date"):
                evidence_by_cc[cc_id].add(local["code"])
    products,pages,provider_completeness=load_products(args.publisher_cache)
    today=dt.date.today().isoformat()
    cc_rows=[]
    local_hits=collections.defaultdict(set)
    for cc in corpus:
        name=cc["name"];date=cc.get("released",{}).get("date");code=cc.get("code")
        exact={r["code"] for r in jp if source_match(r,cc)} | evidence_by_cc[cc["id"]]
        overlaps={r["code"] for r in jp if normalized(r["name"])==normalized(name)
                  or (code and code.casefold()==r["code"].casefold())}
        pm=publisher_matches(name,date,products)
        for match in exact:local_hits[match].add(cc["id"])
        status=("exact_set_identity_candidate" if len(exact)==1 else "ambiguous_exact_matches"
                if exact else "code_or_title_overlap_review" if overlaps else
                "publisher_corroborated_product_without_exact_local_identity" if len(pm)==1 else
                "no_exact_local_identity_not_confirmed_missing")
        cc_rows.append({"cardcorpus_set_id":cc["id"],"code":code,"title":name,
                        "englishName":cc.get("englishName"),"type":cc.get("type"),
                        "era":cc.get("era",{}).get("name"),"release_date":date,
                        "cardcorpus_count":cc.get("cardCount"),"printed_total":cc.get("printedTotal"),
                        "actual_total":cc.get("actualTotal"),"status":status,
                        "local_exact_candidates":sorted(exact),"local_code_title_overlap":sorted(overlaps-exact),
                        "publisher_candidates":[compact_product(p) for p in pm]})
    for row in cc_rows:
        if row["status"]=="exact_set_identity_candidate" and len(local_hits[row["local_exact_candidates"][0]])!=1:
            row["status"]="many_source_products_same_local_review"
    local_rows=[]
    for local in jp:
        name=local["name"];date=local.get("release_date");code=local["code"]
        pm=publisher_matches(name,date,products)
        old_row=old.get(code,{})
        row={"code":code,"name":name,"release_date":date,"series":local["series_id"],
             "coverage":local["coverage"],"declared_count":max(local["records_count"],local["total_count"]),
             "cardcorpus_exact_candidates":sorted(local_hits[code]),
             "publisher_candidates":[compact_product(p) for p in pm]}
        if normalized(old_row.get("name"))==normalized(name):
            row["previous_cardcorpus_roster_status"]=old_row.get("status")
            row["previous_cardcorpus_roster_count"]=old_row.get("rosterCount")
            row["previous_cardcorpus_structurally_complete"]=old_row.get("coverage",{}).get("structurally_complete")
        local_rows.append(row)
    result={"checked_at":dt.datetime.now(dt.timezone.utc).isoformat(),"catalog_revision":index["revision"],
            "cardcorpus_evidence":{"revision":prior["publicRevision"],**proof},
            "branding_evidence_sha256":sha(branding_path),
            "publisher_cached_products":{"source":PUBLISHER,"pages":pages,"completeness":provider_completeness,
                           "products":len(products),"cardlist_links":sum(bool(p["cardlist"]) for p in products),
                           "latest_release":max(p["date"] for p in products if p["date"]),
                           "future_products_excluded_from_release_claim":sum(p["date"]>today for p in products if p["date"])},
            "cardcorpus_products":cc_rows,"local_japanese_sets":local_rows}
    layout.write(out/"japanese-scope.json",layout.encode_index(result))
    with (out/"japanese-product-candidates.csv").open("w",encoding="utf-8",newline="") as file:
        fields=["cardcorpus_set_id","code","title","englishName","type","era","release_date","cardcorpus_count",
                "printed_total","actual_total","status","local_exact_candidates","local_code_title_overlap",
                "publisher_match_count","publisher_cardlist_candidates"]
        writer=csv.DictWriter(file,fieldnames=fields);writer.writeheader()
        for row in cc_rows:
            flat={k:row.get(k) for k in fields}
            flat["local_exact_candidates"]=";".join(row["local_exact_candidates"])
            flat["local_code_title_overlap"]=";".join(row["local_code_title_overlap"])
            flat["publisher_match_count"]=len(row["publisher_candidates"])
            flat["publisher_cardlist_candidates"]=";".join(p["cardlist"] for p in row["publisher_candidates"] if p["cardlist"])
            writer.writerow(flat)
    with (out/"japanese-local-sources.csv").open("w",encoding="utf-8",newline="") as file:
        fields=["code","name","release_date","series","coverage","declared_count","cardcorpus_exact_candidates",
                "publisher_match_count","publisher_cardlist_candidates","previous_cardcorpus_roster_status",
                "previous_cardcorpus_roster_count","previous_cardcorpus_structurally_complete"]
        writer=csv.DictWriter(file,fieldnames=fields);writer.writeheader()
        for row in local_rows:
            flat={k:row.get(k) for k in fields}
            flat["cardcorpus_exact_candidates"]=";".join(row["cardcorpus_exact_candidates"])
            flat["publisher_match_count"]=len(row["publisher_candidates"])
            flat["publisher_cardlist_candidates"]=";".join(p["cardlist"] for p in row["publisher_candidates"] if p["cardlist"])
            writer.writerow(flat)
    print(json.dumps({"cardcorpus_products":len(cc_rows),"status":dict(collections.Counter(r["status"] for r in cc_rows)),
          "publisher_products":len(products),"local_japanese_sets":len(local_rows),
          "local_empty_publisher_cardlist_links":sum(row["coverage"]=="empty" and len(row["publisher_candidates"])==1
                    and bool(row["publisher_candidates"][0]["cardlist"]) for row in local_rows)},ensure_ascii=False))


if __name__=="__main__":main()

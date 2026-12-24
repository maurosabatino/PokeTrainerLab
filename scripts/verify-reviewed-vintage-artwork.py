#!/usr/bin/env python3
"""Replay reviewed exact artwork identity evidence, never runtime card-specific code.
Verify the original bytes and decode; compare art patches for distinct artwork
pairs. The reviewed source assertions are data records with provenance.
"""
import argparse
import hashlib
import importlib.util
import json
import subprocess
from pathlib import Path
from urllib.parse import urlparse

helper = importlib.util.spec_from_file_location("gallery", Path(__file__).with_name("audit-japanese-vintage-gallery.py"))
gallery = importlib.util.module_from_spec(helper)
helper.loader.exec_module(gallery)


def checked(entry, cache):
    url = entry["url"]
    parsed = urlparse(url)
    if parsed.scheme != "https" or parsed.hostname not in (
        "pokeka-chart.com", "pcg-search.com", "images.pokemontcg.io"
    ) or parsed.query or parsed.fragment or parsed.username or parsed.password:
        raise ValueError(f"unsupported direct URL: {url}")
    suffix = Path(parsed.path).suffix
    path = gallery.get(url, cache, suffix)
    if hashlib.sha256(path.read_bytes()).hexdigest() != entry["sha256"]:
        raise ValueError(f"source bytes changed: {url}; review again")
    gallery.decode(path)
    return path.with_suffix(".decoded.png")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    for name in ("evidence","cache","output"):
        parser.add_argument("--"+name,type=Path,required=True)
    args = parser.parse_args()
    args.cache.mkdir(parents=True, exist_ok=True)
    data = json.loads(args.evidence.read_text())
    if data["schemaVersion"] != 1:
        raise ValueError("unknown evidence version")
    result = {"schemaVersion":1,"cards":{},"branding":{},"printings":{}}
    def add(key, url):
        if len(key.split("|")) != 4 or key in result["printings"]:
            raise ValueError("ambiguous printing identity")
        result["printings"][key] = [url]
    for pair in data["artworkPairs"]:
        paths = [checked(c,args.cache) for c in pair["candidates"]]
        ref = checked(pair["reference"],args.cache)
        if len(paths)!=2 or len(set(paths))!=2:
            raise ValueError("pair requires exactly two independent scans")
        matcher = Path(__file__).with_name("compare-vintage-artwork.swift")
        scores = json.loads(subprocess.check_output(["swift",str(matcher),str(ref),*(str(p) for p in paths)]))
        ranked = sorted(range(2),key=lambda i:scores[paths[i].name],reverse=True)
        a,b = ranked
        if scores[paths[a].name]<0.90 or scores[paths[a].name]-scores[paths[b].name]<0.10:
            raise ValueError("illustration evidence is not decisive")
        add(pair["matchingPrinting"],pair["candidates"][a]["url"])
        add(pair["otherPrinting"],pair["candidates"][b]["url"])
        print("artwork scores",scores)
    for reviewed in data["visuallyReviewedPrintings"]:
        if not reviewed.get("identity") or not reviewed.get("page") or not reviewed.get("explanation"):
            raise ValueError("missing reviewed provenance")
        checked(reviewed,args.cache)
        add(reviewed["key"],reviewed["url"])
    args.output.write_text(json.dumps(result,ensure_ascii=False,sort_keys=True,separators=(",",":"))+"\n")
    print(len(result["printings"]),"verified reviewed printings")


if __name__=="__main__":
    main()

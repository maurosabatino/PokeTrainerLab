#!/usr/bin/env python3
"""Deterministic tests for coverage audit identity and evidence handling."""
import importlib.util
import pathlib
import tempfile
import unittest

SPEC = importlib.util.spec_from_file_location(
    "coverage_audit", pathlib.Path(__file__).with_name("audit-catalog-coverage.py")
)
audit = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(audit)


class CoverageAuditTests(unittest.TestCase):
    def test_exact_roster_distinguishes_numeric_alias_ambiguity_and_missing(self):
        upstream = {"X-001": "1", "X-002": "2", "X-3": "3", "X-P1": "p1",
                    "X-P2": "p2", "X-5": "5"}
        local = {"X-001": "1", "X-2": "2", "X-03": "3", "X-003": "3",
                 "X-P01": "p1", "X-5": "6", "X-999": "999"}
        c = audit.compare_roster(upstream, local)
        self.assertEqual(c["exact_provider_ids"], 2)
        self.assertEqual(c["exact_ids_different_number"], ["X-5"])
        self.assertEqual(c["alias_candidates"], [{"provider_id":"X-002", "local_id":"X-2", "number":"2"}])
        self.assertEqual([x["provider_id"] for x in c["ambiguous_number_candidates"]], ["X-3","X-P1"])
        self.assertEqual(c["missing_exact_slots"], [{"provider_id":"X-P2","number":"p2"}])
        self.assertNotIn("X-2", c["extra_local_source_ids"])
        self.assertIn("X-999", c["extra_local_source_ids"])

    def test_no_alias_when_remote_number_collides(self):
        c = audit.compare_roster({"X-001":"1", "X-01":"1"}, {"X-1":"1"})
        self.assertEqual(c["alias_candidates"], [])
        self.assertEqual(len(c["ambiguous_number_candidates"]), 2)

    def test_variant_and_synthetic_rows_are_not_distinct_roster_slots(self):
        def row(id, number):
            return {"id":id,"variant_id":id,"source_provider":"tcgDex","collector_number_numerator":number}
        rows = [row("X-001_it-IT","001"), row("X-001_it-IT__reverse","001"),
                row("X-001_it-IT__dex_123","001"), row("X-002_it-IT","002")]
        c = audit.summarize_slot(rows,"it-IT","X")
        self.assertEqual(c["raw_rows"],4)
        self.assertEqual(c["synthetic_rows"],1)
        self.assertEqual(c["public_rows"],3)
        self.assertEqual(len(c["source_ids"]),2)

    def test_provider_omitted_empty_and_wrong_identity_distinct(self):
        self.assertEqual(audit.detail_roster({"id":"X"},"X"),(None,"provider_omits_roster"))
        self.assertEqual(audit.detail_roster({"id":"X","cards":[]},"X"),({},"provider_roster_empty"))
        self.assertEqual(audit.detail_roster({"id":"Y","cards":[]},"X"),(None,"identity_mismatch"))
        self.assertEqual(audit.detail_roster({"id":"X","cards":[{"id":"X-001","localId":"001"}]},"X"),
                         ({"X-001":"1"},"roster_available"))
        self.assertEqual(audit.detail_roster({"id":"X","cards":[{"id":"Y-001","localId":"001"}]},"X")[0],None)

    def test_pocket_alias_does_not_merge_other_sets(self):
        self.assertEqual(audit.pocket_code("PROMO-C"),"P-C")
        self.assertEqual(audit.pocket_code("A4a"),"A4a")
        self.assertEqual(audit.pocket_code("A4"),"A4")
        with self.assertRaises(ValueError):
            audit.index_map([{"id":"PROMO-A"},{"id":"P-A"}], digital=True)

    def test_limitless_counts_require_exact_set_path_and_numeric_cell(self):
        html='<a href="/cards/C2">Legend C2</a><a href="/cards/C2">132</a><a href="/cards/C2">16 Dec 26</a>'
        html+='<a href="/cards/C2/001">test</a><a href="/cards/C2/132">last</a><a href="/cards/C1/1">wrong set</a>'
        self.assertEqual(audit.limitless_counts(html), {"C2":132})
        self.assertEqual(audit.limitless_roster(html,"C2"),{"1","132"})

    def test_fetcher_offline_never_network_and_uses_verified_cache(self):
        with tempfile.TemporaryDirectory() as d:
            fetch = audit.Fetcher(pathlib.Path(d),False)
            url="https://api.tcgdex.net/v2/it/sets"
            self.assertEqual(fetch.get(url)[1]["status"],"not_checked")
            raw=b"[]"
            (fetch.cache/"evidence.json").write_bytes(raw)
            fetch.index[url]={"status":"ok","file":"evidence.json","sha256":audit.sha(raw)}
            self.assertEqual(fetch.get(url)[0],[])
            (fetch.cache/"evidence.json").write_bytes(b"{}")
            with self.assertRaises(ValueError):
                fetch.get(url)


if __name__ == "__main__":
    unittest.main()

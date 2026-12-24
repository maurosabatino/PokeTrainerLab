#!/usr/bin/env python3
"""Offline source guards; temporary generated fixture only, no source changes."""
import copy
import importlib.util
import pathlib
import tempfile
import unittest

spec = importlib.util.spec_from_file_location("generator", pathlib.Path(__file__).with_name("generate-historical-reprint-index.py"))
generator = importlib.util.module_from_spec(spec)
spec.loader.exec_module(generator)
ARC = "0x12345678"
DECK = "decklimit_trainer_example-(character)"


def source(language):
    return {"language": language, "data": {
        "cardID": "swsh2_154", "setCode": "SWSH2", "EN Card #": "154",
        "EN Card Name": "Example", "IT Card Name": "Esempio", "LocalizedCardName": "Esempio",
        "EN Type": "", "EN Format": "S", "EN Attack Text": "effect", "archetypeID": ARC,
    }}


def card():
    return {"id": "swsh2-154_it-IT", "variant_id": "swsh2-154_it-IT", "set_code": "swsh2",
            "language": "it-IT", "collector_number_numerator": "154", "source_provider": "tcgDex",
            "name": "Esempio", "card_type": "trainer", "deck_limit_id": DECK,
            "archetype_id": None, "trainer_details_json": {"subtype": "supporter"},
            "rules_json": [{"effect": "test"}], "rule_marks_json": []}


class Tests(unittest.TestCase):
    def run_generator(self, local, rows=None, anchor=None):
        with tempfile.TemporaryDirectory() as directory:
            root = pathlib.Path(directory)
            path = root / "paper/international/it-IT/sets/swsh2.json"
            generator.layout.write(path, generator.layout.encode({
                "setCode": "swsh2", "cards": rows if rows is not None else [card()]
            }))
            return generator.generate(local, root, anchor if anchor is not None else {
                "sv01-001": ["decklimit_trainer_example", ARC]
            })[0]

    def test_exact_bilingual_title_with_character_and_anchor(self):
        local = {"rows": [source("it"), source("en")], "quarantined": []}
        self.assertEqual(self.run_generator(local), {"swsh2-154": [DECK, ARC]})

    def test_rejects_quarantine_missing_language_source_disagreements_and_wrong_family(self):
        base = {"rows": [source("it"), source("en")], "quarantined": []}
        broken = copy.deepcopy(base)
        broken["quarantined"].append({"language": "en", "cardID": "swsh2_154_ph"})
        self.assertEqual(self.run_generator(broken), {})
        self.assertEqual(self.run_generator({"rows": [source("it")], "quarantined": []}), {})
        for key, value in (("EN Card Name", "Another"), ("EN Card #", "999"), ("EN Format", "I"),
                           ("EN Type", "G"), ("EN Attack Text", "different"), ("archetypeID", "0x99999999")):
            broken = copy.deepcopy(base)
            broken["rows"][0]["data"][key] = value
            self.assertEqual(self.run_generator(broken), {})
        self.assertEqual(self.run_generator(base, anchor={"sv01-001": ["decklimit_trainer_other", ARC]}), {})

    def test_rejects_unproven_variant_and_existing_conflict(self):
        base = {"rows": [source("it"), source("en")], "quarantined": []}
        for key, val in (("name", "Diverso"), ("card_type", "pokemon"), ("archetype_id", "0x99999999"),
                         ("collector_number_numerator", "999"), ("source_provider", "malie")):
            row = card()
            row[key] = val
            self.assertEqual(self.run_generator(base, [row]), {})
        variant = card()
        variant["id"] += "__reverse"
        variant["variant_id"] = variant["id"]
        variant["rules_json"] = [{"effect": "different"}]
        self.assertEqual(self.run_generator(base, [card(), variant]), {})


if __name__ == "__main__":
    unittest.main()

#!/usr/bin/env python3
"""Offline regression tests for narrow pinned archetype repair."""
import copy
import importlib.util
from pathlib import Path
import unittest

spec = importlib.util.spec_from_file_location("repair", Path(__file__).with_name("enrich-catalog-archetypes.py"))
repair = importlib.util.module_from_spec(spec)
spec.loader.exec_module(repair)


def row(number="001", suffix="", name="charmander", arc=None, language="it-IT", hp=50):
    identity = f"sv01-{number}_{language}{suffix}"
    return dict(id=identity, variant_id=identity, source_provider="tcgDex", language=language,
                set_code="sv01", collector_number_numerator=number, archetype_id=arc,
                deck_limit_id=f"decklimit_pokemon_{name}", functional_card_id="untouched",
                card_type="pokemon", pokemon_details_json={"hp": hp}, trainer_details_json=None,
                energy_details_json=None, rule_marks_json=[], rules_json=[])


def shard(rows, language="it-IT"):
    return {"language": language, "setCode": "sv01", "cards": rows}


INDEX = {"sv01-001": ["decklimit_pokemon_charmander", "0x12345678"],
         "sv01-002": ["decklimit_pokemon_charmander", "0x11111111"]}


class Tests(unittest.TestCase):
    def test_only_fills_absent_and_idempotent(self):
        rows = [row(), row(suffix="__reverse"), row(number="002", hp=60, arc="0x11111111")]
        before = copy.deepcopy(rows)
        changed, rejected, _ = repair.enrich(shard(rows), INDEX, {})
        self.assertEqual(len(changed), 2)
        self.assertFalse(rejected)
        for previous, actual in zip(before, rows):
            previous["archetype_id"] = actual["archetype_id"]
            self.assertEqual(previous, actual)
        self.assertEqual(rows[2]["archetype_id"], "0x11111111")
        self.assertEqual(repair.enrich(shard(rows), INDEX, {})[0], [])

    def test_different_name_language_derived_and_invalid_identity_rejected(self):
        cases = [row(name="other"), row(suffix="__dex_test"), row(language="ja-JP")]
        broken = row()
        broken["collector_number_numerator"] = "999"
        cases.append(broken)
        for card in cases:
            self.assertFalse(repair.enrich(shard([card], card["language"]), INDEX, {})[0])
            self.assertIsNone(card["archetype_id"])

    def test_conflicting_gameplay_or_known_archetype_rejects_printing(self):
        for other in (row(suffix="__reverse", hp=80), row(suffix="__reverse", arc="0x99999999")):
            first = row()
            self.assertFalse(repair.enrich(shard([first, other]), INDEX, {})[0])
            self.assertIsNone(first["archetype_id"])

    def test_live_corroboration_conflict(self):
        first = row()
        entry = {"deckLimitID": first["deck_limit_id"], "archetypeID": "0x99999999"}
        self.assertFalse(repair.enrich(shard([first]), INDEX, {"sv01-001": entry})[0])
        entry["archetypeID"] = "0x12345678"
        self.assertEqual(repair.enrich(shard([first]), INDEX, {"sv01-001": entry})[2], 1)


if __name__ == "__main__":
    unittest.main()

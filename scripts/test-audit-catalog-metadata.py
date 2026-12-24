#!/usr/bin/env python3
"""Deterministic tests for the metadata audit, no network/real collection."""
import importlib.util
import json
from pathlib import Path
import sys
import unittest
from unittest.mock import patch

sys.dont_write_bytecode = True
spec=importlib.util.spec_from_file_location("metadata",Path(__file__).with_name("audit-catalog-metadata.py"))
m=importlib.util.module_from_spec(spec); spec.loader.exec_module(m)


def card(**overrides):
    values=dict(id="set-001_it-IT",variant_id="set-001_it-IT",language="it-IT",set_code="set",
                set_abbreviation="SET",name="Pokemon",card_type="pokemon",functional_card_id="func",
                deck_limit_id="decklimit_pokemon_pokemon",localized_name_key="local",collector_number_full="001",
                collector_number_numerator="001",collector_number_numeric=1,collector_number_denominator="",
                regulation_mark=None,illustrator="Artist",source_provider="tcgDex",archetype_id=None,
                rarity_designation="Common",rarity_icon=None,foil_type=None,foil_mask=None,
                pokemon_details_json=json.dumps(dict(hp=60,stage="Basic",types=["grass"],dexIDs=[1])),
                trainer_details_json=None,energy_details_json=None,rule_marks_json="[]",
                rules_json=json.dumps([{"attack":{"_0":{"name":"Move","cost":[]}}}]))
    values.update(overrides)
    return values


def run_card(r,prices=None,crosswalk=None):
    a=m.Audit()
    a.paper_card(r,{("it-IT","set"):{"abbreviation":"SET"}},crosswalk or {},prices or {})
    return a


class AuditTests(unittest.TestCase):
    def test_legitimate_nil_retreat_weakness_resistance_ability_damage(self):
        r=card()
        a=run_card(r)
        self.assertEqual(a.issues,[])
        # Basic energy has no effect; absence of illustrator is a coverage note only.
        r=card(card_type="energy",pokemon_details_json=None,energy_details_json='{"kind":{"basic":{}}}',
               rules_json="[]",illustrator=None)
        a=run_card(r)
        self.assertEqual([x["code"] for x in a.issues],["ILLUSTRATOR_ABSENT"])
        self.assertEqual(a.issues[0]["severity"],"coverage")

    def test_distinguish_malformed_from_coverage(self):
        r=card(pokemon_details_json='{"hp":-10,"types":["bad"],"dexIDs":[]}')
        codes={x["code"]:x["severity"] for x in run_card(r).issues}
        self.assertEqual(codes["HP_INVALID"],"error")
        self.assertEqual(codes["ENERGY_TYPE_INVALID"],"error")
        self.assertEqual(codes["DEX_IDS_ABSENT"],"coverage")
        # No mandatory English attack damage or attack cost required.
        self.assertNotIn("DAMAGE_INVALID",codes)

    def test_legacy_nested_market_map_exactly_one_row_error(self):
        r=card()
        p=dict(language="it-IT",source_provider="tcgDex",entries_json="[]",cardmarket_product_ids_json=json.dumps({
            "cardTrader":{r["id"]:123},"cardmarket":{r["id"]:456}}),cardtrader_blueprint_ids_json=None)
        a=run_card(r,{r["id"]:p})
        self.assertEqual([x["code"] for x in a.issues],["MARKET_MAP_LEGACY_NESTED"])
        self.assertEqual(a.scope_stats["it-IT"]["legacy_nested_market_map_variants"],1)
        p["cardmarket_product_ids_json"]=json.dumps({r["id"]:456})
        p["cardtrader_blueprint_ids_json"]=json.dumps({r["id"]:123})
        a=run_card(r,{r["id"]:p})
        self.assertEqual(a.issues,[])
        self.assertEqual(a.scope_stats["it-IT"]["exact_current_variant_cm"],1)
        self.assertEqual(a.scope_stats["it-IT"]["exact_current_variant_ct"],1)

    def test_explicit_market_quarantine_is_review_not_malformed(self):
        r=card()
        p=dict(language="it-IT",source_provider="tcgDex",entries_json="[]",
               cardmarket_product_ids_json=json.dumps("unverified-printing"),
               cardtrader_blueprint_ids_json=json.dumps({r["id"]:123}))
        a=run_card(r,{r["id"]:p})
        self.assertEqual([(x["code"],x["severity"]) for x in a.issues],
                         [("MARKET_IDENTITY_UNVERIFIED","review")])
        self.assertEqual(a.scope_stats["it-IT"]["cardmarket_unverified_printing"],1)
        self.assertEqual(a.scope_stats["it-IT"]["exact_current_variant_ct"],1)

    def test_archetype_crosswalk_guard(self):
        r=card()
        a=run_card(r,crosswalk={"set-001":[r["deck_limit_id"],"0x0123"]})
        self.assertEqual([x["code"] for x in a.issues],["MALIE_ARC_MISMATCH"])
        a=run_card(r,crosswalk={"set-001":["another","0x0123"]})
        self.assertEqual([x["code"] for x in a.issues],["MALIE_GUARD_REJECTED"])
        self.assertEqual(a.issues[0]["severity"],"review")

    def test_pocket_signed_source_number_not_error_and_separate_scope(self):
        a=m.Audit()
        payload=dict(code="SP",name="Special",englishName="Special",series="S",cards=[
            dict(number=-1,cardType="pokemon",name="Mew",englishName="Mew",rarity="AN",
                 health=70,element="psychic",stage="basic",retreatCost=1)])
        index={"pocket":{"sources":{},"sets":[{"file":{},"cardCount":1}]}}
        with patch.object(m.catalog_layout,"read",return_value=index),patch.object(m.catalog_layout,"verified",return_value=payload):
            a.pocket_inventory(Path("."))
        self.assertEqual(a.stats["pocket_cards"],1)
        self.assertEqual(a.stats["physical_variants"],0)
        self.assertEqual(a.issues[0]["severity"],"coverage")
        self.assertEqual(a.issues[0]["code"],"POCKET_NONPOSITIVE_SOURCE_ID")

    def test_identity_language_and_natural_number(self):
        first=card()
        second=card(language="ja-JP",id="set-001_ja-JP",variant_id="set-001_ja-JP")
        self.assertNotEqual(m.identity(first),m.identity(second))
        self.assertEqual(sorted(["TG10","10","TG2","2","001"],key=m.natural),["001","2","10","TG2","TG10"])
        self.assertTrue(m.synthetic(card(id="set-001_it-IT__dex_test")))
        self.assertFalse(m.synthetic(card()))
        self.assertEqual(m.safe("a https://example.com/art?private=secret"),"a [URL]")


if __name__=="__main__":
    unittest.main()

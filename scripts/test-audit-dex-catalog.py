#!/usr/bin/env python3
"""Synthetic audit fixtures; no Dex cache or personal data in tests."""
import importlib.util
import sys
import tempfile
import unittest
from pathlib import Path

spec=importlib.util.spec_from_file_location('audit_dex_catalog',Path(__file__).with_name('audit-dex-catalog.py'))
m=importlib.util.module_from_spec(spec);sys.modules[spec.name]=m;spec.loader.exec_module(m)


def row(artist='Artist A',dex=1,archetype=None,foil_type=None,damage=20,language='it-IT'):
    return dict(id=f'example-1_{language}',language=language,card_type='pokemon',illustrator=artist,
                archetype_id=archetype,foil_type=foil_type,deck_limit_id='example',pokemon_details_json=dict(dexIDs=[dex],hp=50,types=['grass'],stage='Basic',retreatCost=1),
                rules_json=[{'attack':{'_0':{'name':'Attack','cost':['grass'],'damage':{'amount':damage}}}}],rule_marks_json=[])


def printing(*rows,code='example',source='example-1'):
    return m.Printing(rows[0]['language'],code,source,'1',rows)


class AuditTests(unittest.TestCase):
    def test_exact_crosswalk_and_unique_padding_not_ambiguous(self):
        p=m.PaperIndex.__new__(m.PaperIndex);a=printing(row(),source='example-001');b=printing(row(),source='example-1a')
        p.printings={('it-IT',a.source_id):a};p.codes=['example'];p.sets={('it-IT','example'):{'coverage':'atLeastExpected'}};p.numbers={('it-IT','example','1'):[a]}
        self.assertEqual(p.resolve_crosswalk('example-001'),(a,'exact_source_id'))
        self.assertEqual(p.resolve_crosswalk('example-1'),(a,'unique_numeric_padding'))
        p.numbers['it-IT','example','1']=[a,b]
        self.assertEqual(p.resolve_crosswalk('example-1'),(None,'ambiguous_number'))
        self.assertEqual(p.resolve_crosswalk('example-1a'),(None,'target_absent'))
    def test_orphan_set_not_used(self):
        p=m.PaperIndex.__new__(m.PaperIndex);p.printings={};p.codes=['orphan'];p.sets={('it-IT','orphan'):{'coverage':'orphanSetMetadata'}}
        self.assertEqual(p.resolve_crosswalk('orphan-1'),(None,'target_set_quarantined'))
    def test_artist_species_corroboration_conflict_and_no_anchor(self):
        dex={'artist':'Artist A','nationalPokedexNumbers':[1],'supertype':'Pokémon'}
        self.assertEqual(m.identity_evidence(dex,printing(row()))['status'],'corroborated')
        self.assertEqual(m.identity_evidence(dex,printing(row(),row(artist='Artist B')))['status'],'conflict')
        self.assertEqual(m.identity_evidence({'supertype':'Pokémon'},printing(row()))['status'],'no_anchor')
        self.assertEqual(m.identity_evidence(dex,printing(row(dex=2)))['conflicts'],['species'])
    def test_finish_projection_not_invent_editions(self):
        dex={'variants':['normal','reverseHolo','pokeBallHolo','firstEdition','worldDeck']}
        result=m.finish_differences(dex,printing(row(foil_type='normal+stamp-1st-edition'),row(foil_type='reverse'),row(foil_type='reverse+foil-masterball')))
        self.assertEqual(result['missing_candidates'],['normal','pokeBallHolo'])
        self.assertEqual(result['extra_candidates'],['masterBallHolo'])
        self.assertEqual(result['unmapped_or_edition_specific'],['firstEdition','worldDeck'])
    def test_malie_ids_take_precedence_over_equal_raw_mechanics(self):
        self.assertEqual(m.reprint_status(printing(row(archetype='one')),printing(row(archetype='two'))),'malie_conflicts')
        self.assertEqual(m.reprint_status(printing(row(archetype='one')),printing(row(archetype='one',damage=90))),'malie_agrees')
        self.assertEqual(m.reprint_status(printing(row(archetype='one'),row(archetype='two')),printing(row())),'conflicting_provider_ids_within_printing')
    def test_equal_names_do_not_replace_mechanics(self):
        self.assertEqual(m.reprint_status(printing(row()),printing(row())), 'exact_raw_mechanics_agree')
        self.assertEqual(m.reprint_status(printing(row()),printing(row(damage=30))), 'raw_mechanics_differ_review')
        incomplete=row();incomplete['pokemon_details_json'].pop('retreatCost')
        self.assertEqual(m.reprint_status(printing(row()),printing(incomplete)), 'insufficient_mechanics_review')
        self.assertEqual(m.reprint_status(printing(row()),printing(row(language='ja-JP'))),'different_language')
    def test_flavor_and_order_of_rule_marks_not_gameplay(self):
        a=row();b=row();a['rules_json'].append({'textBox':{'_0':{'kind':'flavor','text':'one'}}});b['rules_json'].append({'textBox':{'_0':{'kind':'flavor','text':'two'}}})
        a['rule_marks_json']=[{'a':{}},{'b':{}}];b['rule_marks_json']=list(reversed(a['rule_marks_json']))
        self.assertEqual(m.mechanics_signature(a),m.mechanics_signature(b))
    def test_backup_directory_not_read(self):
        with tempfile.TemporaryDirectory() as temp:
            folder=Path(temp)/'DEX';folder.mkdir();(folder/'private_backup.json').write_text('not a catalogue')
            with self.assertRaisesRegex(ValueError,'not the backup folder'):m.load_dex(folder)

if __name__=='__main__':unittest.main()

#!/usr/bin/env python3
"""Finish-matching regressions; no network or private data."""
import runpy
import unittest
from pathlib import Path
module = runpy.run_path(str(Path(__file__).with_name('generate-tcgl-artwork-index.py')))
match = module['material_for']

def row(effect, mask, rarity='Rare'):
    return {'Foil Effect':effect,'Foil Mask':mask,'longFormID':f'Card_set_1_std_{rarity}_{effect}_{mask}'}

class FinishTests(unittest.TestCase):
    def test_exact_ball(self):
        rows=[('std',row('SvHolo','Holo')),('ph',row('FlatSilver','Reverse')),
              ('sph',row('Rainbow','Etched','PokeBallCommon')),('mph',row('Rainbow','Etched','MasterBallUncommon'))]
        self.assertEqual(match({'foil_type':'reverse+foil-masterball'},rows)['material'],'MaterialManifest_mph')
        self.assertEqual(match({'foil_type':'reverse+foil-pokeball'},rows)['material'],'MaterialManifest_sph')
        self.assertTrue(match({'foil_type':'reverse+foil-masterball'},rows)['etch'])
        self.assertEqual(match({'foil_type':'reverse'},rows)['material'],'MaterialManifest_ph')

    def test_two_indistinguishable_parallels_are_not_guessed(self):
        rows=[('ph',row('FlatSilver','Reverse')),('ph2',row('FlatSilver','Reverse'))]
        for finish in ['reverse','reverse+foil-energy','reverse+foil-duskball']:
            self.assertIsNone(match({'foil_type':finish},rows))

    def test_verified_motifs_are_not_inferred_from_suffix(self):
        rows=[('ph',row('FlatSilver','Reverse')),('ph2',row('FlatSilver','Reverse'))]
        proof={'reverse+foil-energy':'MaterialManifest_ph2','reverse+foil-duskball':'MaterialManifest_ph'}
        self.assertEqual(match({'foil_type':'reverse+foil-energy'},rows,proof)['material'],'MaterialManifest_ph2')
        self.assertEqual(match({'foil_type':'reverse+foil-duskball'},rows,proof)['material'],'MaterialManifest_ph')
        self.assertIsNone(match({'foil_type':'reverse'},rows,proof))

    def test_laminated_ball_uses_whiteplate_without_etch(self):
        rows=[('sph',row('FlatSilver','ReverseLaminatePokeBall','PokeBallRare')),
              ('mph',row('FlatSilver','ReverseLaminateMasterBall','MasterBallRare'))]
        for kind,suffix in [('pokeball','sph'),('masterball','mph')]:
            plan=match({'foil_type':'reverse+foil-'+kind},rows)
            self.assertEqual(plan['material'],'MaterialManifest_'+suffix)
            self.assertTrue(plan['foil'])
            self.assertFalse(plan['etch'])

    def test_physical_30th_regular_never_receives_digital_foil(self):
        plan = match({'foil_type':'normal+stamp-30th-anniversary','set_code':'30th'},[('std',row('Rainbow','Holo'))])
        self.assertFalse(plan['foil'])
        self.assertFalse(plan['etch'])
        self.assertTrue(match({'foil_type':'holo+stamp-30th-anniversary','set_code':'30th'},[('std',row('SvUltra','Etched'))])['etch'])

    def test_stamp_and_wrong_finish_unproven(self):
        rows=[('std',row('SvHolo','Holo'))]
        self.assertIsNone(match({'foil_type':'holo+stamp-set-logo'},rows))
        self.assertIsNone(match({'foil_type':None},rows))
        self.assertIsNone(match({'foil_type':'holo'},rows*2))

class RenumberedRosterTests(unittest.TestCase):
    def test_bijective_match_distinguishes_legend_halves_and_rejects_ambiguity(self):
        def target(id, rules):
            return {'id':id,'name':'Darkrai & Cresselia LEGGENDA','card_type':'pokemon',
                    'pokemon_details_json':{'hp':150},'rules_json':rules}
        def source(number, attack):
            return ('me5-5c',number,'std',{'IT Card Name':'Darkrai & Cresselia LEGGENDA',
                    'LocalizedCardName':'Darkrai & Cresselia LEGGENDA','HP':150,'EN Type':'PD',
                    'Foil Effect':'ClassicFoil','Foil Mask':'Etched','archetypeID':'hash-'+number,
                    'IT Attack Name':attack})
        cards=[target('subset-019',[]),target('subset-020',[{'attack':{'_0':{'name':'Crisi Perduta'}}}])]
        rows=[source('17','Crisi Perduta'),source('16','')]
        match=module['match_renumbered_roster']
        result=match(cards,rows)
        self.assertEqual(result['subset-019'][1],'16')
        self.assertEqual(result['subset-020'][1],'17')
        self.assertEqual(match(cards,[source('16',''),source('17','')]),{})
        self.assertEqual(match(cards,rows[:1]),{})

class ParallelMotifTests(unittest.TestCase):
    def test_mask_proof_accepts_swapped_materials_and_rejects_ambiguity(self):
        classify = runpy.run_path(str(Path(__file__).with_name('audit-tcgl-parallel-motifs.py')))['classify']
        poke = (1, 1, 0, 0, 1, 1, 0, 0) * 16
        dusk = (1, 0, 1, 0, 1, 0, 1, 0) * 16
        energy = (0, 1, 1, 0, 0, 1, 1, 0) * 16
        templates = {'pokeball':poke,'duskball':dusk}
        self.assertEqual(classify({'MaterialManifest_ph':dusk,'MaterialManifest_ph2':energy},templates,'duskball'),
                         {'reverse+foil-duskball':'MaterialManifest_ph','reverse+foil-energy':'MaterialManifest_ph2'})
        self.assertIsNone(classify({'ph':dusk,'ph2':poke},templates,'duskball'))
        self.assertIsNone(classify({'ph':dusk,'ph2':energy},templates,'pokeball'))
        self.assertIsNone(classify({'ph':dusk,'ph2':(-1,)*128},templates,'duskball'))

if __name__=='__main__': unittest.main()

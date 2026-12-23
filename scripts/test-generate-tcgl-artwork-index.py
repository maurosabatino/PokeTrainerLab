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

if __name__=='__main__': unittest.main()

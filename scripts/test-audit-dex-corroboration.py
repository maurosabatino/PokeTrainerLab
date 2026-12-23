import importlib.util
import unittest
from pathlib import Path

spec=importlib.util.spec_from_file_location('audit_corrob',Path(__file__).with_name('audit-dex-corroboration.py'))
m=importlib.util.module_from_spec(spec);spec.loader.exec_module(m)

class CorroborationTests(unittest.TestCase):
    def test_exact_set_code_is_not_enough(self):
        local={'code':'ABC','name':'Local name','releaseDate':'2020-01-01'}
        row={'code':'ABC','catalog':'japanese','language':'ja','name':'Different','released':{'date':'2020-01-01'}}
        self.assertIsNone(m.choose_public_set(local,[row]))
        correct={**row,'name':'Local name'}
        self.assertEqual(m.choose_public_set(local,[row,correct]),correct)
        self.assertIsNone(m.choose_public_set(local,[correct,correct]))
    def test_identity_conflicts_not_suppressed(self):
        dex={'name':'Creature','artist':'Artist A','nationalPokedexNumbers':[1],'supertype':'Pokémon'}
        public={'englishName':'Creature','artists':[{'name':'Artist A'}],'species':[{'id':1}],'cardType':'pokemon'}
        self.assertEqual(m.exact_identity(dex,public),'corroborated')
        self.assertEqual(m.exact_identity(dex,{**public,'artists':[{'name':'Different'}]}),'artist_conflict')
        self.assertEqual(m.exact_identity(dex,{**public,'englishName':'Other'}),'name_conflict_or_missing')
    def test_existing_generic_reverse_is_reclassification_candidate(self):
        public={'variants':[{'role':'standard','finish':'non_holo'},{'role':'parallel','finish':'energy_symbol'},{'role':'parallel','finish':'poke_ball'}]}
        ptl={'ptl_finish_codes':['normal','reverse','reverse+foil-energy']}
        self.assertEqual(m.action_hint(ptl,public,'pokeBallHolo'),'possible_reclassify_generic_reverse')
        self.assertEqual(m.action_hint({'ptl_finish_codes':['normal','reverse']},public,'pokeBallHolo'),'ambiguous_generic_reverse')
        self.assertEqual(m.action_hint({'ptl_finish_codes':['normal']},public,'pokeBallHolo'),'possible_missing_printing')
        public['variants'].append({'role':'parallel','finish':'reverse_holo'})
        self.assertEqual(m.action_hint(ptl,public,'pokeBallHolo'),'possible_additional_parallel')

if __name__=='__main__':unittest.main()

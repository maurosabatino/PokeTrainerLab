import importlib.util
import unittest
from pathlib import Path
spec=importlib.util.spec_from_file_location('finishes',Path(__file__).with_name('generate-japanese-finish-corrections.py'))
m=importlib.util.module_from_spec(spec);spec.loader.exec_module(m)

class CorrectionEvidenceTests(unittest.TestCase):
    def fixture(self):
        normal={'id':'A-1_ja-JP','variant_id':'A-1_ja-JP','foil_type':None}
        generic={'id':'A-1_ja-JP__reverse','variant_id':'A-1_ja-JP__reverse','foil_type':'reverse','foil_mask':'reverse','name':'Test','collector_number_numerator':'1'}
        public={'variants':[{'id':'normal','finish':'non_holo'},{'id':'poke','finish':'poke_ball'}]}
        match=m.match_layout([normal,generic],public)
        detail={'id':'A-1','name':'Test','localId':'001','variants_detailed':[{'type':'normal','thirdParty':{'cardmarket':1}},{'type':'reverse','variantId':'generic','thirdParty':{'cardmarket':2}}]}
        return match,detail
    def test_exact_marketplace_identity(self):
        match,detail=self.fixture(); market={'variants':{'normal':{'cardmarket':{'product':1}},'poke':{'cardmarket':{'product':2}}}}
        result,reason=m.verify_marketplace_join(detail,match,market)
        self.assertIsNone(reason);self.assertEqual(result['evidence'],'same_marketplace_product');self.assertEqual(result['toType'],'reverse+foil-pokeball')
    def test_complement_requires_other_products_uniquely_match(self):
        match,detail=self.fixture();market={'variants':{'normal':{'cardmarket':{'product':1}},'poke':{'tcgplayer':{'product':10}}}}
        result,reason=m.verify_marketplace_join(detail,match,market)
        self.assertEqual(result['evidence'],'unique_complement_with_other_products_matched')
        market['variants']['normal']['cardmarket']['product']=7
        self.assertEqual(m.verify_marketplace_join(detail,match,market),(None,'complement_unproven'))
    def test_conflicting_product_ids_rejected(self):
        match,detail=self.fixture();market={'variants':{'poke':{'cardmarket':{'product':99}}}}
        self.assertEqual(m.verify_marketplace_join(detail,match,market),(None,'marketplace_conflict'))
    def test_explicit_generic_public_reverse_not_reclassified(self):
        match,_=self.fixture();row=match[0];public={'variants':[{'id':'reverse','finish':'reverse_holo'}]}
        self.assertIsNone(m.match_layout([row],public))

if __name__=='__main__':unittest.main()

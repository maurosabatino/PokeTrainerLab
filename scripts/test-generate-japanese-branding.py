import importlib.util
import unittest
from pathlib import Path

spec=importlib.util.spec_from_file_location('branding',Path(__file__).with_name('generate-japanese-branding.py'))
branding=importlib.util.module_from_spec(spec); spec.loader.exec_module(branding)

class BrandingIdentityTests(unittest.TestCase):
    def test_split_set_titles_distinguish_same_upstream_code(self):
        black={'code':'BW1','name':'ブラックコレクション','released':{'date':'2010-12-17'},'catalog':'japanese','language':'ja'}
        white={**black,'name':'ホワイトコレクション'}
        local={'code':'BW1b','name':white['name'],'release_date':'2010-12-17'}
        self.assertEqual(branding.select_cardcorpus(local,[black,white]),white)
    def test_repeated_source_placeholders_rejected(self):
        triplet={'code':'SV1a','name':'トリプレットビート','released':{'date':'2023-03-10'},'catalog':'japanese','language':'ja'}
        self.assertIsNone(branding.select_cardcorpus({'code':'CS1a','name':triplet['name'],'release_date':'2024-04-26'},[triplet]))
    def test_duplicate_publisher_identity_is_not_guessed(self):
        row={'productTitle':'拡張パック「アビスアイ」','releaseDate':'2026年 5月22日（金）'}
        local={'name':'アビスアイ','release_date':'2026-05-22'}
        self.assertEqual(branding.select_publisher(local,[row]),row)
        self.assertIsNone(branding.select_publisher(local,[row,row]))
    def test_english_translation_requires_exact_date(self):
        vs={'code':'VS','name':'Pokémon VS','englishName':'Pokémon VS','released':{'date':'2001-07-19'},'catalog':'japanese','language':'ja'}
        local={'code':'VS1','name':'ポケモンカード★VS','release_date':'2001-07-19'}
        self.assertEqual(branding.select_cardcorpus(local,[vs],'Pokémon Card VS'),vs)
        self.assertIsNone(branding.select_cardcorpus({**local,'release_date':'2001-07-20'},[vs],'Pokémon Card VS'))

if __name__=='__main__':unittest.main()

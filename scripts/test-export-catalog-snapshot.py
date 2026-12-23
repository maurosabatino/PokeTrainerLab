#!/usr/bin/env python3
import importlib.util
import json
from pathlib import Path
import sqlite3
import unittest
spec=importlib.util.spec_from_file_location('exporter',Path(__file__).with_name('export-catalog-snapshot.py'))
m=importlib.util.module_from_spec(spec);spec.loader.exec_module(m)


def fixture():
    db=sqlite3.connect(':memory:')
    for table,cols in [('series',m.SERIES),('card_set',m.SETS),('pokemon_card',m.CARDS)]:
        ints={'number_of_set','sort_order','records_count','total_count','collector_number_numeric','legal_standard','legal_expanded'}
        db.execute('create table '+table+' ('+', '.join(c+(' INTEGER' if c in ints else ' TEXT') for c in cols)+')')
    def add(table,cols,values):db.execute('insert into '+table+' values('+','.join('?'*len(cols))+')',[values.get(c) for c in cols])
    add('series',m.SERIES,dict(id='s',name='Series',number_of_set=1,sort_order=1))
    add('card_set',m.SETS,dict(code='set',language='it-IT',name='Set',abbreviation='SET',records_count=2,total_count=2,legal_standard=0,legal_expanded=1,resource_path='',hash='h',series_id='s',sort_order=1))
    card=dict(id='set-1_it-IT',variant_id='set-1_it-IT',language='it-IT',set_code='set',collector_number_numerator='1',source_provider='tcgDex',pokemon_details_json='{"types":["fairy"]}',rule_marks_json='[]',rules_json='[]',image_front='https://assets.tcgdex.net/it/test/test/1/high.webp')
    add('pokemon_card',m.CARDS,card)
    add('pokemon_card',m.CARDS,dict(card,id='set-1_it-IT__dex_secret',variant_id='set-1_it-IT__dex_secret'))
    db.execute('create table card_ownership(secret TEXT)');db.execute("insert into card_ownership values('DO NOT EXPORT')")
    db.commit();return db

class ExportTests(unittest.TestCase):
    def test_public_whitelist_and_determinism(self):
        db=fixture();p,manifest,excluded=m.snapshot(db);self.assertEqual(p,m.snapshot(db)[0]);self.assertEqual(excluded,1);self.assertEqual(manifest['cardCount'],1);self.assertEqual(manifest['coverage'],{'belowExpected':1});self.assertFalse(manifest['completeGlobalCatalog']);self.assertNotIn(b'DO NOT EXPORT',b''.join(p.values()));self.assertNotIn(b'__dex_secret',b''.join(p.values()));self.assertEqual(json.loads(p['international/it-IT/sets/set.json'])['cards'][0]['pokemon_details_json'],{'types':['fairy']})
    def test_reject_signed_and_private_url(self):
        for url in ('https://assets.tcgdex.net/path?token=secret','https://me:password@assets.tcgdex.net/path','https://localhost/a','file:///Users/mauro/private'):
            self.assertRaises(ValueError,m.public_url,url)

if __name__=='__main__':unittest.main()

#!/usr/bin/env python3
"""Lossless migration regression against the last committed flat catalogue."""
import argparse
import json
from pathlib import Path
import subprocess
import unittest
import catalog_layout as layout

class PartitionTests(unittest.TestCase):
    def test_exact_keys_aliases_and_languages_round_trip(self):
        repair={'schemaVersion':1,'cards':{'it-IT|foo-bar|1':['it'],'ja-JP|foo-bar|1':['jp']},'branding':{'it-IT|foo-bar':['logo']},'printings':{'ja-JP|foo-bar|1|foo-bar-001_ja-JP__holo':['holo']}}
        english={'schemaVersion':1,'source':{'x':'y'},'entries':{'foo-bar-1':'en'},'numericAliases':{'foo-bar-001':'alias'},'ambiguousNumericKeys':['foo-bar-2']}
        local={'schemaVersion':1,'evidence':{'it':'source'},'entries':{'it-IT':{'foo-bar-1':'it'}}}
        parts=layout.partition_artwork(repair,english,local)
        self.assertEqual(len(parts),3)
        self.assertEqual(layout.assemble_artwork(list(parts.values()),layout.artwork_provenance(repair,english,local)),(repair,english,local))
        self.assertEqual(layout.set_for_lookup('foo-bar-001'),'foo-bar')
    def test_invalid_component_rejected(self):
        for name in ('..','a/b','a\\b',''):
            with self.assertRaises(ValueError): layout.token(name)

def compare(revision):
    rel='PokeTrainerLabData/Sources/PokeTrainerLabData/'
    def old(path):return json.loads(subprocess.check_output(['git','show',revision+':'+rel+path],cwd=layout.ROOT))
    repair,english,localized,pocket=[old('Resources/'+name) for name in layout.OLD_FILES]
    actual=layout.read_artwork();assert actual==(repair,english,localized),'artwork entries/ordered URL priorities changed'
    assert layout.read_pocket()==pocket,'Pocket metadata, cards, order or sources changed'
    previous=old('CatalogSnapshot/'+layout.PHYSICAL_MANIFEST);now=layout.read(layout.CATALOG/'paper'/layout.PHYSICAL_MANIFEST)
    before={(s['language'],s['setCode']):{k:v for k,v in s.items() if k!='path'} for s in previous['shards']}
    after={(s['language'],s['setCode']):{k:v for k,v in s.items() if k!='path'} for s in now['shards']}
    assert before==after,'paper shard bytes/counts changed'
    assert previous['series']==now['series'],'series bytes changed'
    print(f"Lossless vs {revision}: {len(before)} paper shards / {now['cardCount']} records (identical hashes), {len(repair['cards'])} repair, {len(repair['branding'])} branding, {len(repair['printings'])} exact printing keys, {len(english['entries'])} English entries, {len(english['numericAliases'])} aliases, {len(pocket['sets'])} Pocket sets / {sum(len(s['cards']) for s in pocket['sets'])} cards (all values identical)")

if __name__=='__main__':
    parser=argparse.ArgumentParser();parser.add_argument('--compare-revision');args=parser.parse_args()
    result=unittest.TextTestRunner().run(unittest.defaultTestLoader.loadTestsFromTestCase(PartitionTests))
    if not result.wasSuccessful():raise SystemExit(1)
    if args.compare_revision:compare(args.compare_revision)

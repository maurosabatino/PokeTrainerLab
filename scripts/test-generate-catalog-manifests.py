#!/usr/bin/env python3
import hashlib
import importlib.util
import json
from pathlib import Path
import tempfile
import unittest

spec=importlib.util.spec_from_file_location('generator',Path(__file__).with_name('generate-catalog-manifests.py'))
m=importlib.util.module_from_spec(spec);spec.loader.exec_module(m)

class ManifestTests(unittest.TestCase):
    def test_domain_reproducibility_and_corruption(self):
        with tempfile.TemporaryDirectory() as tmp:
            p=Path(tmp);a=p/'PokedexSpeciesNames.json'; b=p/'dex-import-crosswalk-v1.json'
            a.write_text('{"en":{"1":"Pikachu"}}'); b.write_text('{"schemaVersion":1,"entries":{},"sourceSHA256":{},"source":"s","revision":"r"}')
            first=m.build(p,'PokeTrainerLabDomain');self.assertEqual(first,m.build(p,'PokeTrainerLabDomain'))
            manifest=json.loads(first);self.assertFalse(manifest['completeGlobalCatalog']);self.assertEqual(len(manifest['resources']),2)
            self.assertEqual(manifest['resources'][0]['sha256'],hashlib.sha256(a.read_bytes()).hexdigest())
            a.write_text('{"en":{"1":"Bulbasaur"}}');self.assertNotEqual(first,m.build(p,'PokeTrainerLabDomain'))
            b.write_text('{"schemaVersion":2,"entries":{}}');self.assertRaises(ValueError,m.build,p,'PokeTrainerLabDomain')
            b.unlink();self.assertRaises(ValueError,m.build,p,'PokeTrainerLabDomain')
    def test_duplicate_keys_and_invalid_shapes(self):
        self.assertRaises(ValueError,json.loads,'{"x":1,"x":2}',object_pairs_hook=m.unique_object)
        self.assertRaises(ValueError,m.validate,'catalogRepair',{'schemaVersion':1,'cards':{'k':'not list'},'branding':{}})
        self.assertRaises(ValueError,m.validate,'catalogRepair',{'schemaVersion':True,'cards':{},'branding':{}})
    def test_unknown_resource_fails(self):
        with tempfile.TemporaryDirectory() as tmp:
            p=Path(tmp);(p/'unknown.json').write_text('{}');self.assertRaises(ValueError,m.build,p,'PokeTrainerLabDomain')

if __name__=='__main__':unittest.main()

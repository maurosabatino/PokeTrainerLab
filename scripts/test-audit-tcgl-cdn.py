#!/usr/bin/env python3
"""Offline invariants for the public asset manifest auditor."""
import importlib.util
from pathlib import Path
import unittest

spec = importlib.util.spec_from_file_location('audit_cdn', Path(__file__).with_name('audit-tcgl-cdn.py'))
audit = importlib.util.module_from_spec(spec)
spec.loader.exec_module(audit)
BASE = 'https://cdn.studio-prod.pokemon.com/rainier/Content/StandaloneOSX/1.45.1/'


class CDNAuditTests(unittest.TestCase):
    def test_exact_published_paths(self):
        self.assertEqual(audit.manifest_url(BASE, '10101_0000', 'it'),
                         BASE + '10101_0000/manifest_it_10101_0000')
        self.assertEqual(audit.bundle_url(BASE, '10101_0000', 'me1_it_074', ''),
                         BASE + '10101_0000/me1_it_074')
        self.assertEqual(audit.bundle_url(BASE, '10101_0000', 'me1_it_074', '0.0/cards/'),
                         BASE + '10101_0000/cards/me1_it_074')

    def test_only_direct_publisher_and_valid_paths(self):
        for url in ['http://cdn.studio-prod.pokemon.com/file',
                    'https://cdn.studio-prod.pokemon.com.evil.example/file',
                    'https://cdn.studio-prod.pokemon.com/file?token=abc',
                    'https://cdn.studio-prod.pokemon.com/a/../file',
                    'https://cdn.studio-prod.pokemon.com/%2e%2e/file']:
            with self.assertRaises(ValueError):
                audit.validate_url(url)
        with self.assertRaises(ValueError):
            audit.bundle_url(BASE, '10101_0000', 'me1_it_074', '../private/')
        with self.assertRaises(ValueError):
            audit.bundle_url(BASE, '10101_0000', 'not_a_card', '')

    def test_catalog_filters_locale_and_rejects_duplicate(self):
        row = {'assetName': 'me1_it_074', 'hash': 'a'*32, 'crc': 123, 's3Folder': '', 'dependencies': []}
        others = [{'assetName': 'me1_en_074'}, {'assetName': 'sounds'}, row]
        self.assertEqual(len(audit.collect(others, BASE, '10101_0000', 'it')), 1)
        with self.assertRaises(ValueError):
            audit.collect([row, row], BASE, '10101_0000', 'it')

    def test_revisions_are_not_guessed(self):
        a = {'hash128': 'a'*32, 'directory': '10101_0000'}
        b = {'hash128': 'b'*32, 'directory': '20261217_1700'}
        self.assertIsNone(audit.choose_candidate([a, b], set()))
        self.assertEqual(audit.choose_candidate([a, b], {'a'*32}), a)
        self.assertIsNone(audit.choose_candidate([a, b], {'a'*32, 'b'*32}))
        self.assertEqual(audit.choose_candidate([a], set()), a)


if __name__ == '__main__':
    unittest.main()

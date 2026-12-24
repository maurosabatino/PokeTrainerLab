#!/usr/bin/env python3
import importlib.util
from pathlib import Path
import unittest

spec = importlib.util.spec_from_file_location('audit_empty', Path(__file__).with_name('audit-japanese-empty-sets.py'))
audit = importlib.util.module_from_spec(spec)
spec.loader.exec_module(audit)


class EmptySetsTests(unittest.TestCase):
    def setUp(self):
        self.card = {'id': '001', 'number': {'printed': '001/010'}, 'name': 'テスト'}
        self.text = {**self.card, 'checked': 'source', 'text': {
            'kind': 'pokemon', 'hp': 60, 'types': ['Grass'], 'stage': 'Basic',
            'retreat': 1, 'weakness': [], 'resistance': [], 'rules': [],
            'abilities': [], 'attacks': [{'name': 'Test', 'cost': ['Grass'], 'damage': '10'}],
        }}

    def test_explicit_stats_complete(self):
        self.assertEqual(audit.gameplay_status(self.card, self.text), 'structurally_complete')

    def test_missing_is_not_empty(self):
        del self.text['text']['resistance']
        self.assertEqual(audit.gameplay_status(self.card, self.text), 'incomplete_gameplay')

    def test_evolution_requires_previous_stage(self):
        self.text['text']['stage'] = 'Stage 1'
        self.assertEqual(audit.gameplay_status(self.card, self.text), 'incomplete_gameplay')

    def test_uncertainty_and_identity(self):
        self.text['unsure'] = ['attack']
        self.assertEqual(audit.gameplay_status(self.card, self.text), 'uncertain_transcription')
        self.text['number'] = {'printed': '001/011'}
        self.assertEqual(audit.gameplay_status(self.card, self.text), 'identity_mismatch')

    def test_set_identity_is_not_code_alone(self):
        local = {'code': 'S1', 'name': 'テスト', 'releaseDate': '2020-01-01'}
        source = {'catalog': 'japanese', 'language': 'ja', 'code': 'S1', 'name': 'テスト'}
        self.assertIsNone(audit.select_set(local, [{**source, 'name': '別'}]))
        self.assertIsNone(audit.select_set(local, [source, source]))
        self.assertEqual(audit.select_set(local, [source]), source)


if __name__ == '__main__':
    unittest.main()

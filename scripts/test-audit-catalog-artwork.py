#!/usr/bin/env python3
"""Deterministic tests for artwork audit; no network or app database."""
import io
import pathlib
import runpy
import tempfile
import unittest
from unittest.mock import patch
from urllib.error import HTTPError
from PIL import Image

M = runpy.run_path(str(pathlib.Path(__file__).with_name('audit-catalog-artwork.py')))


class ArtworkAuditTests(unittest.TestCase):
    def test_decode_complete_and_invalid(self):
        data = io.BytesIO()
        Image.new('RGB', (12, 16), 'green').save(data, format='PNG')
        decoded = M['decode_image'](data.getvalue())
        self.assertEqual((decoded['status'], decoded['width'], decoded['height']), ('available', 12, 16))
        self.assertEqual(M['decode_image'](b'not an image')['status'], 'invalid_image')

    def test_http_failure_classification(self):
        for code, expected in [(404, 'missing'), (410, 'missing'), (403, 'provider_denied'), (429, 'provider_denied'), (503, 'inconclusive_http')]:
            with self.subTest(code=code):
                url = 'https://example.com/image'
                error = HTTPError(url, code, 'test', {'Retry-After':'30'}, io.BytesIO())
                with patch.dict(M['fetch'].__globals__, {'build_opener': lambda *_: type('Opener', (), {'open':lambda *args, **kwargs: (_ for _ in ()).throw(error)})()}):
                    raw, status = M['fetch'](url, 1024)
                self.assertIsNone(raw)
                self.assertEqual(status['status'], expected)

    def test_fallback_and_cache_do_not_claim_online(self):
        resolve = M['result_status']
        self.assertEqual(resolve(['a', 'b'], {'a':{'status':'missing'},'b':{'status':'available'}}), ('available','b'))
        self.assertEqual(resolve(['a'], {'a':{'status':'missing','cache':{'status':'available'}}}), ('cached_only','a'))
        self.assertEqual(resolve(['a','b'], {'a':{'status':'missing'}}), ('inconclusive',None))
        self.assertEqual(resolve(['a'], {'a':{'status':'missing'}}), ('unavailable',None))
        self.assertEqual(resolve([], {}), ('missing_reference',None))

    def test_exact_pocket_and_english(self):
        row = dict(language='it-IT', storedArtworkLanguage='en-US', storedCandidates=['https://example.com/en'])
        self.assertEqual(M['language_result'](row,row['storedCandidates'][0]), 'english_fallback')
        row.update(storedArtworkLanguage='it-IT', storedCandidates=['https://example.com/it','https://example.com/en'])
        self.assertEqual(M['language_result'](row,row['storedCandidates'][0]), 'exact_declared')
        self.assertEqual(M['language_result'](row,row['storedCandidates'][1]), 'english_fallback')

    def test_deduplicate_http_and_preserve_fragment_identities(self):
        base='https://example.com/legend.png'
        row=dict(visible=True, gridCandidates=[base+'#left'], detailCandidates=[base+'#right'])
        jobs, invalid=M['job_plan']({'cards':[row,row],'sets':[]}, pathlib.Path('.'), {})
        self.assertEqual(list(jobs), [base]); self.assertEqual(len(jobs[base].refs),2)
        self.assertEqual(invalid,{})

    def test_resume_hash_and_provider_stop(self):
        with tempfile.TemporaryDirectory() as out:
            path=pathlib.Path(out)/'audit.sqlite'
            checkpoint=M['Checkpoint'](path,'inventory','catalog')
            job=M['Job']('https://example.com/image',refs={'https://example.com/image':{}})
            checkpoint.put(job, {job.url:{'status':'missing'}})
            checkpoint.stop_host('example.com', {'http':429,'retry_after':'30'})
            checkpoint.flush(); checkpoint.db.close()
            resumed=M['Checkpoint'](path,'inventory','catalog')
            self.assertIn(job.url,resumed.done)
            self.assertEqual(resumed.results[job.url]['status'],'missing')
            self.assertEqual(resumed.stops['example.com']['http'],429)
            resumed.db.close()
            with self.assertRaises(ValueError):
                M['Checkpoint'](path,'different inventory','catalog')


if __name__ == '__main__':
    unittest.main()

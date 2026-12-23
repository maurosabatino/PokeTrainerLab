#!/usr/bin/env python3
import importlib.util
from pathlib import Path
import struct
import unittest

spec = importlib.util.spec_from_file_location('audit_tcgl', Path(__file__).with_name('audit-tcgl-local-cache.py'))
audit = importlib.util.module_from_spec(spec)
spec.loader.exec_module(audit)


def string(value):
    raw = value.encode()
    size = len(raw)
    prefix = bytearray()
    while size >= 128:
        prefix.append((size & 127) | 128)
        size >>= 7
    prefix.append(size)
    return bytes(prefix) + raw


def fixture():
    cols = [('cardID', 'System.String'), ('archetypeID', 'System.Int32'), ('optional', 'System.String')]
    header = b'\x00' + string('TEST_IT') + struct.pack('<I', len(cols))
    header += b''.join(string(name) + string(kind) for name, kind in cols)
    row = b'\x00' + string('test_1') + b'\x00' + struct.pack('<i', 1749791658) + b'\x01'
    return header + struct.pack('<I', 1) + row


class LocalCacheTests(unittest.TestCase):
    def test_exact_typed_table(self):
        name, columns, rows = audit.decode_table(fixture())
        self.assertEqual(name, 'TEST_IT')
        self.assertEqual(len(columns), 3)
        self.assertEqual(rows, [{'cardID': 'test_1', 'archetypeID': 1749791658, 'optional': None}])

    def test_truncation_and_trailing_bytes_are_rejected(self):
        for invalid in [fixture()[:-1], fixture() + b'\x00', b'\x01' + fixture()[1:]]:
            with self.assertRaises(ValueError):
                audit.decode_table(invalid)

    def test_unicode_multibyte_length(self):
        value = 'è' * 100
        self.assertEqual(audit.Reader(string(value)).string(), value)

    def test_archetype_bytes_and_private_fields(self):
        self.assertEqual(audit.archetype_key(1749791658), '0xaab34b68')
        self.assertEqual(audit.archetype_key(-1), '0xffffffff')
        row = audit.catalog_row({'cardID': 'test', 'archetypeID': 1749791658, 'quantity': 7, 'secret': 'x'})
        self.assertNotIn('quantity', row)
        self.assertNotIn('secret', row)
        self.assertEqual(row['archetypeID'], '0xaab34b68')


if __name__ == '__main__':
    unittest.main()

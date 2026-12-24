#!/usr/bin/env python3
"""Read only the installed game's non-account card tables and asset bundles.

Outputs stay in ignored build/. No app code execution, credentials, network
requests, game writes, or redistribution of card text/textures. Optional
UnityPy==1.25.4 reads already downloaded UnityFS bundles.
"""
import argparse
import base64
from collections import Counter, defaultdict
import hashlib
import io
import json
from pathlib import Path
import re
import struct

ROOT = Path(__file__).resolve().parents[1]
APP_ID = 'com.pokemon.pokemontcgl'
TABLE_NAME = re.compile(r'card-database-[a-zA-Z0-9._+-]+_(?:it|en|de|es|fr|ptbr|la)_\d+\.\d+\.json')
BUNDLE_NAME = re.compile(r'[a-z0-9-]+_(?:it|en|de|es|fr|ptbr|la)_[a-z0-9]+(?:_[a-z0-9-]+)?')
VALUE_FORMATS = {
    'System.Int32': '<i', 'System.UInt32': '<I', 'System.Int64': '<q',
    'System.UInt64': '<Q', 'System.Double': '<d', 'System.Single': '<f',
    'System.Byte': 'B', 'System.Boolean': '?', 'System.Int16': '<h',
    'System.UInt16': '<H', 'System.SByte': 'b',
}
MAX_FILE = 16 * 1024 * 1024


def digest(raw):
    return hashlib.sha256(raw).hexdigest()


def read_file(path, limit=MAX_FILE):
    if path.is_symlink() or not path.is_file() or path.stat().st_size > limit:
        raise ValueError(f'not a bounded regular file: {path.name}')
    return path.read_bytes()


class Reader:
    def __init__(self, data):
        self.data = io.BytesIO(data)
        self.length = len(data)

    def bytes(self, count):
        if count < 0 or count > self.length - self.data.tell():
            raise ValueError('truncated table')
        return self.data.read(count)

    def number(self, fmt):
        return struct.unpack(fmt, self.bytes(struct.calcsize(fmt)))[0]

    def string(self):
        length = 0
        for shift in range(0, 35, 7):
            byte = self.number('B')
            length |= (byte & 127) << shift
            if byte < 128:
                if length > MAX_FILE:
                    raise ValueError('oversized string')
                return self.bytes(length).decode('utf-8')
        raise ValueError('invalid length prefix')

    def cell(self, kind):
        flag = self.number('B')
        if flag == 1:
            return None
        if flag != 0:
            raise ValueError('unsupported value flag')
        if kind == 'System.String':
            return self.string()
        if kind not in VALUE_FORMATS:
            raise ValueError(f'unsupported value type: {kind}')
        return self.number(VALUE_FORMATS[kind])


def decode_table(raw):
    reader = Reader(raw)
    if reader.number('B') != 0:
        raise ValueError('unsupported table marker')
    name = reader.string()
    count = reader.number('<I')
    if not (0 < count <= 512):
        raise ValueError('invalid column count')
    columns = [(reader.string(), reader.string()) for _ in range(count)]
    if len({k for k, _ in columns}) != count:
        raise ValueError('duplicate column names')
    if any(t != 'System.String' and t not in VALUE_FORMATS for _, t in columns):
        raise ValueError('unsupported schema')
    count = reader.number('<I')
    if count > 100_000:
        raise ValueError('invalid row count')
    rows = [{key: reader.cell(kind) for key, kind in columns} for _ in range(count)]
    if reader.data.tell() != reader.length:
        raise ValueError('unparsed trailing data')
    return name, columns, rows


def archetype_key(value):
    # TCGL stores a signed 32-bit integer; Malie's hex is the original byte order.
    return '0x' + struct.pack('<i', value).hex() if isinstance(value, int) else None


CATALOG_FIELDS = (
    'cardID', 'longFormID', 'archetypeID', 'EN Format', 'EN Type', 'EN Card Name',
    'LocalizedCardName', 'EN Card #', 'EN Expansion Denominator', 'IT Card Name',
    'HP', 'Retreat', 'EN Weakness Type', 'Weakness Amount', 'EN Resistance Type',
    'Resistance Amount', 'EN Evolves From', 'baseEvolution', 'evolvesInto',
    'Foil Effect', 'Foil Mask', 'Variant Suffix', 'setCode', 'seriesCode', 'Set Suffix',
    'Regulations symbol', 'CompSea Rarity Code', 'Loc Rarity Code',
    *(base + suffix for base in ('EN Attack Name', 'EN Attack Text', 'EN Cost',
                                  'IT Attack Name', 'IT Attack Text', 'Damage') for suffix in ('', ' 2', ' 3', ' 4')),
)


def catalog_row(row):
    # Explicit allowlist. Never export quantities, account information,
    # search cache, configuration, or unrelated game state.
    result = {key: row.get(key) for key in CATALOG_FIELDS if key != 'archetypeID'}
    result['archetypeID'] = archetype_key(row.get('archetypeID'))
    return result


def audit_tables(directory, card_name, export_path=None):
    sources = []
    observed = defaultdict(set)
    selected = defaultdict(set)
    failures = []
    export_rows = defaultdict(dict) if export_path else None
    for path in sorted(directory.glob('card-database-*.json')):
        if not TABLE_NAME.fullmatch(path.name):
            continue
        try:
            raw = read_file(path)
            envelope = json.loads(raw)
            if envelope.get('id') != path.stem:
                raise ValueError('envelope ID mismatch')
            binary = base64.b64decode(envelope['keys']['table']['contentBinary'], validate=True)
            name, columns, rows = decode_table(binary)
            language = path.name.split('_')[-2]
            sources.append({'file': path.name, 'revision': envelope.get('revision'), 'sha256': digest(raw),
                            'table': name, 'columns': len(columns), 'rows': len(rows), 'language': language})
            for row in rows:
                identifier = row.get('cardID')
                if not isinstance(identifier, str) or not identifier:
                    continue
                identity = archetype_key(row.get('archetypeID'))
                if export_rows is not None:
                    projection = catalog_row(row)
                    key = json.dumps(projection, ensure_ascii=False, sort_keys=True, separators=(',', ':'))
                    export_rows[(language, identifier)].setdefault(key, []).append(path.name)
                observed[(language, identifier)].add((identity, row.get('Foil Effect'), row.get('Foil Mask')))
                if card_name and card_name.casefold() in [
                    str(row.get('EN Card Name') or '').casefold(),
                    str(row.get('LocalizedCardName') or '').casefold(),
                ]:
                    # No attack or effect text in the report; compare identity and foil only.
                    selected[(language, identifier)].add((identity, row.get('Foil Effect'), row.get('Foil Mask')))
        except (ValueError, KeyError, TypeError, UnicodeError, struct.error) as error:
            failures.append({'file': path.name, 'reason': str(error)})
    export_summary = None
    if export_rows is not None:
        accepted = []
        conflicts = []
        for (language, identifier), versions in sorted(export_rows.items()):
            if len(versions) != 1:
                conflicts.append({'language': language, 'cardID': identifier,
                                  'sourceFiles': sorted({source for files in versions.values() for source in files})})
                continue
            data, files = next(iter(versions.items()))
            accepted.append({'language': language, 'data': json.loads(data), 'sourceFiles': sorted(files)})
        # Local-only data. Conflicting versions are not guessed or imported.
        export_path.write_text(json.dumps({'schemaVersion': 1, 'rows': accepted, 'quarantined': conflicts},
                                          ensure_ascii=False, sort_keys=True, separators=(',', ':')) + '\n')
        export_summary = {'accepted': len(accepted), 'quarantined': len(conflicts)}
    sets = defaultdict(set)
    for source in sources:
        match = re.fullmatch(r'card-database-(.+)_\d+_(\w+)_\d+\.\d+\.json', source['file'])
        if match:
            sets[match[2]].add(match[1])
    return {'export': export_summary, 'setCodesByLanguage': {key: sorted(value) for key, value in sets.items()}, 'sources': sources, 'failed': failures, 'rows': sum(s['rows'] for s in sources),
            'uniqueLanguageCardIDs': len(observed), 'conflictingVersions': sum(len(v) > 1 for v in observed.values()),
            'selected': [{'language': k[0], 'cardID': k[1],
                          'values': sorted(v, key=str)} for k, v in sorted(selected.items())]}


def inspect_bundle(cache, name, output, extract):
    if not BUNDLE_NAME.fullmatch(name):
        raise ValueError('bundle must identify a card, not an account or app setting')
    import UnityPy
    if UnityPy.__version__ != '1.25.4':
        raise ValueError('use UnityPy 1.25.4')
    directory = cache / name
    if directory.is_symlink():
        raise ValueError('unexpected cache symbolic link')
    records = []
    for path in sorted(directory.glob('*/__data')):
        if path.parent.is_symlink():
            raise ValueError('unexpected cache version symbolic link')
        raw = read_file(path, 64 * 1024 * 1024)
        if not raw.startswith(b'UnityFS\0'):
            continue
        environment = UnityPy.load(raw)
        textures = {}
        manifests = []
        for obj in environment.objects:
            if obj.type.name == 'Texture2D':
                obj_data = obj.read()
                key = obj_data.m_Name
                if key in textures:
                    raise ValueError('ambiguous texture names')
                textures[key] = (obj_data, {'name': key, 'width': obj_data.m_Width, 'height': obj_data.m_Height})
            elif obj.type.name == 'MonoBehaviour':
                tree = obj.read_typetree()
                if not str(tree.get('m_Name', '')).startswith('MaterialManifest'):
                    continue
                manifests.append({k: tree.get(k) for k in ('m_Name', '_c', '_w', '_e', '_s', '_f', '_p')})
        # The manifest, not the filename or rarity, identifies each texture's role.
        for material in manifests:
            material['missingTextures'] = [material[k] for k in ('_c', '_w', '_e') if material[k] and material[k] not in textures]
        if extract:
            destination = output / 'textures' / name / path.parent.name
            destination.mkdir(parents=True, exist_ok=True)
            for key, (obj_data, info) in textures.items():
                if not re.fullmatch(r'[A-Za-z0-9_.-]+', key) or key in ('.', '..'):
                    raise ValueError('invalid texture name')
                image_path = destination / (key + '.png')
                obj_data.image.save(image_path)
                info['pngSHA256'] = digest(image_path.read_bytes())
        records.append({'version': path.parent.name, 'sha256': digest(raw),
                        'materials': manifests, 'textures': [info for _, info in textures.values()]})
    return {'bundle': name, 'versions': records}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--config', type=Path, default=Path.home() / 'Library/Application Support' / APP_ID / 'config-cache')
    parser.add_argument('--cache', type=Path, default=Path.home() / 'Library/Caches' / APP_ID)
    parser.add_argument('--output-dir', type=Path, default=ROOT / 'build/TCGLLocalAudit')
    parser.add_argument('--card-name')
    parser.add_argument('--bundle', action='append', default=[])
    parser.add_argument('--extract-textures', action='store_true')
    parser.add_argument('--export-catalog', action='store_true', help='Export local-only allowlisted card data, quarantine conflicting versions')
    args = parser.parse_args()
    output = args.output_dir.resolve()
    if not output.is_relative_to((ROOT / 'build').resolve()):
        raise ValueError('output must stay in ignored build/')
    if not args.config.is_dir() or args.config.is_symlink() or not args.cache.is_dir() or args.cache.is_symlink():
        raise ValueError('local TCG Live cache not found')
    output.mkdir(parents=True, exist_ok=True)
    table_report = audit_tables(args.config, args.card_name, output / 'catalog.json' if args.export_catalog else None)
    bundle_report = [inspect_bundle(args.cache, name, output, args.extract_textures) for name in sorted(set(args.bundle))]
    cached = [path.name for path in args.cache.iterdir()
              if path.is_dir() and BUNDLE_NAME.fullmatch(path.name)]
    full = Counter(name.split('_')[0] for name in cached if not name.endswith('_t'))
    thumbnails = Counter(name.split('_')[0] for name in cached if name.endswith('_t'))
    result = {'tables': table_report, 'cardLikeBundles': len(cached),
              'fullBundlesBySet': dict(full), 'thumbnailBundlesBySet': dict(thumbnails), 'bundles': bundle_report}
    (output / 'audit.json').write_text(json.dumps(result, indent=2, ensure_ascii=False, sort_keys=True) + '\n')
    print('tables', len(table_report['sources']), 'failed', len(table_report['failed']),
          'rows', table_report['rows'], 'unique language/card IDs', table_report['uniqueLanguageCardIDs'])
    if table_report['export'] is not None:
        print('local export:', table_report['export'])
    print('conflicting versions', table_report['conflictingVersions'], 'card-like bundles', result['cardLikeBundles'])
    for row in table_report['selected']:
        print(row)
    for bundle in bundle_report:
        print(bundle['bundle'], [(len(v['textures']), len(v['materials'])) for v in bundle['versions']])


if __name__ == '__main__':
    main()

#!/usr/bin/env python3
"""Build/check deterministic, local SPM resource manifests; no network or data generation."""
import argparse
import hashlib
import json
from pathlib import Path
import sys

ROOT = Path(__file__).resolve().parents[1]
MANIFEST = 'catalog-resource-manifest-v1.json'
BUNDLES = ('PokeTrainerLabData', 'PokeTrainerLabDomain')
SCOPES = {
    'english-artwork-v1.json': ('englishArtwork', 'overlay'),
    'localized-artwork-v1.json': ('localizedArtwork', 'overlay'),
    'catalog-repair-v1.json': ('catalogRepair', 'overlay'),
    'malie-reprints-v1.json': ('malieReprints', 'index'),
    'pocket-catalog-v1.json': ('pocketCatalog', 'scopedSnapshot'),
    'PokedexSpeciesNames.json': ('speciesNames', 'index'),
    'dex-import-crosswalk-v1.json': ('dexCrosswalk', 'index'),
}


def unique_object(items):
    result = {}
    for key, value in items:
        if key in result: raise ValueError(f'duplicate JSON key {key!r}')
        result[key] = value
    return result


def validate(kind, root):
    if not isinstance(root, dict) or not root: raise ValueError('expected nonempty object')
    if kind in {'englishArtwork','localizedArtwork','catalogRepair','pocketCatalog','dexCrosswalk'}:
        if type(root.get('schemaVersion')) is not int or root['schemaVersion'] != 1: raise ValueError('unknown schemaVersion')
    def obj(key):
        if not isinstance(root.get(key),dict): raise ValueError(f'expected object {key}')
    def string_map(mapping):
        if not isinstance(mapping,dict) or not all(isinstance(v,str) for v in mapping.values()): raise ValueError('expected string map')
    if kind=='englishArtwork':
        for k in ('entries','numericAliases'): string_map(root.get(k))
        obj('source')
        if not isinstance(root.get('ambiguousNumericKeys'),list): raise ValueError('expected ambiguousNumericKeys array')
    elif kind=='localizedArtwork':
        obj('entries'); obj('evidence')
        for mapping in root['entries'].values(): string_map(mapping)
    elif kind=='catalogRepair':
        for k in ('cards','branding') + (('printings',) if 'printings' in root else ()):
            obj(k)
            if not all(isinstance(v,list) and all(isinstance(x,str) for x in v) for v in root[k].values()): raise ValueError('expected artwork candidate arrays')
    elif kind=='pocketCatalog':
        obj('sources')
        if not isinstance(root.get('sets'),list) or not all(isinstance(x,dict) for x in root['sets']): raise ValueError('expected sets array')
    elif kind=='dexCrosswalk':
        string_map(root.get('entries')); obj('sourceSHA256')
        if not all(isinstance(root.get(k),str) for k in ('source','revision')): raise ValueError('expected provenance')
    elif kind=='speciesNames':
        for value in root.values():string_map(value)
    elif kind=='malieReprints':
        if not all(isinstance(v,list) and len(v)==2 and all(isinstance(x,str) for x in v) for v in root.values()): raise ValueError('expected reprint pairs')
    elif kind=='malieFinishes':
        if not all(isinstance(v,list) and len(v)==3 and all(x is None or isinstance(x,str) for x in v) for v in root.values()): raise ValueError('expected finish triples')
    else: raise ValueError(f'unknown schema {kind}')


def build(root,bundle):
    resources=[]; names=set()
    for path in sorted(root.rglob('*.json')):
        if path.name==MANIFEST: continue
        logical=path.relative_to(root).as_posix()
        scope=SCOPES.get(logical)
        if scope is None and path.parent.name=='MalieFinishes' and path.name.startswith('malie-finishes-'):
            scope=('malieFinishes','overlay')
        if scope is None: raise ValueError(f'unclassified resource: {logical}')
        if path.name in names: raise ValueError(f'duplicate flattened SPM resource: {path.name}')
        names.add(path.name)
        raw=path.read_bytes()
        try: validate(scope[0],json.loads(raw,object_pairs_hook=unique_object))
        except ValueError as e: raise ValueError(f'{logical}: {e}') from e
        resources.append(dict(path=logical,bundleName=path.name,schema=scope[0],schemaVersion=1,kind=scope[1],size=len(raw),sha256=hashlib.sha256(raw).hexdigest()))
    expected={name for name in SCOPES if (name in {'PokedexSpeciesNames.json','dex-import-crosswalk-v1.json'}) == (bundle=='PokeTrainerLabDomain')}
    if not expected <= names: raise ValueError(f'missing resources: {sorted(expected-names)}')
    if bundle=='PokeTrainerLabData' and not any(r['schema']=='malieFinishes' for r in resources): raise ValueError('missing Malie finish resources')
    return (json.dumps(dict(schemaVersion=1,bundle=bundle,completeGlobalCatalog=False,resources=resources),sort_keys=True,indent=2)+'\n').encode()


def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--check',action='store_true');args=p.parse_args()
    for bundle in BUNDLES:
        root=ROOT/bundle/'Sources'/bundle/'Resources'; dest=root/MANIFEST
        raw=build(root,bundle)
        if args.check:
            if not dest.exists() or dest.read_bytes()!=raw: raise ValueError(f'{bundle}: stale or missing manifest; regenerate')
        else:
            temp=dest.with_suffix('.tmp');temp.write_bytes(raw);temp.replace(dest)
        print(f'{bundle}: {len(json.loads(raw)["resources"])} validated resources')


if __name__=='__main__':
    try: main()
    except (OSError,ValueError) as error: sys.exit(str(error))

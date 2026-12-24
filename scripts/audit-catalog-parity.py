#!/usr/bin/env python3
"""Compare the public catalog identities and ownership coverage of two SQLite snapshots.

Both files are read-only; include their WAL sidecars in a consistent device
snapshot. Default output is aggregate counts, never names or personal IDs.
"""
import argparse, collections, json, pathlib, sqlite3

def open_snapshot(path):
    conn=sqlite3.connect(path.resolve().as_uri()+'?mode=ro', uri=True)
    conn.execute('BEGIN')
    if conn.execute('PRAGMA quick_check').fetchone()[0]!='ok':
        conn.close();raise ValueError(f'Snapshot integrity check failed: {path.name}')
    return conn

def counts(db):
    return dict(db.execute('SELECT language, count(*) FROM pokemon_card GROUP BY language'))

def identities(db):
    return set(db.execute('SELECT variant_id, language FROM pokemon_card'))

def classification(identifier, catalog):
    if '__dex_' in identifier:return 'derivedDex'
    if identifier not in catalog:return 'ownershipWithoutCatalog'
    return 'publicOrOther'

def compare(source,target):
    left=identities(source);right=identities(target)
    source_ids={i for i,_ in left};target_ids={i for i,_ in right}
    owned={i:n for i,n in source.execute('SELECT variant_id,copies_count FROM card_ownership WHERE copies_count>0')}
    missing_owned={i:n for i,n in owned.items() if i not in target_ids}
    missing_public=sorted(left-right)
    return {
        'sourceCatalogByLanguage':counts(source),'targetCatalogByLanguage':counts(target),
        'sourceOnlyCatalogRows':len(missing_public),
        'sourceOnlyByKind':dict(collections.Counter(classification(i,source_ids) for i,_ in missing_public)),
        'targetOnlyCatalogRows':len(right-left),
        'sourceOwnedVariants':len(owned),'sourceOwnedCopies':sum(owned.values()),
        'unresolvedOwnedVariants':len(missing_owned),'unresolvedOwnedCopies':sum(missing_owned.values()),
        'unresolvedOwnedByKind':dict(collections.Counter(classification(i,source_ids) for i in missing_owned))
    }

def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--source-db',type=pathlib.Path,required=True)
    parser.add_argument('--target-db',type=pathlib.Path,required=True)
    args=parser.parse_args()
    with open_snapshot(args.source_db) as source, open_snapshot(args.target_db) as target:
        print(json.dumps(compare(source,target),indent=2,sort_keys=True))
if __name__=='__main__':main()

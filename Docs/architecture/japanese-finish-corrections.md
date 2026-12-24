# Japanese printing finish corrections

TCGdex can describe a named Japanese foil as a generic reverse. Changing its
printing ID would orphan collection ownership or count the same printing twice.
The indexed archive therefore stores a set-scoped correction of the finish and
rendering mask, not a new card or a replacement for the base catalogue.

## Reproduce

```sh
python3 -B scripts/test-generate-japanese-finish-corrections.py
python3 -B scripts/generate-japanese-finish-corrections.py --sets SV8a M2a --apply
python3 -B scripts/catalog_layout.py --check
swift test --package-path PokeTrainerLabData --filter 'PrintingFinishCorrectionTests|CatalogArchiveTests|RecoveredCatalogArtworkTests'
```

The generator uses published Japanese TCGdex records and the pinned
[CardCorpus revision eddbb9e](https://github.com/cardcorpus/pokemon-card-dataset/tree/eddbb9e207f9717c7b6872d94d7fe607ad30e273/v1).
It does not read Dex. Each correction requires corroborated set/card identity
and a unique named missing finish, with either matching market product IDs or
a unique remaining printing after other market products match one-to-one.
Market identifiers are distinct namespaces and are never compared across
marketplaces. Ambiguous identities, conflicting products and unknown finishes
are rejected rather than inferred from rarity.

## First verified result

- SV8a: 142 exact TCGplayer product matches.
- M2a: 25 unique complementary matches.
- Five other candidates were not accepted (two conflicts, three unknown
  patterns). Other discrepancies need independent evidence.
- All 167 accepted corrections preserve the legacy reverse ID. Source
  identifiers, quantities and market pricing remain intact.

The overlay is indexed and checksummed with the other catalog resources.
Record mapping applies it to existing saved rows as well as future syncs;
no database reset or ownership migration is required. If the provider later
names the same finish explicitly, matching descriptors retain the legacy ID.
Distinct or ambiguous product identities are not deduplicated.

The local Dex audit can compare the effective finish after applying this
overlay; it remains a read-only diagnostic, not an ingestion dependency.

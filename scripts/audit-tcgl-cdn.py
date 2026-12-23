#!/usr/bin/env python3
"""Read-only inventory of published TCG Live card bundle references.

Use the installed game's version and its recorded dated-directory list, and
the official unauthenticated GameSettings and UnityFS manifests. No account
credentials, game modifications, URL guessing, bulk artwork downloads, or
redistribution. Output and cached manifests are kept under ignored build/.
"""
import argparse
from collections import Counter, defaultdict
import hashlib
import json
from pathlib import Path
import plistlib
import re
from urllib.error import HTTPError, URLError
from urllib.parse import urlsplit
from urllib.request import build_opener, HTTPRedirectHandler, Request

ROOT = Path(__file__).resolve().parents[1]
APP = Path('/Applications/Pokemon TCG Live.app')
APP_ID = 'com.pokemon.pokemontcgl'
ORIGIN = 'https://cdn.studio-prod.pokemon.com/'
VERSION = re.compile(r'\d+\.\d+\.\d+')
DATE = re.compile(r'\d{5,8}_\d{4}')
HASH128 = re.compile(r'[0-9a-f]{32}')
ASSET = re.compile(r'[a-z0-9-]+_(?:it|en|de|es|fr|ptbr|la)_[a-z0-9]+(?:_t)?')
MAX_MANIFEST = 16 * 1024 * 1024
MAX_BUNDLE = 16 * 1024 * 1024


class NoRedirect(HTTPRedirectHandler):
    def redirect_request(self, *args, **kwargs):
        return None


def sha(raw):
    return hashlib.sha256(raw).hexdigest()


def validate_url(url):
    u = urlsplit(url)
    if (u.scheme != 'https' or u.netloc != 'cdn.studio-prod.pokemon.com'
            or u.query or u.fragment or u.username or u.password
            or '..' in u.path.split('/') or '\\' in u.path or '%' in u.path):
        raise ValueError('not a direct publisher CDN URL')
    return url


def fetch(url, max_bytes):
    request = Request(validate_url(url), headers={'Accept': '*/*'})
    with build_opener(NoRedirect()).open(request, timeout=30) as response:
        if response.status != 200 or response.geturl() != url:
            raise ValueError('unexpected CDN response')
        raw = response.read(max_bytes + 1)
    if len(raw) > max_bytes:
        raise ValueError('response exceeds safety budget')
    return raw


def installed_version(app):
    with (app / 'Contents/Info.plist').open('rb') as file:
        version = plistlib.load(file)['CFBundleShortVersionString']
    if not VERSION.fullmatch(version):
        raise ValueError('unknown game version')
    return version


def get_directories(file):
    if file.is_symlink() or file.stat().st_size > 64 * 1024:
        raise ValueError('invalid local manifest directory index')
    data = json.loads(file.read_text())
    if data['id'] != 'asset-bundle-manifest_0.0':
        raise ValueError('unexpected directory index document')
    directories = json.loads(data['keys']['manifest']['contentString'])['directories']
    if (not directories or len(directories) > 100 or len(set(directories)) != len(directories)
            or not all(DATE.fullmatch(d) for d in directories)):
        raise ValueError('invalid dated manifest directory list')
    return directories


def manifest_url(base, date, locale):
    if not DATE.fullmatch(date) or locale not in ('it', 'en', 'fr', 'de', 'es', 'ptbr', 'la'):
        raise ValueError('invalid manifest identity')
    return validate_url(f'{base}{date}/manifest_{locale}_{date}')


def bundle_url(base, date, asset, folder):
    if not DATE.fullmatch(date) or not ASSET.fullmatch(asset):
        raise ValueError('not a recognized card asset')
    # The client strips 0.0/ from its explicit s3Folder field, if any.
    path = folder.replace('0.0/', '')
    if path and not re.fullmatch(r'(?:[A-Za-z0-9_.-]+/)+', path):
        raise ValueError('invalid asset manifest folder')
    return validate_url(f'{base}{date}/{path}{asset}')


def load_manifest(raw, expected_name, locale):
    import UnityPy
    if UnityPy.__version__ != '1.25.4':
        raise ValueError('use UnityPy 1.25.4')
    if not raw.startswith(b'UnityFS\0'):
        raise ValueError('response is not a UnityFS manifest')
    candidates = []
    for obj in UnityPy.load(raw).objects:
        if obj.type.name == 'MonoBehaviour':
            tree = obj.read_typetree()
            if isinstance(tree.get('assetList'), list):
                candidates.append(tree)
    if len(candidates) != 1:
        raise ValueError('manifest assetList is absent or ambiguous')
    tree = candidates[0]
    if tree.get('manifestName') != expected_name or tree.get('locale') != locale:
        raise ValueError('manifest identity mismatch')
    return tree['assetList']


def collect(rows, base, date, locale):
    result = []
    seen = set()
    for row in rows:
        name = row.get('assetName', '')
        if not ASSET.fullmatch(name) or name.split('_')[1] != locale:
            continue
        hash128 = row.get('hash', '').lower()
        crc = row.get('crc')
        if not HASH128.fullmatch(hash128) or not isinstance(crc, int) or not 0 <= crc < 2**32:
            raise ValueError('invalid bundle identity')
        if name in seen:
            raise ValueError('duplicate card asset within a manifest')
        seen.add(name)
        result.append({'asset': name, 'directory': date, 'url': bundle_url(base, date, name, row.get('s3Folder', '')),
                       'hash128': hash128, 'crc': crc, 'dependencies': row.get('dependencies', [])})
    return result


def choose_candidate(candidates, cache_hashes):
    """Prefer exact installed cache hash; do not guess across conflicting revisions."""
    matched = [x for x in candidates if x['hash128'] in cache_hashes]
    pool = matched or candidates
    if not pool or len({x['hash128'] for x in pool}) != 1:
        return None
    return pool[-1]


def material_fingerprint(raw):
    import UnityPy
    if not raw.startswith(b'UnityFS\0'):
        raise ValueError('not a UnityFS card bundle')
    textures, materials = {}, {}
    for obj in UnityPy.load(raw).objects:
        if obj.type.name == 'Texture2D':
            texture = obj.read()
            if texture.m_Name in textures:
                raise ValueError('ambiguous texture')
            image = texture.image
            textures[texture.m_Name] = {'size': image.size, 'mode': image.mode, 'pixelsSHA256': sha(image.tobytes())}
        elif obj.type.name == 'MonoBehaviour':
            d = obj.read_typetree()
            name = d.get('m_Name', '')
            if name.startswith('MaterialManifest'):
                if name in materials:
                    raise ValueError('ambiguous material')
                materials[name] = {k: d.get(k) for k in ('_c', '_w', '_e', '_s', '_f', '_p')}
    if not textures or not materials:
        raise ValueError('bundle lacks card textures/materials')
    return textures, materials


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--app', type=Path, default=APP)
    parser.add_argument('--directory-index', type=Path, default=Path.home() / 'Library/Application Support' / APP_ID / 'config-cache/asset-bundle-manifest_0.0.json')
    parser.add_argument('--cache', type=Path, default=Path.home() / 'Library/Caches' / APP_ID)
    parser.add_argument('--locale', default='it', choices=['it', 'en', 'fr', 'de', 'es', 'ptbr', 'la'])
    parser.add_argument('--refresh-manifests', action='store_true', help='Refresh published manifests instead of reusing the local byte cache')
    parser.add_argument('--date', action='append', help='Restrict to a date already present in the official directory list')
    parser.add_argument('--bundle', action='append', default=[], help='Download only this exact published card bundle; repeat for a small sample')
    parser.add_argument('--output-dir', type=Path, default=ROOT / 'build/TCGLLocalAudit/cdn-index')
    args = parser.parse_args()
    output = args.output_dir.resolve()
    if not output.is_relative_to((ROOT / 'build').resolve()):
        raise ValueError('output must stay in ignored build/')
    if len(args.bundle) > 20 or any(not ASSET.fullmatch(x) for x in args.bundle):
        raise ValueError('only a bounded set of exact card bundles is allowed')
    version = installed_version(args.app)
    directory_list = get_directories(args.directory_index)
    selected = args.date or directory_list
    if not set(selected).issubset(directory_list) or len(set(selected)) != len(selected):
        raise ValueError('dates must be listed by the installed game')
    # The shipped GameSettingsEndpointSettings method defines this URL.
    settings_url = f'{ORIGIN}rainier/GameSettings/{version}/GameSettings.json'
    settings_raw = fetch(settings_url, 2 * 1024 * 1024)
    base = validate_url(json.loads(settings_raw)['data']['osxplayer_contentpath'])
    if not base.endswith('/'):
        raise ValueError('unexpected content path')
    output.mkdir(parents=True, exist_ok=True)
    (output / 'manifests').mkdir(exist_ok=True)
    (output / 'bundles').mkdir(exist_ok=True)
    entries = defaultdict(list)
    manifests = []
    for date in selected:
        url = manifest_url(base, date, args.locale)
        name = f'manifest_{args.locale}_{date}'
        file = output / 'manifests' / f'{version}-{name}.bundle'
        try:
            raw = file.read_bytes() if file.is_file() and not args.refresh_manifests else fetch(url, MAX_MANIFEST)
        except HTTPError as exc:
            # Missing published locale manifest is explicit. Denials/rate limits stop the run.
            if exc.code != 404:
                raise
            manifests.append({'directory': date, 'url': url, 'status': 'notFound'})
            print(date, 'not found')
            continue
        rows = load_manifest(raw, name, args.locale)
        file.write_bytes(raw)
        cards = collect(rows, base, date, args.locale)
        for card in cards:
            entries[card['asset']].append(card)
        manifests.append({'directory': date, 'url': url, 'sha256': sha(raw), 'rows': len(rows), 'cardAssets': len(cards)})
        print(date, 'rows', len(rows), 'card assets', len(cards))
    downloads = []
    for name in sorted(set(args.bundle)):
        local = list((args.cache / name).glob('*/__data'))
        cache_hashes = {p.parent.name for p in local}
        candidate = choose_candidate(entries.get(name, []), cache_hashes)
        if candidate is None:
            downloads.append({'asset': name, 'status': 'missingOrAmbiguous'})
            continue
        data = fetch(candidate['url'], MAX_BUNDLE)
        textures, materials = material_fingerprint(data)
        (output / 'bundles' / f"{name}-{candidate['hash128']}.bundle").write_bytes(data)
        matching = [p for p in local if p.parent.name == candidate['hash128']]
        comparisons = []
        for path in matching:
            local_raw = path.read_bytes()
            local_t, local_m = material_fingerprint(local_raw)
            comparisons.append({'localSize': len(local_raw), 'equalRawBytes': local_raw == data,
                                'equalDecodedTextures': local_t == textures, 'equalMaterialRoles': local_m == materials})
        downloads.append({'asset': name, 'url': candidate['url'], 'hash128': candidate['hash128'],
                          'bytes': len(data), 'sha256': sha(data), 'textures': textures,
                          'materials': materials, 'localComparisons': comparisons})
        print(name, len(data), comparisons)
    full = Counter(name.split('_')[0] for name in entries if not name.endswith('_t'))
    thumbs = Counter(name.split('_')[0] for name in entries if name.endswith('_t'))
    conflicts = sum(len({v['hash128'] for v in rows}) > 1 for rows in entries.values())
    result = {'gameVersion': version, 'locale': args.locale, 'configURL': settings_url,
              'configSHA256': sha(settings_raw), 'contentBase': base, 'manifests': manifests,
              'fullCardsBySet': dict(full), 'thumbnailCardsBySet': dict(thumbs), 'assetsWithMultipleHashes': conflicts,
              'references': dict(entries), 'downloads': downloads}
    (output / 'audit.json').write_text(json.dumps(result, sort_keys=True, ensure_ascii=False, separators=(',', ':')) + '\n')
    print('full cards', sum(full.values()), 'sets', len(full), 'thumbnail cards', sum(thumbs.values()), 'multi-hash assets', conflicts)


if __name__ == '__main__':
    main()

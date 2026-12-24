#!/usr/bin/env python3
"""Resolve otherwise indistinguishable ASC parallels from actual whiteplate motifs.

Only metadata evidence is emitted; original textures and bundles remain in ignored
build/. The six reference motifs are visually verified publisher mask examples,
not per-card matching exceptions. Every candidate is compared to all motifs.
"""
import argparse
from collections import defaultdict, Counter
import json
from pathlib import Path
import runpy
import catalog_layout as layout

CDN = runpy.run_path(str(Path(__file__).with_name('audit-tcgl-cdn.py')))
SEEDS = {'pokeball': 1, 'friendball': 8, 'loveball': 11,
         'quickball': 17, 'team-rocket': 18, 'duskball': 44}
ROI = (174, 266, 338, 431)

def signature(image):
    if image.size != (512, 512):
        raise ValueError('unexpected whiteplate dimensions')
    # Ignore dark lettering; normalize light and dark card backgrounds
    # to the same binary motif. The observed paper is ~235, motif 121..199.
    from PIL import ImageFilter
    crop=image.convert('L').crop(ROI)
    # Omit the anti-aliased edge of printed letters as well as dark ink.
    ink=crop.filter(ImageFilter.MinFilter(3))
    return tuple(-1 if dark < 75 else int(v < 216)
                 for v,dark in zip(crop.get_flattened_data(),ink.get_flattened_data()))

def distance(a, b):
    valid = [x != y for x, y in zip(a, b) if x != -1 and y != -1]
    return sum(valid) / len(valid) if len(valid) > len(a)*0.6 else 1.0

def classify(masks, templates, expected):
    if len(masks) != 2 or expected not in templates:
        return None
    ranked = {name: sorted((distance(sig,t),label) for label,t in templates.items())
              for name,sig in masks.items()}
    if any(score == 1.0 for scores in ranked.values() for score,_ in scores):
        return None
    for name, scores in ranked.items():
        other = next(k for k in masks if k != name)
        if (scores[0][1] == expected and scores[0][0] < .075
                and scores[1][0] - scores[0][0] > .015
                and ranked[other][0][0] > .15
                and .12 < sum(x == 1 for x in masks[other])/len(masks[other]) < .85):
            return {'reverse+foil-'+expected: name, 'reverse+foil-energy': other}
    return None

def read_masks(asset, reference, cache):
    import UnityPy
    f = cache/(asset+'-'+reference['hash128']+'.bundle')
    # Reuse fixtures only under their manifest-hash key on subsequent runs.
    raw = f.read_bytes() if f.exists() else CDN['fetch'](reference['url'],CDN['MAX_BUNDLE'])
    if not f.exists(): f.write_bytes(raw)
    textures, manifests = {}, {}
    for obj in UnityPy.load(raw).objects:
        if obj.type.name == 'Texture2D':
            texture = obj.read()
            if texture.m_Width == 512 and texture.m_Height == 512:
                textures[texture.m_Name] = signature(texture.image)
        elif obj.type.name == 'MonoBehaviour':
            tree = obj.read_typetree()
            if tree.get('m_Name') in ('MaterialManifest_ph','MaterialManifest_ph2'):
                if tree.get('_c') != asset or tree.get('_f') != 'FlatSilver' or tree.get('_e'):
                    raise ValueError('unexpected parallel material')
                manifests[tree['m_Name']] = tree['_w']
    return {name:textures[tex] for name,tex in manifests.items() if tex in textures}

def shared_composite(audit_path, cache):
    import UnityPy
    audit=layout.read(audit_path)
    candidates=[]
    for manifest in audit['manifests']:
        if 'sha256' not in manifest: continue
        date=manifest['directory']
        name='manifest_'+audit['locale']+'_'+date
        raw=(audit_path.parent/'manifests'/(audit['gameVersion']+'-'+name+'.bundle')).read_bytes()
        if CDN['sha'](raw)!=manifest['sha256']: raise ValueError('manifest digest mismatch')
        for row in CDN['load_manifest'](raw,name,audit['locale']):
            if row.get('assetName')=='shadersbundle':
                if row.get('s3Folder'): raise ValueError('unexpected shared bundle folder')
                candidates.append({'url':CDN['validate_url'](audit['contentBase']+date+'/shadersbundle'),
                                   'hash128':row['hash'].lower()})
    if len(candidates)!=1: raise ValueError('ambiguous shared graphics bundle')
    ref=candidates[0]
    f=cache/('shadersbundle-'+ref['hash128']+'.bundle')
    raw=f.read_bytes() if f.exists() else CDN['fetch'](ref['url'],CDN['MAX_BUNDLE'])
    required={'TEX_SVPokeBall','TEX_SVMasterBall'}
    found=set()
    for obj in UnityPy.load(raw).objects:
        if obj.type.name=='Texture2D':
            texture=obj.read()
            if texture.m_Name in required:
                if texture.m_Width!=1024 or texture.m_Height!=1024 or int(texture.m_TextureFormat)!=25:
                    raise ValueError('unexpected composite texture format')
                if texture.m_Name in found: raise ValueError('duplicate texture')
                found.add(texture.m_Name)
    if found!=required: raise ValueError('shared laminate textures missing')
    f.write_bytes(raw)
    return dict(ref,sha256=CDN['sha'](raw))

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--cdn-audit', type=Path, required=True)
    parser.add_argument('--output', type=Path, required=True)
    args = parser.parse_args()
    output=args.output.resolve()
    if not output.is_relative_to((layout.ROOT/'build').resolve()):
        raise ValueError('audit must remain in ignored build/')
    output.parent.mkdir(parents=True,exist_ok=True)
    cache=output.parent/'parallel-bundles';cache.mkdir(exist_ok=True)
    refs=layout.read(args.cdn_audit)['references']
    def fetch_masks(n):
        asset=f'me2-5_it_{n:03}'
        candidates=refs.get(asset,[])
        if len(candidates)!=1: return asset,None,{}
        return asset,candidates[0],read_masks(asset,candidates[0],cache)
    templates={}
    for label,n in SEEDS.items():
        _,_,masks=fetch_masks(n)
        templates[label]=masks['MaterialManifest_ph2']
    cards=layout.read(layout.CATALOG/'paper/international/it-IT/sets/me02.5.json')['cards']
    grouped=defaultdict(set)
    for card in cards:
        grouped[card['id'].split('_it-IT')[0]].add(card['foil_type'])
    results={}; counts=Counter()
    for base, finishes in sorted(grouped.items()):
        special=[label for label in templates if 'reverse+foil-'+label in finishes]
        if 'reverse+foil-energy' not in finishes or len(special)!=1: continue
        n=int(base.rsplit('-',1)[1]); asset,ref,masks=fetch_masks(n)
        plan=classify(masks,templates,special[0])
        if not plan:
            counts['unresolved']+=1
            print('unresolved',base,special,flush=True)
            continue
        results[asset]={'hash128':ref['hash128'],'finishes':plan}
        counts['verified']+=1
        if counts['verified']%20==0: print(dict(counts),flush=True)
    layout.write(output,layout.encode({'schemaVersion':1,'entries':results,'sharedComposite':shared_composite(args.cdn_audit,cache)}))
    print(dict(counts),flush=True)
if __name__=='__main__': main()

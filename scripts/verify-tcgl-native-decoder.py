#!/usr/bin/env python3
"""Generate a local pixel oracle, no game bytes copied to source control.

Run with UnityPy==1.25.4, e.g.
uv run --no-project --with UnityPy==1.25.4 python scripts/verify-tcgl-native-decoder.py build/TCGLLocalAudit/cdn/me1_it_074.bundle --out build/TCGLLocalAudit/cdn/oracle.json
Pass just full card bundles (not directory manifests).
"""
import argparse
import hashlib
import json
from pathlib import Path
import UnityPy

def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('bundles', nargs='+',type=Path)
    parser.add_argument('--out',required=True,type=Path)
    args=parser.parse_args()
    samples=[]
    for path in sorted(args.bundles):
        if path.resolve().parent!=args.out.resolve().parent:
            raise ValueError('Oracle and samples must share a directory')
        textures={}
        materials=0
        for obj in UnityPy.load(str(path)).objects:
            if obj.type.name=='Texture2D':
                image=obj.read()
                textures[image.m_Name]=hashlib.sha256(image.image.convert('RGBA').tobytes()).hexdigest()
            elif obj.type.name=='MonoBehaviour':
                tree=obj.read_typetree()
                if tree.get('m_Name','').startswith('MaterialManifest'): materials+=1
        if not textures or not materials: raise ValueError(f'not a full card bundle: {path.name}')
        samples.append(dict(bundle=path.name,textures=textures,materials=materials))
    args.out.write_text(json.dumps(samples,sort_keys=True,indent=2)+'\n')

if __name__=='__main__': main()

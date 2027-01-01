"""Read local binary or JSON glTF metadata without loading textures, scripts or linked URIs."""
import argparse
import hashlib
import json
from pathlib import Path
import struct
import sys

sys.path.insert(0, str(Path(__file__).resolve().parent.parent/'ios-rebuild'/'Character'))
from inspect_gltf import inspect
from tempfile import TemporaryDirectory

LIMIT = 32*1024*1024


def checked_metadata(file):
    digest = hashlib.sha256()
    with file.open('rb') as stream:
        size = stream.seek(0,2)
        stream.seek(0)
        if size < 12 or size > 512*1024*1024:
            raise ValueError('Invalid file size')
        header = stream.read(12)
        binary = header[:4] == b'glTF'
        if binary:
            version, length = struct.unpack('<II',header[4:])
            if version != 2 or length != size:
                raise ValueError('Invalid GLB header')
            raw = None
            chunks = set()
            while stream.tell() < size:
                start = stream.tell()
                if size-start < 8 or len(chunks) >= 128:
                    raise ValueError('Invalid GLB chunk table')
                n, kind = struct.unpack('<I4s',stream.read(8))
                if n%4 or n>size-start-8 or kind in chunks:
                    raise ValueError('Invalid GLB chunk length or duplicate chunk')
                if not chunks and kind!=b'JSON':
                    raise ValueError('First chunk must be JSON')
                if kind==b'JSON':
                    if n>LIMIT:
                        raise ValueError('Manifest exceeds 32 MiB')
                    raw=stream.read(n)
                else:
                    stream.seek(n,1)
                chunks.add(kind)
            if not raw:
                raise ValueError('Missing JSON chunk')
        else:
            stream.seek(0)
            if size>LIMIT:
                raise ValueError('Manifest exceeds 32 MiB')
            raw=stream.read()
        stream.seek(0)
        while block:=stream.read(1024*1024):
            digest.update(block)
    return raw,digest.hexdigest(),binary


def review(file):
    raw,digest,binary=checked_metadata(file)
    with TemporaryDirectory() as directory:
        manifest=Path(directory)/'character.gltf'
        manifest.write_bytes(raw)
        result=inspect(manifest)
    doc=json.loads(raw)
    nodes=doc.get('nodes',[])
    meshes=doc.get('meshes',[])
    skins=doc.get('skins',[])
    def index(items,key):
        if type(key) is not int or not 0<=key<len(items):
            raise ValueError('Invalid character reference')
        return items[key]
    for skin in skins:
        for joint in skin['joints']:
            index(nodes,joint)
    rigged=set()
    for node in nodes:
        if 'skin' in node:
            skin=index(skins,node['skin'])
            mesh=index(meshes,node['mesh'])
            if skin['joints'] and any({'JOINTS_0','WEIGHTS_0'}<=set(p['attributes']) for p in mesh['primitives']):
                rigged.add(node['mesh'])
    channels={}
    for animation in doc.get('animations',[]):
        for channel in animation['channels']:
            target=channel['target']
            if 'node' not in target:
                continue
            index(nodes,target['node'])
            index(animation['samplers'],channel['sampler'])
            path=target['path']
            if path in ('translation','scale','rotation','weights'):
                channels[path]=channels.get(path,0)+1
    if not rigged:
        result['flags'].append('No node binds a weighted mesh to a nonempty skin')
    if 'weights' not in channels:
        result['flags'].append('No embedded morph animation channel')
    if 'rotation' not in channels:
        result['flags'].append('No embedded rotation animation channel')
    return dict(result,container='GLB' if binary else 'glTF',fileSHA256=digest,
                boundWeightedMeshes=len(rigged),animationChannels=channels,
                licensing='Separate rights review required',visualAcceptance=False)


if __name__=='__main__':
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('file',type=Path)
    try:
        print(json.dumps(review(parser.parse_args().file),indent=2))
    except (ValueError,KeyError,TypeError,OSError,AttributeError,RecursionError,IndexError):
        parser.error('Invalid or unsupported glTF input')

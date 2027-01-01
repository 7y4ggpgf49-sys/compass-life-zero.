"""Review rig and texture metadata without following URIs or loading renderer code.

Run locally on a single glTF 2.0 JSON file. GLB, USD and Blender files must be
exported as .gltf for this check. Each review is descriptive, never approval.
"""
import argparse
import hashlib
import json
from pathlib import Path


def inspect(path):
    with path.open('rb') as stream:
        raw = stream.read(32 * 1024 * 1024 + 1)
    if len(raw) > 32 * 1024 * 1024:
        raise ValueError("Limit review to 32 MiB of JSON")
    doc = json.loads(raw)
    if doc['asset']['version'] != '2.0':
        raise ValueError("Expected glTF 2.0")
    primitives = [p for mesh in doc.get('meshes', []) for p in mesh['primitives']]
    joints = [len(skin['joints']) for skin in doc.get('skins', [])]
    textures = len(doc.get('images', []))
    clips = len(doc.get('animations', []))
    morphs = max((len(p.get('targets', [])) for p in primitives), default=0)
    skinned = sum({'JOINTS_0', 'WEIGHTS_0'} <= set(p['attributes']) for p in primitives)
    warnings = []
    if not any(joints) or not skinned:
        warnings.append("No weighted rig identified")
    if morphs == 0:
        warnings.append("No morphs. Check facial rig and retargeting requirements")
    if textures == 0:
        warnings.append("No image textures declared")
    if clips < 2:
        warnings.append("Check for separately licensed movement clips")
    return dict(jsonSHA256=hashlib.sha256(raw).hexdigest(),jointsPerSkin=joints,
                weightedPrimitives=skinned,primitives=len(primitives),images=textures,
                materials=len(doc.get('materials', [])),maxMorphTargets=morphs,
                animations=clips,flags=warnings,reviewRequired=True)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('manifest',type=Path)
    args = parser.parse_args()
    try:
        print(json.dumps(inspect(args.manifest),indent=2))
    except (ValueError, KeyError, IndexError, OSError, TypeError, AttributeError, RecursionError):
        parser.error("Cannot inspect this document. Check the glTF JSON, version and size.")

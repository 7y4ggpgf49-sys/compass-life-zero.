import hashlib
import json
from pathlib import Path
import struct
import tempfile
import unittest
from character_review import review


def glb(doc,payload=b'abcd'):
    raw=json.dumps(doc).encode()
    raw+=b' '*(-len(raw)%4)
    chunks=struct.pack('<I4s',len(raw),b'JSON')+raw+struct.pack('<I4s',len(payload),b'BIN\0')+payload
    return struct.pack('<4sII',b'glTF',2,len(chunks)+12)+chunks


class Assets(unittest.TestCase):
    def setUp(self):
        folder=tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.path=Path(folder.name)/'fixture'
        self.doc={'asset':{'version':'2.0'},'nodes':[{'skin':0,'mesh':0},{}],
                  'skins':[{'joints':[1]}], 'images':[{'uri':'https://invalid.example/private'}],
                  'meshes':[{'primitives':[{'attributes':{'JOINTS_0':0,'WEIGHTS_0':1}}]}],
                  'animations':[{'samplers':[{}],'channels':[{'sampler':0,'target':{'node':1,'path':'rotation'}}]}]}

    def test_metadata_does_not_grant_approval(self):
        for data in (glb(self.doc),json.dumps(self.doc).encode()):
            self.path.write_bytes(data)
            r=review(self.path)
            self.assertEqual(r['fileSHA256'],hashlib.sha256(data).hexdigest())
            self.assertTrue(r['reviewRequired'])
            self.assertFalse(r['visualAcceptance'])
            self.assertEqual(r['animationChannels'],{'rotation':1})
            self.assertEqual(r['boundWeightedMeshes'],1)
            self.assertNotIn('private',json.dumps(r))

    def test_unbound_rig_and_bad_reference(self):
        self.doc['nodes'][0]={}
        self.path.write_bytes(glb(self.doc))
        self.assertEqual(review(self.path)['boundWeightedMeshes'],0)
        self.doc['skins'][0]['joints']=[-1]
        self.path.write_bytes(glb(self.doc))
        with self.assertRaises(ValueError):
            review(self.path)

    def test_invalid_chunk(self):
        data=glb(self.doc)
        for raw in (data[:-1],data[:12]+b'\xff'*4+data[16:],glb(self.doc,b'a'),data.replace(b'BIN\0',b'JSON')):
            self.path.write_bytes(raw)
            with self.assertRaises(ValueError):
                review(self.path)

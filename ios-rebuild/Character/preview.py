"""Render the actual packed vertices, morphs and skin weights in Blender 4.3."""
import bpy,struct,json,math,sys,tempfile
import numpy as np
from pathlib import Path
from mathutils import Matrix,Vector,Euler
src=Path(__file__).resolve().parent.parent/'Sources'
args=sys.argv[sys.argv.index('--')+1:]
data=(src/('Friday'+args[0]+'.bin')).read_bytes()
h=struct.unpack_from('<I',data,4)[0]
m=json.loads(data[8:h+8]);data=memoryview(data)[8+h:]
def arr(d,n=3,t='<f4'):
 return np.frombuffer(data[d[0]:sum(d)],dtype=t).reshape(-1,n)
bpy.ops.wm.read_factory_settings(use_empty=True)
sc=bpy.context.scene
sc.render.engine='CYCLES';sc.cycles.samples=32;sc.cycles.use_denoising=False
sc.world=bpy.data.worlds.new('Night');sc.world.color=(.015,.016,.025)
sc.render.resolution_percentage=100
sc.view_settings.view_transform='AgX'
sc.render.resolution_x=580;sc.render.resolution_y=760
bones=[]
for i,(key,pt,parent) in enumerate(zip(m['names'],m['pivots'],m['parents'])):
 pose=Euler((0,0,0))
 if key.startswith('upperarm01'):pose.z=-.60 if key.endswith('.L') else .60
 if key.startswith('upperleg01'):pose.z=-.055 if key.endswith('.L') else .055
 if key=='head':pose.y=float(args[2]);pose.z=-.032
 if key.startswith('finger') and not key.startswith('finger1'):pose.x=-.14
 a=Matrix.Translation(pt)
 b=(bones[parent] if parent>=0 else Matrix.Identity(4))@a@pose.to_matrix().to_4x4()@a.inverted()
 bones.append(b)
for part in m['parts']:
 name=part['name'];mesh=bpy.data.meshes.new(name)
 p=arr(part['positions']).copy()
 if name=='skin':
  for target,value in zip(part['targets'],[0,0,.18,.08,0,0]):
   p+=value*(arr(target)-arr(part['positions']))
 B=np.asarray(bones)[arr(part['bones'],4,'<u2')]
 A=(B*arr(part['weights'],4)[:,:,None,None]).sum(axis=1)
 p=(A[:,:3,:3]@p[:,:,None])[:,:,0]+A[:,:3,3]
 mesh.from_pydata(p.tolist(),[],arr(part['indices'],3,'<u2').tolist())
 uv=arr(part['uv'],2).copy();uv[:,1]=1-uv[:,1]
 uvmap=mesh.uv_layers.new()
 for poly in mesh.polygons:poly.use_smooth=True
 uvmap.data.foreach_set('uv',uv[arr(part['indices'],3,'<u2').ravel()].ravel())
 o=bpy.data.objects.new(name,mesh);sc.collection.objects.link(o)
 mat=bpy.data.materials.new(name);mat.use_nodes=True;nodes=mat.node_tree.nodes
 shader=nodes.get('Principled BSDF')
 if part['texture'][1]:
  tex=nodes.new('ShaderNodeTexImage')
  with tempfile.NamedTemporaryFile(suffix='.png') as f:
   f.write(data[part['texture'][0]:sum(part['texture'])]);f.flush()
   tex.image=bpy.data.images.load(f.name);tex.image.pack()
  mat.node_tree.links.new(tex.outputs[0],shader.inputs['Base Color'])
  shader.inputs['Roughness'].default_value=.25 if name=='eyes' else .53
 else:
  shader.inputs['Base Color'].default_value=(.053,.022,.011,1)
  shader.inputs['Metallic'].default_value=.36
  shader.inputs['Emission Color'].default_value=(1,.45,.085,1)
  shader.inputs['Emission Strength'].default_value=.54 if name=='filaments' else .013
 mesh.materials.append(mat)
def aim(o,point):o.rotation_euler=(Vector(point)-o.location).to_track_quat('-Z','Y').to_euler()
for pos,pow,col in [((-4,10,7),910,(1,.84,.7)),((4,6,4),370,(.73,.82,1)),((2,9,-3),1500,(1,.6,.2)),((-5,-3,6),820,(.9,.83,1))]:
 bpy.ops.object.light_add(type='AREA',location=pos)
 lamp=bpy.context.object;lamp.data.energy=pow;lamp.data.size=4;lamp.data.color=col
 aim(lamp,(0,6 if pos[1]>0 else -1,.5))
close=args[1]=='face'
bpy.ops.object.camera_add(location=(0,6.54 if close else 0,18 if close else 40))
cam=bpy.context.object;sc.camera=cam;cam.data.type='ORTHO';cam.data.ortho_scale=3.46 if close else 17.8
aim(cam,(0,cam.location.y,0))
sc.render.filepath=args[3];bpy.ops.render.render(write_still=True)

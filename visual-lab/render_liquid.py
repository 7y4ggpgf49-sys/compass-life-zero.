import bpy, math, random
from mathutils import Vector
random.seed(21)
bpy.ops.object.select_all(action='SELECT')
bpy.ops.object.delete(use_global=False)
scene=bpy.context.scene
scene.render.engine='CYCLES'
scene.cycles.samples=32
scene.cycles.use_denoising=True
scene.render.resolution_x=720
scene.render.resolution_y=720
scene.render.resolution_percentage=100
scene.render.fps=24
scene.frame_start=1
scene.frame_end=96
scene.world.color=(0.06,0.06,0.06)
mat=bpy.data.materials.new('Champagne liquid metal')
mat.use_nodes=True
bs=mat.node_tree.nodes.get('Principled BSDF')
bs.inputs['Base Color'].default_value=(0.83,0.65,0.43,1)
bs.inputs['Metallic'].default_value=1
bs.inputs['Roughness'].default_value=.16
mb=bpy.data.metaballs.new('Continuous liquid')
mb.resolution=.085
mb.render_resolution=.045
mb.threshold=.65
obj=bpy.data.objects.new('Liquid',mb)
scene.collection.objects.link(obj)
mb.materials.append(mat)
for branch in range(6):
    for i in range(13):
        u=i/12
        e=mb.elements.new()
        e.radius=.23+.22*math.sin(math.pi*u)+.08*math.sin(i*2+branch)
        for frame in range(1,98,4):
            p=2*math.pi*(frame-1)/96
            a=branch*math.tau/6+.55*math.sin(u*5+p+branch)
            r=.12+u*2.6
            e.co=(r*math.cos(a),r*math.sin(a),.45*math.sin(u*7+p+branch))
            e.keyframe_insert(data_path='co',frame=frame)
for i in range(22):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=24,ring_count=12,radius=random.uniform(.045,.16))
    o=bpy.context.object
    o.data.materials.append(mat)
    for poly in o.data.polygons: poly.use_smooth=True
    a=random.random()*math.tau
    r=random.uniform(1.2,3.4)
    for frame in range(1,98,4):
        p=math.tau*(frame-1)/96
        o.location=(r*math.cos(a+.15*math.sin(p)),r*math.sin(a+.15*math.sin(p)),.5*math.cos(a+p))
        o.keyframe_insert(data_path='location',frame=frame)
def aim(o): o.rotation_euler=(-o.location).to_track_quat('-Z','Y').to_euler()
for loc,power,size in [((0,4,5),1100,5),((-4,-1,3),900,3),((4,-3,2),700,2),((0,-4,5),800,4)]:
    bpy.ops.object.light_add(type='AREA',location=loc)
    o=bpy.context.object
    o.data.energy=power
    o.data.shape='RECTANGLE'
    o.data.size=size
    o.data.size_y=size*.35
    aim(o)
bpy.ops.object.camera_add(location=(0,0,10))
cam=bpy.context.object
aim(cam)
cam.data.type='ORTHO'
cam.data.ortho_scale=8
scene.camera=cam
scene.render.film_transparent=True
scene.render.image_settings.file_format='PNG'
scene.render.filepath='//liquid_frames/'
bpy.ops.wm.save_as_mainfile(filepath=bpy.path.abspath('//liquid_gold.blend'))
bpy.ops.render.render(animation=True)

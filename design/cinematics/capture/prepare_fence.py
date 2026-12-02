import bpy,math,os,sys
from pathlib import Path
scene=bpy.context.scene
target=Path(__file__).resolve().parent/'empty'
watcher=bpy.data.objects.get('Watchman warming himself beside the fire')
assert watcher and watcher.instance_collection and watcher.instance_collection.name.startswith('West-road watcher')
prototype=watcher.instance_collection
print("Removing existing object and its collection members",watcher.name,[x.name for x in prototype.all_objects],flush=True)
bpy.data.objects.remove(watcher,do_unlink=True)
for ob in list(prototype.all_objects):
 bpy.data.objects.remove(ob,do_unlink=True)
bpy.data.collections.remove(prototype,do_unlink=True)
assert all(not o.name.startswith('Watchman warming') for o in scene.objects)
cam=scene.camera;focus=cam.data.dof.focus_object
motion=[]
for n in range(122):
 t=1.+n*59./121.
 scene.frame_set(int(t),subframe=t-int(t))
 motion.append((cam.location.copy(),cam.rotation_euler.copy(),focus.location.copy()))
cam.animation_data_clear()
focus.animation_data_clear()
for ob in scene.objects:
 if ob.name.startswith('Fire at the camp'):
  order=0 if ob.name=='Fire at the camp' else int(ob.name.split('.')[-1])
  key=ob.data.shape_keys.key_blocks['Gust']
  for f in (72,88,101,116,123):
   key.value=.5+.42*math.sin(f*.23+order*1.3)
   key.keyframe_insert(data_path='value',frame=f)
heat=next(o for o in scene.objects if o.name.startswith('Warm pool around'))
for f in (71,83,97,109,123):
 heat.data.energy=39+6*math.sin(f*.42)
 heat.data.keyframe_insert(data_path='energy',frame=f)
for n,(p,r,focus_pos) in enumerate(motion,1):
 cam.location,cam.rotation_euler,focus.location=p,r,focus_pos
 for ob,prop in [(cam,'location'),(cam,'rotation_euler'),(focus,'location')]:ob.keyframe_insert(data_path=prop,frame=n)
scene.frame_start=1;scene.frame_end=122;scene.render.fps=24;scene.render.use_border=False
scene.render.resolution_percentage=100;scene.cycles.device='CPU';scene.frame_set(1)
scene.render.filepath='//renders/fence-'
bpy.context.preferences.filepaths.save_version=0
bpy.ops.file.pack_all()
bpy.ops.wm.save_as_mainfile(filepath=str(Path(__file__).resolve().parents[1]/'valley_chronicle/west_road_empty.blend'),compress=True)

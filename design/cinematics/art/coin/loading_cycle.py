"""Turn the existing hand-struck watch token into a true seamless loading loop."""
from pathlib import Path
import math
import bpy
from mathutils import Vector
P=Path(__file__).resolve().parent
sc=bpy.context.scene
sc.frame_set(1)
body=next(o for o in sc.objects if o.type=='EMPTY' and 'WATCH TOKEN' in o.name)
key=next(o for o in sc.objects if o.type=='LIGHT' and o.name.startswith('Broad softbox'))
key.animation_data_clear()
key.location=(-3.0,2.0,2.15)
key.rotation_euler=(-key.location).to_track_quat('-Z','Y').to_euler()
body.animation_data_clear()
body.name='00 • WATCH TOKEN | one-way loading spin'
body.rotation_mode='XYZ'
body.location=(0,0,0)
pitch=math.radians(-4);roll=math.radians(-6);phase=math.radians(-15)
# A single monotonic curve has no reversal. The endpoint is excluded from playback.
body.rotation_euler=(pitch,phase,roll)
body.keyframe_insert(data_path='rotation_euler',index=1,frame=1)
body.rotation_euler=(pitch,phase+math.tau,roll)
body.keyframe_insert(data_path='rotation_euler',index=1,frame=49)
anim=body.animation_data
anim.action.name='Loading coin • one forward revolution / 48 frames'
for layer in anim.action.layers:
    for strip in layer.strips:
        bag=strip.channelbag(anim.action_slot)
        if not bag:continue
        for fc in bag.fcurves:
            for k in fc.keyframe_points:k.interpolation='LINEAR'
            cyc=fc.modifiers.new(type='CYCLES')
            cyc.mode_before='REPEAT_OFFSET';cyc.mode_after='REPEAT_OFFSET'
sc.frame_start=1;sc.frame_end=48;sc.render.fps=24;sc.render.fps_base=1.0
sc.render.resolution_x=1080;sc.render.resolution_y=1080;sc.render.resolution_percentage=100
sc.render.filepath='//loading/coin_';sc.render.film_transparent=True
sc.render.image_settings.file_format='PNG';sc.render.image_settings.color_mode='RGBA'
sc['asset_notes']='Original western lamp and northern gate, struck into both faces of an old silver token. The loading action rotates monotonically 360 degrees about its local upright axis. Render frames 1–48 inclusive at 24 fps. Frame 49 is a mathematically identical, excluded seam endpoint.'
sc.timeline_markers.clear()
for frame,name in [(1,'West road • opening'),(15,'Milled edge I'),(27,'North wall'),(39,'Milled edge II')]:
    sc.timeline_markers.new(name,frame=frame)
samples=[]
for i in range(1,51):
    sc.frame_set(i);samples.append(body.rotation_euler.y)
for a,b in zip(samples,samples[1:]):assert abs((b-a)-math.tau/48)<2e-5,(a,b)
sc.frame_set(1);transform=body.matrix_world.copy();sc.frame_set(49)
assert max(abs(a-b) for row1,row2 in zip(transform,body.matrix_world) for a,b in zip(row1,row2))<1e-5
sc.frame_set(1)
bpy.context.preferences.filepaths.save_version=0
bpy.ops.wm.save_as_mainfile(filepath=str(P/'watch_coin.blend'),compress=True)
print('VERIFIED turn increments: 7.5 degrees; local start -15 degrees, last 337.5 degrees, exclusive endpoint 345 degrees',flush=True)

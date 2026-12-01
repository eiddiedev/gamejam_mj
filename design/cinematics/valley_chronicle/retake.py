from pathlib import Path
import bpy,sys,json,math
from mathutils import Matrix,Vector
from bpy_extras.object_utils import world_to_camera_view
p=Path(__file__).resolve().parent
sys.path.insert(0,str(p));from camera_recipe import CAMERA,DURATION
name=sys.argv[sys.argv.index('--')+1];keys=CAMERA[name];frames=DURATION[name]
s=bpy.context.scene;cam=s.camera;cam.animation_data_clear();cam.data.animation_data_clear()
s.timeline_markers.clear()
w=4.25;h=w*9/16;s.frame_start=1;s.frame_end=frames;s.render.fps=24
s.render.resolution_x=1920;s.render.resolution_y=1200;s.render.resolution_percentage=100
s.render.image_settings.file_format='JPEG';s.render.image_settings.color_mode='RGB';s.render.image_settings.quality=98
s.eevee.taa_render_samples=12
def physical_view(pars):
 u,v,cw,ax,ay,lens,rl=pars
 back=Vector((ax,ay,math.sqrt(1-ax*ax-ay*ay)));up=Vector((0,1,0));up=(up-back*up.dot(back)).normalized();right=up.cross(back)
 th=math.radians(rl);rx=right*math.cos(th)+up*math.sin(th);uy=up*math.cos(th)-right*math.sin(th)
 tar=Vector(((u-.5)*w,(.5-v)*h,0))
 cam.location=tar+back*w*cw*lens/36
 cam.rotation_euler=Matrix((rx,uy,back)).transposed().to_euler()
 cam.data.lens=lens
 return tar
for t,*pars in keys:
 fr=1+round((frames-1)*t);target=physical_view(pars)
 if name=='south':
  cam.data.dof.use_dof=True
  # Keeper of focus: cooking pot, child, royal sign. Limit far blur to readable fine lines.
  focus_uv=[
    (0.,.227,.492),(.182,.243,.492),(.378,.339,.506),(.559,.454,.528),
    (.736,.552,.483),(.878,.650,.433),(1.,.665,.431)]
  _,u,v=min(focus_uv,key=lambda q:abs(q[0]-t))
  mark=Vector(((u-.5)*w,(.5-v)*h,0))
  optic=cam.rotation_euler.to_matrix()@Vector((0,0,-1));cam.data.dof.focus_distance=(mark-cam.location).dot(optic)
  cam.data.dof.aperture_fstop=10.+3.*t
  cam.data.dof.keyframe_insert('focus_distance',frame=fr);cam.data.dof.keyframe_insert('aperture_fstop',frame=fr)
 else:cam.data.dof.use_dof=False
 cam.keyframe_insert('location',frame=fr);cam.keyframe_insert('rotation_euler',frame=fr);cam.data.keyframe_insert('lens',frame=fr)
 if name=='south' and t in [0,.559,1]:s.timeline_markers.new({0:'The iron pot',.559:'Two generations',1:'The king and his staff'}[t],frame=fr)
 if name=='flood' and t in [0,1]:s.timeline_markers.new('Millers at the sluice' if not t else 'The falling king',frame=fr)
for action in [cam.animation_data.action,cam.data.animation_data.action]:
 for layer in action.layers:
  for strip in layer.strips:
   for bag in strip.channelbags:
    for fc in bag.fcurves:
     for k in fc.keyframe_points:k.interpolation='BEZIER';k.handle_left_type='AUTO_CLAMPED';k.handle_right_type='AUTO_CLAMPED'
s['art_source']='Exact A/B sedimented-pigment materials selected in the 1440 x 600 reference sheet. Identical RGB board (zero differing pixels).'
s['shot_reference']='rev65/walls/retake.py camera angles, lenses and ease-out adapted across the cauldron, generations and giant king.'
s.render.filepath='//frames/'+name+'_'
corners=[Vector((-w/2,h/2,0)),Vector((w/2,h/2,0)),Vector((w/2,-h/2,0)),Vector((-w/2,-h/2,0))]
projects=[]
for fr in range(1,frames+1):
 s.frame_set(fr);b=[world_to_camera_view(s,cam,v) for v in corners];projects.append([[v.x*1920,(1-v.y)*1200] for v in b])
(p/(name+'-projection.json')).write_text(json.dumps(projects))
s.frame_set(1);bpy.context.preferences.filepaths.save_version=0;bpy.ops.file.pack_all()
bpy.ops.wm.save_as_mainfile(filepath=str(p/(name+'.blend')),compress=True)
s.render.resolution_percentage=50;s.eevee.taa_render_samples=8
for fr in [1,1+round((frames-1)*.50),frames]:
 s.frame_set(fr);s.render.filepath=str(p/(name+'-proof-'+str(fr)+'.jpg'));bpy.ops.render.render(write_still=True)

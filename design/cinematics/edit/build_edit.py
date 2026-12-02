"""Rebuild the editable 24 fps sequence using Blender 5.2 in background mode."""
from pathlib import Path
import os
import math
import json
import bpy

here = Path(__file__).resolve().parent
lock = json.loads((here / "sequence.json").read_text())
copy = json.loads((here / "copy.json").read_text())
cuts = lock["cuts"]
end = lock["end"]
fps = lock["fps"]
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.context.preferences.filepaths.save_version = 0

def setup(scene):
    scene.render.resolution_x, scene.render.resolution_y = 1920, 1200
    scene.render.resolution_percentage = 100
    scene.render.fps = fps
    scene.frame_start, scene.frame_end = 1, end
    scene.view_settings.view_transform = "Standard"
    scene.sequencer_colorspace_settings.name = "sRGB"
    scene.render.image_settings.file_format = "PNG"
    scene.render.filepath = "//render/" + scene.name + "-"
    return scene.sequence_editor_create().strips

def path(name):
    return str((here / name).resolve())

def image(name, file, channel, first, stop):
    item = strips.new_image(name, path(file), channel, first + 1)
    item.frame_final_duration = stop - first
    item.blend_type = "ALPHA_OVER"
    return item

def levels(strip, points):
    for frame, alpha in points:
        strip.blend_alpha = max(0, min(1, alpha))
        strip.keyframe_insert(data_path="blend_alpha", frame=frame+1)

def ease(t):
    t = min(1.,max(0.,t))
    return t*t*(3-2*t)

def clip(name,file,first,stop):
    item = strips.new_movie(name, path(file), 1, first+1)
    if item.frame_duration < stop-first:
        raise ValueError(f"{file} has {item.frame_duration} frames, needs {stop-first}")
    item.frame_final_duration = stop-first
    return item

names = {"coin":"Silver turn","coinout":"Coin to black","south":"Giants going south","flood":"Sluice battle","king":"The king's bones","gate":"The Black Wall","road":"West-road fence","fallen":"Northern fort","title":"Camp","c1":"Three centuries","c2":"The breach","c3":"Last survivor","c4":"Carry the fire"}
audio = [("Narrator","voice.flac"),("Score, ambience and foley","score-ambience-foley.flac"),("Snow passing the lens","snowfront.flac")]
edit=bpy.context.scene
edit.name="01 Layered edit"
match=bpy.data.scenes.new("02 Locked picture")
for scene in (edit, match):
    strips=setup(scene)
    for channel,(label,filename) in enumerate(audio,9):
        strips.new_sound(label,path("../opening_sound/final/"+filename),channel,1)
    for (key,first),stop in zip(cuts.items(),[*cuts.values()][1:]+[end]):
        scene.timeline_markers.new(names[key],frame=first+1)
        if scene==match:
            clip(names[key],("media/" if key in ("coin","coinout") else "conform/")+key+".mp4",first,stop)
            continue
        if key in copy["cards"]:
            page=image(names[key]+" | paper","../art/cards/plate.png",1,first,stop)
            if key=="c1":levels(page,[(first,0),(first+12,1)])
            for channel,lang in ((3,"en"),(4,"zh")):
                layer=image(names[key]+" | "+lang,"layers/"+key+"-"+lang+".png",channel,first,stop)
                levels(layer,[(first,0),(first+(12 if lang=="en" else 9),1),(stop-9,1),(stop-1,0)])
        elif key=="title":
            clip("Camp | graded camera","media/camp-background.mp4",first,stop)
            for ch,(file,label) in enumerate([("gold-scatter","Amber halation"),("gold-face","Gilded lettering"),("title-zh","Chinese title")],2):
                layer=image(label,"layers/"+file+".png",ch,first,stop)
                if ch==2:layer.blend_type="SCREEN"
                pts=[(first,0),(first+16,0)]
                for f in range(17,77):
                    a=.032+.968*ease((f-17)/59)
                    pts.append((first+f,a*a if ch==2 else a))
                levels(layer,pts)
            f=lock["prompt_frame"]
            prompt=image("Start prompt","layers/start.png",5,f,stop)
            levels(prompt,[(f,.6),(f+7,1)])
        else:
            item=clip(names[key],"media/"+("fallen-weather" if key=="fallen" else key)+".mp4",first,stop)
            if key in ("south","road"):
                item.blend_type="ALPHA_OVER"
                levels(item,[(first,0),(first+39,1)] if key=="south" else [(stop-18,1),(stop-1,0)])
    if scene==edit:
        for row in copy["captions"]:
            a,b=row["in_frame"],row["out_frame"]
            lo,hi=math.floor(a),math.ceil(b)
            item=image(row["text"],"layers/"+row["file"],7,lo,hi)
            levels(item,[(a,0),(a+2.5,1),(b-2.5,1),(b,0)])
    scene.frame_set(1)
# Save real media paths relative to this file for relocatable checkouts.
target=here/"The_Long_Watch.blend"
for area in bpy.context.screen.areas:
    if area.type=="VIEW_3D":
        area.type="SEQUENCE_EDITOR"
        area.spaces.active.view_type="SEQUENCER_PREVIEW"
bpy.ops.wm.save_as_mainfile(filepath=str(target),compress=True)
bpy.ops.file.make_paths_relative()
bpy.ops.wm.save_as_mainfile(filepath=str(target),compress=True)

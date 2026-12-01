from pathlib import Path
import numpy as np
import cv2
from PIL import Image, ImageOps, ImageDraw
D=Path(__file__).resolve().parent
old=D.parent/'references/card-proof.png'
bone=D.parent/'references/right-bones.png'
def bcurve(p0,p1,p2,p3):
    pts=np.array([p0,p1,p2,p3]);ts=np.linspace(0,1,38)[:,None]
    return (1-ts)**3*pts[0]+3*(1-ts)**2*ts*pts[1]+3*(1-ts)*ts**2*pts[2]+ts**3*pts[3]

def corner_stencil():
    # A privately drawn foliated corner piece. Its seed is a square lashing drawn from scratch. The two stems are different lengths.
    w,h,s=255,218,3
    im=Image.new('L',(w*s,h*s));d=ImageDraw.Draw(im)
    def ln(coords,v=220,lw=1):
        d.line([tuple(np.array(p)*s) for p in coords],fill=v,width=max(1,round(lw*s)),joint='curve')
    def bez(a,b,c,e,v=220,lw=2):
        ln(bcurve(a,b,c,e),v,lw)
    def shape(a,b,c,t,d1,d2,v):
        pts=np.vstack((bcurve(a,b,c,t),bcurve(t,d1,d2,a)))*s;d.polygon([tuple(p) for p in pts],fill=v)
    # Stems coil around the flower that anchors the corner.
    for pts,lw,v in [
      ([(4,104),(4,3),(112,3)],1.8,190), ([(9,99),(9,8),(103,8)],.8,180),
      ([(22,79),(18,56),(46,39),(70,40)],2.4,236),
      ([(70,40),(110,37),(120,65),(100,76)],2.6,236),
      ([(100,76),(85,84),(69,74),(73,61)],2,225),
      ([(73,61),(76,49),(91,51),(89,61)],1.7,229),
      ([(88,63),(92,58),(97,63),(93,67)],1,172),
      ([(109,47),(128,39),(125,23),(148,21)],2,232),
      ([(148,21),(164,21),(169,30),(160,34)],1.7,215),
      ([(161,34),(155,37),(151,30),(156,28)],1.4,210),
      ([(159,22),(176,12),(188,17),(200,13)],1.8,226),
      ([(198,14),(217,15),(220,10),(233,8)],1.5,212),
      ([(143,20),(138,12),(129,13),(124,14)],1,183),
      ([(46,62),(48,79),(34,94),(30,103)],2.2,225),
      ([(31,102),(21,120),(37,131),(44,124)],2,230),
      ([(44,124),(54,114),(42,105),(39,113)],1.7,215),
      ([(30,111),(20,126),(15,140),(22,157)],2.2,218),
      ([(22,157),(30,174),(16,185),(16,193)],1.7,220),
      ([(17,192),(11,200),(15,208),(19,210)],1.3,181),
      ([(39,45),(63,28),(82,25),(103,27)],2.5,240),
      ([(102,27),(113,28),(116,20),(120,18)],1.2,200),
    ]:
        if len(pts)==4:bez(*pts,v,lw)
        else:ln(pts,v,lw)
    # Barbed acanthus leaves each use their own vein and counter-cut.
    def leaf(base,tip,width,sign):
        a=np.array(base,float);end=np.array(tip,float);vec=end-a;le=np.linalg.norm(vec);t=vec/le;n=np.array([-t[1],t[0]])*sign
        l=a+t*le*.30+n*width;rr=a+t*le*.77+n*width*.25;rettip=a+t*le*.80-n*width*.44
        pts1=bcurve(a,l,rr,end)
        pts2=bcurve(end,rettip,a+t*le*.35-n*width*.55,a)
        d.polygon([tuple(q*s) for q in np.vstack((pts1,pts2))],fill=228)
        ln(bcurve(a+t*2,a+t*le*.25+n*width*.46,a+t*le*.7+n*width*.20,end-t*2),38,.9)
        for u in [.34,.54,.70]:
            st=a+t*(le*u)+n*width*.14
            bez(st,st+t*2+n*width*.18,st+t*(le*.09)+n*width*.36,st+t*(le*.12)+n*width*.39,35,.62)
    for a,e,wv,sign in [
      ((45,42),(56,16),10,1),((49,40),(67,16),9,-1),((63,32),(90,20),7,1),
      ((78,40),(97,35),5,-1),((53,43),(60,62),10,-1),
      ((69,42),(86,47),6,1),((77,75),(65,65),5,1),
      ((105,74),(119,54),8,-1),((120,36),(128,15),9,1),((123,32),(145,36),6,-1),
      ((139,22),(153,12),5,-1),((171,19),(177,12),5,1),((180,17),(194,23),6,-1),
      ((208,13),(223,18),5,-1),((217,13),(229,4),5,-1),((229,9),(242,8),3,-1),
      ((39,82),(54,86),7,-1),((35,91),(44,73),8,1),((30,101),(18,87),8,-1),
      ((30,121),(20,112),6,1),((19,141),(12,129),6,-1),((21,150),(30,136),8,-1),
      ((22,164),(31,154),5,1),((18,183),(12,172),5,1),((16,194),(23,184),4,-1),
    ]: leaf(a,e,wv,sign)
    # A square lashing holds the two foliate stems together: original rope, four turns.
    for direction in [-1,1]:
        for off in [0,2.2,4.6]:
            if direction==1:
                pts=bezier_local=[(15+off,31),(20+off,20),(36+off,19),(46+off,29),
                                  (49+off,38),(43+off,43),(34+off,39),(25+off,29)]
            else:
                pts=[(21,38+off),(24,28+off),(34,22+off),(43,26+off),(44,36+off),(32,44+off),(23,41+off)]
            ln(pts,183 if off!=2.2 else 55,1.1)
    return im.resize((w,h),Image.Resampling.LANCZOS)
im=cv2.imread(str(old)); ref=im.copy();hh,ww=im.shape[:2]
g=cv2.cvtColor(im,cv2.COLOR_BGR2GRAY)
msk=np.zeros(g.shape,np.uint8)
def maskbox(x1,y1,x2,y2,threshold):
    msk[y1:y2,x1:x2]=np.uint8(g[y1:y2,x1:x2]>threshold)*255
maskbox(208,213,761,361,45);maskbox(277,457,689,495,45)
for x1,x2 in [(56,188),(771,908)]:
    for y1,y2 in [(44,165),(436,556)]:maskbox(x1,y1,x2,y2,36)
msk=cv2.dilate(msk,cv2.getStructuringElement(cv2.MORPH_ELLIPSE,(3,3)))
im=cv2.inpaint(im,msk,3,cv2.INPAINT_TELEA).astype(np.float32)
# Retain the supplied left-side print down to its individual ridges; clean only old typesetting.
rng=np.random.default_rng(2798)
rnd=rng.normal(0,1,(hh,ww)).astype(np.float32)
cloud=cv2.resize(rng.normal(size=(10,18)).astype(np.float32),(ww,hh),interpolation=cv2.INTER_CUBIC)
empty=10+.53*rnd+.61*cloud
empty=np.stack([empty-.23,empty+.06,empty+.11],axis=2)
strip=cv2.imread(str(bone),cv2.IMREAD_GRAYSCALE)
strip=cv2.resize(strip,(363,645),interpolation=cv2.INTER_AREA)
bone_canvas=np.zeros((hh,ww),np.float32)
x0=628;y0=-17;rightpart=ww-x0
bone_canvas[:,x0:]=strip[-y0:-y0+hh,:rightpart].astype(np.float32)
# Slight asymmetric fade at the fold, matched to the density of the supplied proof.
xx=np.arange(ww)[None,:]
fade=np.clip((xx-676)/75,0,1);fade=fade*fade*(3-2*fade)
new=empty+np.minimum(22,np.maximum(0,bone_canvas-2)*.39)[:,:,None]
Image.fromarray(cv2.cvtColor(im.astype('uint8'), cv2.COLOR_BGR2RGB)).save(D/'paper-left.png')
right=Image.fromarray(cv2.cvtColor(new.astype('uint8'),cv2.COLOR_BGR2RGB)).convert('RGBA')
right.putalpha(Image.fromarray(np.uint8(np.broadcast_to(fade,(hh,ww))*255)))
right.save(D/'right-bones.png')
im=im*(1-fade[:,:,None])+new*fade[:,:,None]
back=Image.fromarray(cv2.cvtColor(np.uint8(np.clip(im,0,255)),cv2.COLOR_BGR2RGB)).resize((1920,1200),Image.Resampling.LANCZOS).convert('RGBA')
corner=corner_stencil();arr=np.asarray(corner).astype(np.float32)
rnd=np.random.default_rng(145);wear=np.clip(.73+rnd.normal(0,.10,arr.shape),.42,.96);mask=Image.fromarray(np.uint8(arr*wear));c=Image.new('RGBA',corner.size,(169,168,159));c.putalpha(mask)
ornaments=Image.new('RGBA',back.size)
for part,xy in [(c,(-3,-2)),(ImageOps.mirror(c),(1920-c.width+3,-2)),(ImageOps.flip(c),(-3,1200-c.height+2)),(ImageOps.flip(ImageOps.mirror(c)),(1920-c.width+3,1200-c.height+2))]:
    back.alpha_composite(part,xy)
    ornaments.alpha_composite(part,xy)
ornaments.save(D/'corners.png')
back.convert('RGB').save(D/'plate.png')

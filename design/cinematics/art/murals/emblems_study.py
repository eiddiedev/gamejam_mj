"""Two rock records. Historical marks use the original West Road copper and worn-rock recipes."""
from pathlib import Path
import math, random, sys
import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter
p=Path(__file__).resolve().parent;old=p/'underpainting'
sys.path.insert(0,str(p))
import art as legacy
import engrave
W,H,S=legacy.W,legacy.H,legacy.S
rr=random.Random(873)
def line(b,points,thick=2,ink=225):
    q=np.array(points,dtype=float)
    pts=[]
    for start,end in zip(q,q[1:]):
        diff=end-start;distance=np.linalg.norm(diff)
        length=max(2,int(distance/3.4))
        vals=np.linspace(start,end,length)
        normal=np.array([-diff[1],diff[0]])/max(1.,distance)
        rng=np.random.default_rng(rr.randrange(900000))
        shakes=gaussian_filter(rng.normal(size=length),.8)*min(1.15,thick*.19)
        vals+=normal*shakes[:,None];pts.extend(vals[:-1])
    pts.append(q[-1]);b.cut(pts,thick,ink)
def arc(b,points,w=2,ink=224):
    q=engrave.spline(points,max(9,len(points)*14))
    b.cut(q,w,ink)
def closed(b,points,ink=214):
    b.poly(points,ink)
def path_details(b,pts,widths,ink=218):
    path=engrave.spline(pts,126);normal=engrave.norm(path)
    width=np.interp(np.linspace(0,1,len(path)),np.linspace(0,1,len(widths)),widths)
    s1=path+normal*width[:,None]*.52;s2=path-normal*width[:,None]*.48
    b.poly(np.vstack((s1,s2[::-1])),ink)
    for side,side_shift in ((-1,-.34),(1,.31)):
        for i in range(6,len(path)-9,rr.randint(8,15)):
            count=rr.randint(3,9);off=side_shift*rr.uniform(.7,1.07)
            b.cut(path[i:i+count]+normal[i:i+count]*width[i:i+count,None]*off,rr.uniform(.5,1.5),rr.randint(8,81))
    for i in range(8,len(path)-9,6):
        delta=rr.randint(1,5)
        a=path[i]+normal[i]*width[i]*rr.uniform(-.33,.32)
        c=path[i+delta]+normal[i+delta]*width[i+delta]*rr.uniform(-.38,.36)
        b.path([a,c],rr.uniform(.43,.97),rr.choice([46,63,117,155]))
def curved(b,pts,w=5,ink=210):
    path_details(b,pts,[w*.50]+[w]*(len(pts)-2)+[w*.53],ink)
def loop(b,cx,cy,rx,ry,tilt,width,ink=207):
    theta=np.linspace(0,2*math.pi,87);ox=rx*np.cos(theta);oy=ry*np.sin(theta)
    # Slightly hammered oval. The ends meet with uneven overlap.
    xx=cx+ox*math.cos(tilt)-oy*math.sin(tilt);yy=cy+ox*math.sin(tilt)+oy*math.cos(tilt)
    q=np.stack((xx,yy),axis=1); b.path(q,max(.5,width),ink);b.cut(q[58:82],width*.63,ink)
def stamp(b,center,angle,sc=1):
    """Stamped king sign: three forked points, parallel basal band with a single punched disc."""
    c=np.cos(angle);s=np.sin(angle)
    def at(x,y):return (center[0]+sc*(c*x-s*y),center[1]+sc*(s*x+c*y))
    def seg(pts,width):path_details(b,[at(x,y) for x,y in pts],np.array([.65]+[1.]*(len(pts)-2)+[.55])*width*sc,229)
    # Old forked diadem, a broad broken charcoal sign with three irregular hammered spears.
    closed(b,[at(x,y) for x,y in [(-50,5),(-65,-36),(-45,-16),(-34,3),(-22,-16),(-18,0),(-5,0),(1,-51),(10,-9),(10,0),(27,-15),(25,3),(45,-12),(63,-34),(50,5),(29,12),(2,16),(-27,14)]],196)
    for xx in [-40,-27,-16,-6,9,21,34]:
        line(b,[at(xx,5),at(xx+4,9)],.9*sc,18)
    seg([(-49,6),(-28,11),(2,13),(28,11),(51,4)],8.2)
    seg([(-45,-2),(-23,2),(3,4),(28,1),(48,-6)],3.3)
    for x0,y0,dx,dy in [(-45,5,-16,-39),(-22,9,-5,-24),(1,10,0,-54),(27,8,8,-30),(48,4,17,-40)]:
        seg([(x0,y0),(x0+dx*.38,y0+dy*.43),(x0+dx,y0+dy)],5.4 if abs(x0)<3 or abs(x0)>42 else 3.1)
    for x,y in [(-61,-34),(1,-44),(65,-36)]:
        cen=at(x,y);loop(b,*cen,3.4*sc,4.4*sc,angle,1.6,197)
    loop(b,*at(1,5),3.8*sc,3.6*sc,angle,1.5,110)
def person(b,cx,feet,scale=1,rot=0,crown=False,pose='walk'):
    """Profile arranged as familiar early northern rock art: peg head, long nose, split heels."""
    ca,sa=math.cos(rot),math.sin(rot)
    def trans(pt):
        x,y=pt;return (cx+scale*(ca*x-sa*y),feet+scale*(sa*x+ca*y))
    def limb(pts,wd,ink=209):
        path_details(b,[trans(pt) for pt in pts],np.array(wd)*scale,ink)
    body=[(-8,-165),(3,-159),(10,-149),(3,-131),(-4,-123),(-8,-108),(2,-90),(1,-80),(-14,-78),(-26,-77),(-24,-88),(-18,-106),(-17,-126),(-28,-144),(-25,-148)]
    closed(b,[trans(pt) for pt in body],223)
    limb([(-6,-168),(-11,-130),(-15,-100),(-13,-77)],[10,16,20,16],225)
    for i in range(4):
        line(b,[trans((-19+2*i,-148)),trans((-11+2*i,-140))],.8*scale,40)
    line(b,[trans((-20,-87)),trans((-11,-90)),trans((-3,-90))],1.5*scale,71)
    # Long, horizontal jaw stroke, drilled eye and forward beak-like profile.
    head=[(-8,-195),(1,-195),(6,-188),(6,-183),(12,-178),(4,-176),(3,-166),(-6,-166),(-11,-175),(-11,-187)]
    closed(b,[trans(pt) for pt in head],222)
    x,y=trans((2,-185));b.dot(x,y,scale*1.55,15)
    if crown:stamp(b,trans((-3,-202)),rot,scale*.82)
    if pose=='walk': 
        arms=[([(-9,-150),(5,-128),(24,-108),(44,-114)],[7,7,5,3]),([(-11,-147),(-27,-123),(-38,-99)],[6,6,3])]
        legs=[[(-12,-80),(4,-61),(26,-39),(19,-5),(31,-2)],[(-15,-79),(-31,-51),(-45,-14),(-59,-7)]]
    elif pose=='small':
        arms=[([(-9,-150),(-25,-169),(-34,-183),(-46,-184)],[7,7,5,2]),([(-6,-143),(9,-119),(23,-111)],[5,6,2])]
        legs=[[(-12,-79),(-2,-57),(12,-30),(17,-5),(28,-3)],[(-15,-79),(-24,-49),(-38,-12),(-51,-7)]]
    elif pose=='pull':
        arms=[([(-8,-149),(11,-132),(31,-130),(63,-124)],[6,7,6,3]),([(-10,-142),(10,-120),(30,-120),(60,-121)],[6,6,5,2])]
        legs=[[(-14,-81),(8,-68),(30,-44),(39,-8),(52,-1)],[(-15,-79),(-37,-55),(-64,-19),(-82,-10)]]
    else:
        arms=[([(-10,-150),(20,-152),(47,-133),(63,-130)],[8,8,6,4]),([(-10,-142),(-42,-157),(-60,-168)],[6,7,3])]
        legs=[[(-13,-79),(16,-57),(40,-2),(51,1)],[(-16,-79),(-49,-49),(-61,-22),(-77,-21)]]
    for ap,wd in arms:limb(ap,wd)
    for pts in legs:limb(pts,[9.7,9,6.4,4,3][:len(pts)],223)
def footprints(b,coords,scale=1):
    for i,(x,y,angle) in enumerate(coords):
        s=scale*(1+rr.uniform(-.13,.14));t=np.array([math.cos(angle),math.sin(angle)]);n=np.array([-t[1],t[0]]);c=np.array([x,y])+(i%2-.5)*8*s*n
        outline=[(-8,-2),(-5,-4),(-1,-3),(1,-4),(8,-4),(10,-1),(8,2),(1,3),(-4,3),(-8,2)]
        b.poly([c+t*a*s+n*d*s for a,d in outline],rr.randint(137,199))
def pot(b):
    # Use a few confident contour strokes. Leave the stone visible inside so mineral pores read.
    path_details(b,[(120,310),(260,303),(374,302),(464,297),(566,295)],[2,9,10,6,1.4],216)
    path_details(b,[(272,442),(277,400),(299,359),(328,345),(358,357),(384,395),(389,435)],[4,7,7,8,6,5,4],219)
    for pts in [[(310,304),(313,320),(324,334),(329,346)],[(341,303),(339,322),(330,336)]]:curved(b,pts,4.2)
    for x in [266,387]:loop(b,x,440,9,13,-.13,4,228)
    # A tripod cauldron with a convex belly and uneven hammered rim.
    arc(b,[(252,436),(280,428),(330,427),(374,430),(404,435)],5.6,230)
    path_details(b,[(252,440),(252,467),(264,500),(285,524),(327,538),(367,526),(390,504),(403,466),(403,438)],[5,9,12,12,16,14,9,7,5],232)
    arc(b,[(255,444),(293,451),(357,452),(400,441)],3.8,230)
    arc(b,[(261,457),(292,466),(363,466),(395,453)],2.4,216)
    for i in range(33):
        x=268+i*3.65;y=460+7*math.sin(i*math.pi/32)
        line(b,[(x,y-4),(x+2.8,y+1.4)],.75,178)
    # Black hammered lower belly, irregular incisions wash out through the grain.
    outline=[(252,470),(264,482),(281,492),(306,497),(334,498),(360,494),(386,480),(400,466),(396,486),(387,503),(365,525),(348,535),(326,538),(302,535),(283,524),(268,508),(257,488)]
    closed(b,outline,191)
    for i in range(39):
        x=263+i*3.18;wide=1-abs(x-329)/69;start=483+14*max(0,wide);length=(5+12*max(0,wide))*rr.uniform(.35,1.)
        line(b,[(x,start),(x+2,start+length*.4),(x+3.4,start+length)],rr.uniform(.65,1.5),rr.randint(14,85))
    for i in range(15):
        a=i/14; yy=472+37*a; x1=259+27*a; x2=400-33*a
        if i%3==0:
            arc(b,[(x1,yy),(x1+13,yy+6),(x1+22,yy+7)],.9,147)
            arc(b,[(x2-16,yy+9),(x2-6,yy+5),(x2+1,yy)],.8,153)
    for x,y in [(285,529),(364,530)]:path_details(b,[(x,y),(x-2,y+11),(x-9,y+17)],[5,7,1],221)
    for x in (157,504):
        for i in range(4):line(b,[(x+i*3,300),(x+i*3+1,309)],.95,183)
def background(b,key):
    oldink=np.asarray(Image.open(old/(key+'_ink.png')).convert('L'),dtype='f')
    Y,X=np.indices(oldink.shape,dtype='f');X/=2;Y/=2
    edge=np.maximum(legacy.sigm((188-X)/137),legacy.sigm((X-1334)/122))
    bottom=legacy.sigm((Y-616)/170)
    # Original lower contour registers are retained. Remove its ribs/lantern and all later architecture.
    wide=legacy.sigm((530-X)/120)+legacy.sigm((X-1005)/150)
    mask=(.05*edge+.36*bottom)*np.clip(wide,0,1)
    # Preserve original fine framing rules only at far left/right to avoid a title frame.
    src=Image.fromarray(np.uint8(np.clip(oldink*mask,0,255)))
    b.im=src;b.d=__import__('PIL.ImageDraw',fromlist=['Draw']).Draw(src)
    for j,range_ in enumerate([(42,575),(580,1014),(1045,1495)]):
        legacy.ridge(b,660+22*j,86 if key=='A' else 58,1.42+j*.63,1,rr,*range_,shadow=.32)
    legacy.currents(b,rr,-1,164,5,176);legacy.currents(b,rr,1,201,6,188)
def south():
    b=legacy.Copper();background(b,'A');pot(b)
    # Larger and smaller footprints lead between the single adult and child and their king.
    person(b,689,577,1.02,rot=.035);person(b,758,584,.55,rot=-.04,pose='small')
    footprints(b,[(543+21*i,559+13*math.sin(i/3),.04-.1*math.sin(i/5)) for i in range(6)],.84)
    footprints(b,[(834+26*i,575-4*i,-.16) for i in range(7)],1.04)
    footprints(b,[(841+22*i,593-5*i,-.19) for i in range(5)],.54)
    person(b,1102,557,1.34,rot=-.055,crown=True)
    curved(b,[(1160,385),(1172,438),(1185,513),(1186,562)],6.5,216)
    line(b,[(1134,397),(1147,389),(1160,385)],2.7,216)
    return b
def flood():
    b=legacy.Copper();background(b,'B')
    # Primitive elevation of the millgate, paired posts and a column of water in its square opening.
    # The oldest waterwheel is recorded from the side, with paired ring scars and uneven paddles.
    cx,cy,rad=192,413,70
    for k in range(10):
        a=.70+math.tau*k/10;b1=a+.25
        for radius,width in [(rad,3.6),(rad-6,1.15)]:
            q=[(cx+math.cos(t)*radius,cy+math.sin(t)*radius) for t in np.linspace(a,b1+.29,14)]
            if q[len(q)//2][0]<199:b.path(q,width,187)
        if math.cos(a)<.05:
            aa=a+.04
            line(b,[(cx+math.cos(a)*8,cy+math.sin(a)*8),(cx+math.cos(aa)*(rad-4),cy+math.sin(aa)*(rad-4))],2.1,186)
    loop(b,cx,cy,6,7,.20,2.,205)
    for pts,width in [([(196,570),(206,420),(203,306)],[13,13,8]), ([(436,552),(434,399),(428,303)],[10,14,9]), ([(188,308),(308,303),(455,306)],[5,13,5]), ([(194,331),(316,324),(444,327)],[3,8,3])]:path_details(b,pts,width,219)
    for x in (213,421):
        for j in range(4):line(b,[(x-8,339+j*4),(x+10,334+j*4)],1.7,198)
    for j in range(8):
        x=237+j*23.1;line(b,[(x,349),(x+1.5,398),(x-1,431)],2.3 if j in(0,7) else 1.,210)
    for y in (347,399,429):line(b,[(229,y),(317,y-2),(407,y)],2.8,214)
    for j in range(13):
        x=230+13*j;arc(b,[(x,436),(x+2,453),(x-5.1,479),(x+2.5,503),(x-8,525),(x-15,545)],1.25+0.5*(j%3==0),187)
    for j in range(15):
        xs=148+rr.randrange(13,59);ys=548+3.3*j
        arc(b,[(xs,ys),(263,ys+5),(343,ys-9),(412,ys-11),(486+rr.randrange(-12,29),ys-19)],.8+(j%4==0)*.66,rr.randint(140,204))
    # Two small ferrymen at the left strain together. Every fork is a single handdriven incision.
    person(b,535,511,.45,rot=-.20,pose='pull');person(b,590,525,.55,rot=-.27,pose='pull')
    # Giant's fall is a disproportionate rotated sign. The falling crown repeats the royal sign from wall A.
    person(b,970,515,1.10,rot=1.00,pose='fall')
    stamp(b,(1234,414),1.1,1.55)
    # The outward-held arms hand the chain to the drawing of the bound ankle.
    pts=engrave.spline([(552,460),(642,455),(743,471),(849,492),(928,513),(995,528)],360)
    lengths=np.r_[0,np.cumsum(np.linalg.norm(np.diff(pts,axis=0),axis=1))]
    for i,dist in enumerate(np.arange(1,lengths[-1]-7,12.9)):
        j=min(len(pts)-2,np.searchsorted(lengths,dist));j1=min(len(pts)-1,j+3);q=pts[j];vec=pts[j1]-q;ang=math.atan2(vec[1],vec[0])
        loop(b,*q,9.95,4.0 if i%2==0 else 2.55,ang+.05*math.sin(i*.8),2.45,rr.randint(197,237))
    # Long horizontal current under the broken reign.
    for i in range(5):
        arc(b,[(875,626+i*4),(965,615+i*3),(1047,625+i*6),(1174,600+i*5),(1270,596+i*5)],.78+(i==1)*.55,125+i*6)
    return b
for key,func in [('A',south),('B',flood)]:
    b=func();arr=np.asarray(b.im,dtype='f');r=np.random.default_rng(336+ord(key))
    # Discontinuous pigment in stone pores, broken in dabs and dry lines rather than digital outlines.
    holes=gaussian_filter(r.random(arr.shape,dtype='f'),.9);frac=np.clip((holes-.56)*5.8,0,.66)
    arr*=1.-frac
    Image.fromarray(np.clip(arr,0,255).astype('uint8')).save(p/(key+'_ink.png'))

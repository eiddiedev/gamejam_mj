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
    return b

# Pictorial register. Each contour is drawn in the vocabulary of the earlier
# giant rib and torch masters: a dark outline, a broken return cut and internal
# ribbons of finer hatching. A figure never comes from the discarded illustrations.
def make_figure(b,cx,cy,scale,seed,mode='traveller',tilt=0,pack=False):
    rng=random.Random(seed);ca,sa=math.cos(tilt),math.sin(tilt)
    eyelevel=False
    headtilt=.19 if mode=='fallen' else tilt
    def at(q):
        a=np.asarray(q,dtype=float)
        if eyelevel and mode=='fallen':
            n=np.array([-10.,-168.]);neck_world=np.array([cx+scale*(n[0]*ca-n[1]*sa),cy+scale*(n[0]*sa+n[1]*ca)])
            a=a-n;ch,sh=math.cos(headtilt),math.sin(headtilt)
            return neck_world+scale*np.stack((a[...,0]*ch-a[...,1]*sh,a[...,0]*sh+a[...,1]*ch),axis=-1)
        return np.stack((cx+scale*(a[...,0]*ca-a[...,1]*sa),cy+scale*(a[...,0]*sa+a[...,1]*ca)),axis=-1)
    def taper(points,thick,col=219):
        arc(b,at(points),max(.40,thick*scale),col)
    def stroke(points,w,col=220):
        line(b,at(points),max(.43,w*scale),col)
    def area(points,col):
        b.poly(at(points),col)
    def bound(points,width=2.8,col=218,fill=35):
        area(points,fill);stroke(points+[points[0]],width,col)
    def notch(points,width=1.3):stroke(points,width,rng.randint(12,62))
    def detail_ellipse(x,y,rx,ry,thick,ink):
        loop(b,*at((x,y)),rx*scale,ry*scale,tilt,thick*scale,ink)
    def limb(p,widths,col=212):
        path_details(b,at(p),scale*np.array(widths),col)
    king=mode in ('king','fallen'); child=mode=='child';pull=mode=='miller';fell=mode=='fallen'
    # Broad, bent legs and the turned-up, laden buskins, with wrap marks that follow each shin.
    if fell:
        legs=[ [(-22,-79),(-46,-53),(-61,-25),(-83,-4),(-97,-3)],
               [(-5,-73),(24,-65),(48,-59),(53,-21),(68,-13)] ]
    elif pull:
        legs=[ [(-23,-76),(-42,-50),(-62,-20),(-81,-5),(-93,-5)],
               [(-3,-74),(18,-57),(35,-42),(44,-9),(59,-5)] ]
    else:
        legs=[ [(-19,-76),(-42,-57),(-48,-33),(-66,-12),(-75,-9)],
               [(-2,-74),(14,-58),(28,-39),(30,-10),(49,-7)] ]
    for n,pts in enumerate(legs):
        limb(pts,[17,19,14,9,6],180+n*31)
        foot=pts[-2:];a,z=np.array(foot)
        v=(z-a);nz=np.array([-v[1],v[0]])/max(1,np.linalg.norm(v))
        outline=[a+np.array([-3,-8]),z+np.array([-2,-6]),z+np.array([5,-10]),z+np.array([8,-6]),z+np.array([8,1]),a+np.array([-4,4])]
        bound([tuple(k) for k in outline],1.9,228,170)
        # Leg bindings laid on the individual changing shin axis.
        st=np.array(pts[2]);ed=np.array(pts[3]);d=ed-st;nu=np.array([-d[1],d[0]])/max(1,np.linalg.norm(d))
        for k in range(6):
            t=.10+k*.14;rad=5.8-1.9*t;cen=st+d*t
            taper([cen-nu*rad,d*(.045)+cen,cen+nu*rad+d*.06],.80,16 if k%2 else 40)
    # A visibly weighted sack, its cross lashings, and the bow of the pack frame.
    if pack:
        bd=[(-35,-191),(-47,-193),(-50,-180),(-64,-180),(-77,-159),(-80,-124),(-70,-106),(-45,-111),(-32,-132)]
        bound(bd,2.8,214,42)
        for j in range(9):
            x=-74+j*4.1;taper([(x,-168),(x-2.5,-149),(x+2,-120)],.9,132)
        for j in range(6):taper([(-74,-160+j*7),(-59,-157+j*7),(-36,-162+j*6)],1.4,200)
        stroke([(-68,-113),(-79,-157),(-66,-182),(-49,-192)],2.0)
    # Back mantle. Broad, calm wedge, no contemporary action-movie musculature.
    cape=[(-16,-180),(-34,-172),(-49,-154),(-55,-126),(-76,-96),(-97,-81),(-83,-77),(-96,-67),(-79,-70),(-89,-58),(-64,-62),(-48,-58),(-54,-47),(-32,-55),(-19,-73),(-6,-116),(4,-155)]
    if child:
        cape=[(-13,-163),(-31,-152),(-35,-132),(-38,-105),(-46,-87),(-55,-73),(-35,-76),(-24,-70),(-7,-96),(1,-141)]
    bound(cape,3.2,228,100 if king else 71)
    for k in range(7 if not child else 4):
        a=k/(6 if not child else 3)
        taper([(-19-13*a,-164+7*a),(-32-10*a,-151),(-40-13*a,-123),(-48-24*a,-100),(-60-23*a,-84+9*a)],1.15+(k%3==0)*.6,184 if k%2 else 217)
    for k in range(9):
        x=-69+k*4.2;y=-85-k*.8
        stroke([(x-4,y),(x+1,y-7),(x+3,y-3)],.8,66 if k%2 else 171)
    # Tunic body and skirt, woven hems, a broken strand of lozenges.
    tunic=[(-19,-170),(-6,-174),(12,-167),(20,-151),(14,-131),(8,-116),(9,-98),(16,-78),(21,-68),(5,-63),(-5,-65),(-14,-58),(-28,-62),(-35,-55),(-43,-61),(-37,-85),(-32,-108),(-28,-143)]
    bound(tunic,2.5,230,58)
    for off in range(4):
        taper([(-29+off*8,-111),(-33+off*9,-92),(-37+off*11,-71)],.8+(off==1)*.4,169)
    taper([(-42,-68),(-27,-70),(-18,-67),(-9,-74),(4,-70),(19,-75)],2.35,218)
    for j in range(9):
        x=-35+j*5.9;y=-74-1.8*math.sin(j/1.8)
        stroke([(x-2.4,y),(x,y-3),(x+2.5,y),(x+.1,y+2.6),(x-2.4,y)],.82,183)
    # An ancient textile field. The first row is a herringbone braid, the others scales or warp.
    for k in range(5):
        x=-22+6.6*k
        stroke([(x-1,-145),(x+2.7,-142),(x-1.2,-139)],.9,192)
    if king:
        for k in range(4):
            for j in range(6):
                x=-25+j*6.3+(k%2)*2.8;y=-141+k*6.
                taper([(x,y),(x+2.5,y+3.0),(x+5.3,y+.4)],.95,180+k*6)
    else:
        for j in range(8):
            x=-28+j*5.7
            taper([(x,-136),(x+.4,-130),(x-2,-124)],.7,145)
    bound([(-31,-117),(9,-119),(11,-112),(-34,-109)],1.7,221,143)
    bound([(-5,-118),(2,-118),(2,-112),(-5,-112)],1.0,229,38)
    # Neck, archaic profile and a pierced, side-view eye; asymmetrical three-piece jaw.
    eyelevel=True
    neck=[(-16,-188),(2,-188),(4,-170),(-7,-162),(-20,-166),(-23,-176)]
    bound(neck,2.,202,86)
    face=[(-28,-207),(-21,-218),(-7,-224),(4,-221),(9,-217),(8,-208),(14,-198),(18,-195),(11,-192),(11,-188),(13,-185),(9,-182),(9,-177),(3,-175),(-6,-179),(-9,-170),(-17,-175),(-23,-187),(-27,-194)]
    bound(face,2.,223,49)
    taper([(-12,-207),(-2,-209),(7,-206),(2,-205)],1.9,226)
    stroke([(-3,-202),(2,-203),(6,-202),(2,-200),(-3,-202)],.8,221)
    stroke([(6,-197),(8,-193),(12,-193)],.95,203)
    stroke([(2,-186),(6,-186),(10,-185)],.9,201)
    detail_ellipse(-17,-197,3.5,4.5,.8,161)
    # Hair as a contour following the profile, not a photoreal portrait.
    hair=[(-28,-204),(-27,-214),(-17,-224),(-5,-226),(6,-221),(8,-214),(-3,-216),(-12,-210),(-16,-205),(-19,-195),(-27,-182),(-42,-171),(-54,-172),(-43,-177),(-54,-176),(-47,-183),(-51,-184),(-39,-192)]
    bound(hair,2.25,225,160)
    for k in range(5):
        taper([(-7-2*k,-219),(-21-k,-209),(-24-2*k,-196),(-34-2*k,-185),(-43-k,-179)],.9,19+9*k)
    if not child:
        beard=[(-14,-192),(-6,-187),(2,-185),(7,-183),(10,-180),(12,-179),(12,-172),(5,-165),(0,-156),(-3,-162),(-8,-154),(-12,-155),(-11,-160),(-20,-153),(-17,-164),(-24,-166),(-19,-175)]
        bound(beard,1.65,211,124)
        for k in range(5):
            x=-14+4.2*k;taper([(x,-181),(x+1,-177),(x-1,-171),(x-5,-164)],.85,34)
    if king:
        stamp(b,at((-7,-226)),headtilt,.62*scale)
    else:
        # narrow working cap / hide hood is different for juvenile, porter and miller.
        if mode=='miller':
            bound([(-29,-213),(-24,-224),(-13,-230),(-2,-229),(8,-222),(12,-214),(2,-216),(-11,-217)],1.7,193,94)
        elif child:
            taper([(-33,-201),(-24,-223),(-10,-230),(5,-226),(10,-219)],2.8,218)
    # Arms have distinct bent elbows, tapered forearms, bitten cuff and hand.
    eyelevel=False
    if mode=='carrier':
        arms=[([(-21,-156),(-37,-142),(-45,-158),(-40,-179)],[14,13,9,6]), ([(12,-151),(24,-138),(37,-155),(43,-183)],[15,13,8,6])]
    elif mode=='elder':
        arms=[([(-19,-155),(-31,-131),(-41,-107)],[13,11,6]), ([(12,-149),(30,-126),(46,-118),(61,-112)],[15,12,8,5])]
    elif child:
        arms=[([(-18,-147),(-32,-152),(-47,-174)],[13,10,6]), ([(10,-145),(20,-128),(28,-111)],[14,10,5])]
    elif pull:
        arms=[([(-19,-151),(-6,-131),(15,-134),(46,-128)],[15,14,10,7]), ([(12,-150),(19,-141),(34,-137),(54,-131)],[15,12,8,5])]
    elif fell:
        arms=[([(-19,-151),(-57,-146),(-94,-136),(-117,-120)],[17,14,9,6]), ([(9,-150),(44,-179),(64,-185),(95,-179),(121,-179),(130,-190)],[18,17,13,10,7,5])]
    else:
        arms=[([(-18,-151),(-38,-129),(-49,-112)],[14,12,7]), ([(13,-149),(31,-126),(54,-134),(74,-140)],[16,14,10,6])]
    for j,(points,widths) in enumerate(arms):
        limb(points,widths,195+j*19)
        a,z=np.array(points[-2],float),np.array(points[-1],float);d=z-a;L=np.linalg.norm(d);unit=d/max(1.,L);perp=np.array([-unit[1],unit[0]])
        cuff=z-.25*d
        for q in [0,2.7]:taper([cuff+perp*4-unit*q,cuff-unit*q+unit*1.,cuff-perp*4-unit*q],1.35,39)
        for k in range(3):
            off=(k-1)*2.1;v=z+perp*off
            taper([v-unit*2,v+unit*2,v+unit*5+perp*(.6-1.1*k)],.7,216)
    return at
def landscape(k):
    b=legacy.Copper();background(b,k)
    # Genuine landscape language from the approved panels: clipped sunken
    # mountain veins, broken horizons, huts and the curled water register.
    for y,am,phase,dep in [(238,75,1.2,1),(277,65,.47,1),(628,57,1.8,2),(706,58,2.9,3),(771,35,3.9,3)]:
        legacy.ridge(b,y,am,phase,dep,rr,57,1487,shadow=.62 if y<400 else .80)
    for ran,base,am,ph in [([(62,268),(879,1011),(1250,1445)],610,42,1.8), ([(60,224),(511,619),(985,1079),(1314,1480)],739,53,.48)]:
        legacy.groves(b,rr,ran,base,am,ph,21)
    # Use the actual valley cuttings from the old two wings, strongest down low.
    orig=np.asarray(Image.open(old/(k+'_ink.png')).convert('L'),dtype='f');Y,X=np.indices(orig.shape,dtype='f')/2
    sides=np.maximum(legacy.sigm((437-X)/147),legacy.sigm((X-1045)/170))
    mask=(.067+.62*legacy.sigm((Y-551)/179))*sides
    b.im=legacy.merge(b.im,Image.fromarray(np.uint8(orig*mask)))
    from PIL import ImageDraw
    b.d=ImageDraw.Draw(b.im)
    for xx,yy,ss in [(113,693,28),(138,690,21),(171,689,33),(1225,631,28),(1260,623,24),(1284,627,19)]:
        legacy.roof(b,xx,yy,ss)
    return b
def copy_marks(b,im,xx=0,yy=0):
    b.im=legacy.ink_layer(b.im,im,xx,yy);from PIL import ImageDraw
    b.d=ImageDraw.Draw(b.im)
def migration():
    b=landscape('A')
    # Secondary procession on the high shelf, with gaps to let the rock breathe.
    for i,(x,y,sc,t) in enumerate([(721,332,.255,-.07),(793,328,.29,.03),(825,334,.17,-.02),(903,318,.29,.025),(956,316,.26,.04)]):
        make_figure(b,x,y,sc,800+i,'traveller' if i!=2 else 'child',t,pack=i in(0,3))
    make_figure(b,166,532,1.18,401,'carrier',.035,True)
    make_figure(b,498,529,1.18,403,'carrier',-.004)
    pot(b)
    make_figure(b,702,578,1.04,411,'elder',.060,True)
    make_figure(b,797,562,.62,413,'child',-.044)
    footprints(b,[(842+20*i,584-4*i,-.15) for i in range(5)],.76)
    footprints(b,[(848+15*i,599-3*i,-.18) for i in range(4)],.44)
    make_figure(b,1121,563,1.55,420,'king',-.055)
    # The great king carries the long walking stave, its thin branch-bound head
    # crossing the ranks only as a vertical counterpoint to the heavy yoke.
    path_details(b,[(1232,284),(1230,354),(1235,416),(1244,478),(1245,547)],[2,5.7,7.0,5.8,2.4],230)
    for j in range(7):line(b,[(1228,305+j*3),(1234,303+j*3)],.82,194)
    for i in range(10):
        ox=rr.uniform(1,4)
        arc(b,[(1231,312+i*.72),(1251,308+i*.91),(1261+ox,299+i*.72),(1277,303+i*.54)],.65,150)
    # The road was cut into the panel in the old incarnation.
    legacy.pathway(b,[(371,808),(484,751),(612,717),(665,690),(600,674),(594,656),(677,636)],9,1.3,rr)
    return b
def battle():
    b=landscape('B');gate=flood()
    # Overlay the original timber/water treatment from this pass as a single
    # old pigment layer; the gate and the mill wheel have no independent depth.
    copy_marks(b,gate.im)
    # Chamfers, mortises, braces and timber pins add legibility to the gate without optical perspective.
    for x,top,bot,dx in [(200,304,546,4.5),(430,300,534,-3.5)]:
        for j in range(6):
            xx=x-4+j*1.65
            line(b,[(xx,top+rr.uniform(2,10)),(xx+1,top+54),(xx+dx*.4,bot-47),(xx+dx,bot-rr.randrange(0,22))],.78 if j%2 else 1.2,98+j*14)
        for j in range(7):loop(b,x+.5,top+22+j*27,2.2,1.15,.10,.85,127)
    for j in range(4):
        for ox in [0,85]:
            line(b,[(237+ox+j*2,350),(315+ox+j*2,396)],.67 if j else 2.,165)
    # The crew lean their shoulders away from the cable. Differing scale,
    # rhythm and working clothes for the elder at the gate and the three millers.
    for i,(x,y,sc,t) in enumerate([(470,494,.61,-.23),(533,522,.66,-.27),(609,539,.73,-.29)]):
        make_figure(b,x,y,sc,925+i,'miller',t)
    make_figure(b,928,508,1.78,946,'fallen',1.043)
    # Taut chain runs through the pulling hands to the lower bent knee.
    pts=engrave.spline([(476,404),(547,413),(619,438),(703,460),(799,486),(882,516),(953,549),(1014,570)],430)
    ds=np.r_[0,np.cumsum(np.linalg.norm(np.diff(pts,axis=0),axis=1))]
    for i,dist in enumerate(np.arange(0,ds[-1]-4,13.7)):
        j=min(len(pts)-3,np.searchsorted(ds,dist));q=pts[j];v=pts[j+2]-q;ang=math.atan2(v[1],v[0])
        loop(b,*q,10.5,4.7 if i%2==0 else 2.5,ang+.045*math.sin(i*.83),2.5,rr.randint(208,239))
        if i%3==0: 
            d=np.array([math.cos(ang),math.sin(ang)]);nu=np.array([-d[1],d[0]])
            b.path([q-d*4+nu*4,q+d*2+nu*3.9],.61,71)
    # Sharp ankle cinch plus hanging end links.
    for ox,oy,tilt in [(0,0,.38),(3,-4,.45),(6,-7,.45)]:
        loop(b,1015+ox,568+oy,8.4,3.2,tilt,1.25,219)
    # River beneath the gate, curving into the return wall; a second register
    # carries the names of the mill workers through signs, with no lettering.
    for side in [-1,1]:
        legacy.currents(b,rr,side,704 if side==-1 else 699,8,553 if side==-1 else 302)
    for i in range(7):
        arc(b,[(761,639+i*3.1),(871,628+i*3),(958,633+i*5),(1064,615+i*4.8),(1163,622+i*3),(1280,602+i*4)],.7+(i%3==0)*.56,133+i*7)
    return b
for key,func in [('A',migration),('B',battle)]:
    b=func();arr=np.asarray(b.im,dtype='f');r=np.random.default_rng(336+ord(key))
    holes=gaussian_filter(r.random(arr.shape,dtype='f'),.9);frac=np.clip((holes-.56)*4.4,0,.60)
    arr*=1.-frac
    Image.fromarray(np.clip(arr,0,255).astype('uint8')).save(p/(key+'_ink.png'))

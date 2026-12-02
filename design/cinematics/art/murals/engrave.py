"""Original story plates for the West Road. Every mark is drawn in this file."""
from pathlib import Path
import math,random
import numpy as np
from PIL import Image,ImageDraw,ImageFilter,ImageOps
from scipy.interpolate import make_interp_spline, PchipInterpolator
from scipy.ndimage import gaussian_filter
P=Path(__file__).resolve().parent
S=2; W=530;H=1120;pi=math.pi
rng=random.Random(891)
class Print:
 def __init__(self,w=W,h=H):self.w=w;self.h=h;self.im=Image.new('L',(w*S,h*S));self.d=ImageDraw.Draw(self.im)
 def line(self,p,w=1,ink=235):
  if len(p)>1:self.d.line([(round(x*S),round(y*S)) for x,y in p],width=max(1,round(w*S)),fill=round(ink),joint='curve')
 def poly(self,p,ink=235):
  if len(p)>2:self.d.polygon([(round(x*S),round(y*S)) for x,y in p],fill=round(ink))
 def ellipse(self,xy,ink=235,w=0):
  bb=tuple(round(q*S) for q in xy)
  if w:self.d.ellipse(bb,outline=int(ink),width=max(1,round(w*S)))
  else:self.d.ellipse(bb,fill=int(ink))
 def path(self,p,w=1,ink=235):self.line(spline(p),w,ink)
 def taper(self,p,thick=2,ink=235):
  ar=spline(p);normal=norm(ar);tt=np.linspace(0,1,len(ar));width=thick*np.sin(np.pi*(tt*.94+.03))**.63
  self.poly(np.concatenate([ar+normal*width[:,None],(ar-normal*width[:,None]*.32)[::-1]]),ink)
 def trans(self,w=None,h=None):
  im=Image.new('RGBA',self.im.size,(218,212,193));im.putalpha(self.im)
  return im.resize((w,h),Image.Resampling.LANCZOS) if w and h else im
def spline(p,n=110):
 p=np.array(p,dtype=float)
 if len(p)<3:return np.linspace(p[0],p[-1],n)
 t=np.linspace(0,1,len(p));return make_interp_spline(t,p,k=min(3,len(p)-1))(np.linspace(0,1,n))
def norm(ar):
 diff=np.gradient(ar,axis=0);v=np.sqrt((diff**2).sum(axis=1));return np.stack((-diff[:,1],diff[:,0]),axis=1)/np.maximum(.001,v[:,None])
def timber(b,a,end,width,seed=1):
 r=random.Random(seed);aa=np.array(a,float);ee=np.array(end,float); dr=ee-aa;le=np.linalg.norm(dr);v=dr/le;n=np.array([-v[1],v[0]])
 def pt(t,ss):return aa+t*dr+n*ss*width
 shell=[pt(0,-.94),pt(.77,-.87),pt(.91,-.69),pt(.87,-.32),pt(1,.04),pt(.93,.36),pt(.955,.54),pt(.80,.91),pt(0,1.1)]
 b.poly(shell,237)
 for i in range(11):
  s=-.75+i*.16; st=r.uniform(0,.16);e=r.uniform(.58,.93)
  b.path([pt(st,s),pt((st+e)*.45,s+r.uniform(-.10,.13)),pt(e,s*.93)],r.uniform(.8,2.4),0)
 for i in range(23):
  t=r.uniform(.04,.78);ss=r.uniform(-.7,.85);bb=pt(t,ss)
  b.line([bb,bb+v*r.uniform(3,8)+n*r.uniform(-1.4,1.4)],.6,r.choice([0,95,140]))
def rope(b,p,w=3,seed=1):
 ar=spline(p,165);nu=norm(ar);t=np.linspace(0,1,len(ar));b.line(ar,w*2.5,235)
 b.line(ar+nu*w*.62,w*.47,0)
 dist=np.concatenate(([0],np.cumsum(np.linalg.norm(np.diff(ar,axis=0),axis=1))))
 for e in np.arange(2,dist[-1]-3,w*2):
  k=int(np.searchsorted(dist,e));q=min(len(ar)-1,int(np.searchsorted(dist,e+w*1.05)));b.line([ar[k]-nu[k]*w*.9,ar[q]+nu[q]*w*.74],max(.65,w*.34),0)
def flame(b,x,y,h=44,wind=0):
 # Baseline is the kindling, tip leans the way a gust bends the flame.
 pts=[(0,0),(-.26,-.06),(-.33,-.28),(-.20,-.50),(-.21,-.68),(-.09,-.60),(.02,-.46),(.20,-.77),(.22,-1.03),(.38,-.76),(.34,-.55),(.26,-.43),(.43,-.51),(.36,-.24),(.23,-.07),(0,0)]
 Pts=[(x+u*h+wind*(-v),y+v*h) for u,v in pts];b.poly(spline(Pts,130),248)
 b.taper([(x,y-3),(x-.04*h,y-.22*h),(x+.10*h+wind*.45,y-.48*h),(x+.045*h+wind*.7,y-.65*h)],.068*h,0)
def hill(b,bx,by,amp,length=460,phase=0,rows=10):
 x=np.linspace(bx,bx+length,170);y=by+amp*(.47*np.sin((x-bx)/69+phase)+.31*np.sin((x-bx)/30+phase)+.11*np.sin((x-bx)/10))
 b.line(np.stack((x,y),axis=1),1.4,171)
 for j in range(rows):
  st=0
  while st<159:
   n=rng.randint(3,19);k=np.arange(st,min(st+n,len(x)))
   if len(k)>1:b.line(np.stack((x[k],y[k]+j*4+3+.9*np.sin(x[k]/11+j)),axis=1),max(.55,1.4-j*.06),rng.uniform(74,161))
   st+=n+rng.randint(3,12)
def pine(b,x,y,h):
 b.line([(x,y),(x+1,y-h)],max(.45,h*.04),164)
 for i in range(2,8):
  t=i/8;ww=h*t*.25; yy=y-h*(1-t*.89)
  b.poly([(x,yy-h*.23),(x-ww,yy+h*.06),(x-ww*.47,yy+h*.025),(x+ww*.46,yy+h*.018),(x+ww,yy+h*.05)],173)
def base_rib(b,points,widths,seed):
 # Sixteen to twenty chisel sweeps follow the curvature of each asymmetrically
 # fractured rib; the thick root has irregular lacunae, not a repeated wire outline.
 rr=random.Random(seed);ar=spline(points,300);nu=norm(ar);t=np.linspace(0,1,len(ar))
 wd=PchipInterpolator(np.linspace(0,1,len(widths)),widths)(t)
 drift=1+.035*np.sin(16*t+seed)+.017*np.sin(57*t-seed)
 l=ar+nu*(wd*drift)[:,None];r=ar-nu*(wd*(.78+.09*np.cos(8*t+seed)))[:,None]
 # A broken end has unequal layers and three sharp chips, never a pointed leaf.
 tip=ar[-1]; tang=ar[-1]-ar[-2]; tang=tang/np.linalg.norm(tang)
 spl=[l[-1],tip+nu[-1]*wd[-1]*.48-tang*wd[-1]*.5,tip+nu[-1]*wd[-1]*.18+tang*wd[-1]*.25,tip-nu[-1]*wd[-1]*.27-tang*wd[-1]*.52,r[-1]]
 b.poly([*l,*spl,*r[::-1]],237)
 # Ivory band gouged from the solid ink. Keep a broad charcoal face on the side.
 f1=.51+.08*np.sin(t*5.3+seed);f2=-.66+.07*np.cos(t*6)
 one=ar+nu*(wd*f1)[:,None];two=ar+nu*(wd*f2)[:,None]
 b.poly(np.concatenate((one[3:-2],two[3:-2][::-1])),0)
 # Long overlapping growth/hewing lines flow along the shaft.
 for j in range(15):
  v=-.61+j*.079;ix=rr.randint(5,74)
  while ix<291:
   end=min(296,ix+rr.randint(24,135));ids=np.arange(ix,end)
   local=v+.032*np.sin(t[ids]*14+j*.56)+.014*np.sin(t[ids]*41+seed)
   path=ar[ids]+nu[ids]*(wd[ids]*local)[:,None]
   b.line(path,rr.uniform(.55,1.6)*(1 if j%4 else 1.4),rr.randint(127,224))
   ix=end+rr.randint(11,56)
 # Near face: short curving hatch, densely packed at the root and cracks.
 for j in range(5,277,3):
  q=j/299; intensity=.16+.52*(1-q)**1.7
  if rr.random()>.75:continue
  w=wd[j]; side=rr.choice([-1,-1,1]);st=.56 if side==1 else -.65;depth=(.06+rr.random()*intensity)*-side
  k=min(298,j+rr.randint(3,11));z=ar[j]+nu[j]*w*st;zz=ar[k]+nu[k]*wd[k]*(st+depth)
  pp=(z+zz)/2+nu[j]*.04*w
  b.line(spline([z,pp,zz],12),rr.uniform(.6,1.8),rr.randint(120,240))
 # A forked dry fracture and fine bone pores, differently placed on each rib.
 for m in range(3):
  j=rr.randint(28,245); sign=rr.choice([-1,1]);v1=ar[j]+nu[j]*wd[j]*.6*sign
  v2=ar[j+5]+nu[j+5]*wd[j+5]*.18*sign;v3=ar[j+13]+nu[j+13]*wd[j+13]*.3*sign
  b.line([v1,v2,v3,ar[j+20]+nu[j+20]*wd[j+20]*.10*sign],rr.uniform(1.1,2.4),223)
  b.line([v2,ar[j-3]+nu[j-3]*wd[j-3]*.03*sign],.8,200)
 for m in range(30):
  j=rr.randint(3,104);p=ar[j]+nu[j]*wd[j]*rr.uniform(-.53,.38);rx=rr.uniform(.5,2.5)
  b.ellipse((p[0]-rx,p[1]-rx*.6,p[0]+rx,p[1]+rx*.6),rr.randrange(95,200))
def socket(b,x,y,sc,seed):
 # Ossified bony mass around the base, with compact cancellous cavities.
 rr=random.Random(seed)
 outline=[(-30,-9),(-32,-21),(-25,-32),(-17,-37),(-13,-34),(-3,-40),(7,-39),(14,-28),(23,-23),(30,-10),(29,0),(15,6),(0,5),(-11,9),(-25,4),(-30,-9)]
 pts=[(x+dx*sc,y+dy*sc) for dx,dy in outline];b.poly(spline(pts),220)
 for k in range(22):
  dx=rr.uniform(-26,22);dy=rr.uniform(-29,2)
  if dx*dx/750+(dy+14)**2/540>1:continue
  px=x+dx*sc;py=y+dy*sc;r1=rr.uniform(.8,3.9)*sc
  b.ellipse((px-r1,py-r1*.70,px+r1*1.34,py+r1*.71),0)
 for f in range(5):
  b.path([(x+(-27+f)*sc,y-3*sc),(x+(-23+f)*sc,y+(-19+f)*sc),(x+(-14+f)*sc,y+(-31+f)*sc),(x+(-10+f)*sc,y+(-32+f)*sc)],max(.45,sc*.77),0)
def groundrock(b,x,y,ww,hh,seed):
 r=random.Random(seed);pts=[(x-ww*.54,y),(x-ww*.46,y-hh*.45),(x-ww*.22,y-hh*.79),(x-ww*.12,y-hh),(x+ww*.13,y-hh*.91),(x+ww*.47,y-hh*.47),(x+ww*.56,y-hh*.12),(x+ww*.31,y+hh*.06),(x-ww*.16,y+hh*.07)]
 b.poly(pts,222);b.poly([(x-ww*.44,y-hh*.34),(x-ww*.16,y-hh*.75),(x+ww*.16,y-hh*.75),(x-ww*.05,y-hh*.44)],0)
 for j in range(9):
  a=(x+ww*r.uniform(-.27,.19),y-hh*r.uniform(.12,.48));b.line([a,(a[0]+ww*r.uniform(.04,.18),a[1]-hh*r.uniform(.03,.14))],.9,0)
def central():
 b=Print()
 # A far valley in the oval daylight between the bones.
 for k,(y,amp) in enumerate([(575,33),(626,29),(680,24),(850,37),(923,39),(1013,28)]):
  hill(b,22,y,amp,483,k*.91,6+(k>2)*3)
 for k in range(70):
  x=rng.uniform(61,461);yy=688+13*math.sin(x/50)+rng.uniform(-10,33);pine(b,x,yy,rng.uniform(8,28))
 # Small ruined watch station; pickets bend down toward the gate.
 for i in range(21):
  x=180+i*7.1;yy=766+6*math.sin(i*.43); timber(b,(x,yy),(x+rng.uniform(-3,2),yy-rng.uniform(20,36)),1.8,400+i)
 for p in [[(172,751),(209,749),(240,749)],[(260,749),(295,753),(330,747)]]:rope(b,p,1.2)
 timber(b,(201,753),(197,685),3.1,523);b.poly([(196,685),(217,689),(225,684),(216,700),(195,697)],195)
 b.poly([(231,723),(255,693),(287,725)],232);b.poly([(244,723),(255,703),(273,724)],0);b.line([(229,723),(287,725)],2,199)
 flame(b,253,753,22,2);b.line([(239,756),(263,755)],2.2,230)
 # The camp's sloping road winds out between the root bones.
 for off in [-1,1]:
  pts=[(251+off*4,770),(237+off*7,794),(283+off*10,829),(275+off*13,854),(223+off*15,891),(231+off*19,925),(285+off*32,963),(276+off*42,1010),(216+off*49,1067)]
  b.path(pts,2.4 if off<0 else 1.6,210)
 for j in range(57):
  yy=rng.uniform(784,1035);cx=254+28*math.sin((yy-807)/27)
  b.line([(cx+rng.uniform(-15,15),yy),(cx+rng.uniform(-15,15),yy+rng.uniform(1,5))],.8,118)
 # Inward-facing broken ribs make a double arcade. Rear ribs are successively smaller.
 for side in [-1,1]:
  variant=.82 if side>0 else 1
  for i in reversed(range(5)):
   g=i/4;rootx=46+126*g;rooty=1005-256*g
   # Front rib sweeps up and in like a cupped hand at the top of the plate.
   pts=[(rootx,rooty),(23+113*g,855-169*g),(18+97*g,603-61*g),(46+74*g,371+95*g),(113+52*g,213+181*g),(225-17*g,127+248*g)]
   pts=[(W-x+(4*math.sin(j+2*i) if j>1 else 0) if side>0 else x, y+(side>0)*(14*math.sin(j+i*1.3)+(-21+5*i))) for j,(x,y) in enumerate(pts)]
   w1=27-3.8*i
   widths=[w1*1.15,w1,w1*.73,w1*.64,w1*.59,w1*.31]
   base_rib(b,pts,widths,221+i+(side>0)*30)
 # Between neighboring roots the fallen king's broken sternum bridges the talus.
 for side in [-1,1]:
  for i in reversed(range(5)):
   g=i/4;x=46+126*g;y=1005-256*g
   if side>0:x=W-x; y+=14*math.sin(i*1.3)+(-21+5*i)
   socket(b,x,y+10,1.02-.12*i,129+i+int(side>0)*37)
   if i<4:
    nx=x+(1 if side<0 else -1)*31;ny=y-64
    for j in range(3):
     xx=(x*(3-j)+nx*j)/3;yy=(y*(3-j)+ny*j)/3
     b.taper([(xx-6,yy+7),(xx+2,yy-1),(xx+6,yy-14),(xx+10,yy-17)],2-j*.23,190)
 # Fine wind ribbons along the upper margins disappear behind the first bone.
 for side in [-1,1]:
  for i in range(13):
   u=.5+i*.8
   pp=[(25+u,149+i*7),(39+i*.6,121+i*7),(57+i,115+i*7),(80+i,126+i*4),(103+i,121+i*3),(130+i,100+i*3)]
   if side>0:pp=[(W-x,y-9) for x,y in pp]
   b.taper(pp,1.3 if i%4 else 2.2,140+i*5)
 # Foreground pebble shelves, cut root sockets and weathered wood.
 for i in range(28):
  x=rng.choice([rng.uniform(25,176),rng.uniform(353,501)]);y=rng.uniform(956,1074);ww=rng.uniform(9,43)
  groundrock(b,x,y,ww,ww*rng.uniform(.35,.65),i*3)
 for x,y,sgn in [(61,1016,1),(460,986,-1)]:
  for j in range(23):
   xx=x+rng.uniform(-30,27);yy=y+rng.uniform(-12,9);b.taper([(xx,yy),(xx+sgn*5,yy-9),(xx+sgn*rng.uniform(6,16),yy-rng.uniform(12,25))],1.2,199)
 # The two frame interruptions echo a split tablet, with gold on one shoulder only.
 for side in [-1,1]:
  px=13 if side<0 else 517
  for a,z in [(63,291),(341,667),(721,1028)]:b.path([(px,a),(px-1.8*side,(a+z)/2),(px,z)],1.75,192)
 b.line([(37,50),(187,50),(198,47),(375,48),(488,48)],2.5,195)
 b.line([(55,1078),(211,1080),(219,1076),(485,1075)],2.1,194)
 return b
def lantern(b,cx=262,y=385):
 # An arched carrying bail, riveted cap, angular iron cage and a burning wick.
 # Coordinates are different for the two pitched faces, as they would be from 3/4 view.
 b.path([(cx-60,y-118),(cx-72,y-197),(cx-57,y-244),(cx-20,y-265),(cx+16,y-263),(cx+49,y-230),(cx+55,y-192),(cx+50,y-121)],11,242)
 b.path([(cx-61,y-118),(cx-65,y-198),(cx-52,y-238),(cx-23,y-257),(cx+17,y-255),(cx+45,y-224),(cx+49,y-192),(cx+46,y-125)],2.3,0)
 for i in range(7):
  yy=y-190+i*8;b.line([(cx-70,yy),(cx-62,yy-3)],1.2,15)
 roof=[(cx-98,y-100),(cx-85,y-117),(cx-37,y-143),(cx-28,y-159),(cx-17,y-162),(cx-13,y-183),(cx+11,y-182),(cx+15,y-162),(cx+31,y-153),(cx+45,y-138),(cx+87,y-118),(cx+98,y-103),(cx+86,y-93),(cx+31,y-86),(cx-82,y-92)]
 b.poly(roof,243)
 for j in range(19):
  f=j/18;b.line([(cx-79+f*111,y-112),(cx-27+f*46,y-143)],1.05,0)
 b.path([(cx-89,y-102),(cx-20,y-102),(cx+25,y-93),(cx+87,y-104)],2,0)
 rails=[((cx-76,y-87),(cx-62,y+73),8),((cx+25,y-84),(cx+20,y+87),8.6),((cx+83,y-91),(cx+58,y+68),6.6)]
 for a,z,ww in rails:
  b.line([a,z],ww*2,242);b.line([(a[0]+ww*.34,a[1]+5),(z[0]+ww*.34,z[1]-3)],2.1,0)
 for p in [[(cx-70,y+68),(cx-43,y+27),(cx+14,y-47)],[(cx-65,y-72),(cx-30,y-13),(cx+20,y+68)],[(cx+27,y+58),(cx+51,y+6),(cx+72,y-49)]]:
  b.path(p,2.7,202)
 flame(b,cx-21,y+45,91,7)
 b.poly([(cx-41,y+47),(cx+2,y+48),(cx-5,y+58),(cx-32,y+58)],241)
 b.line([(cx-21,y+57),(cx-20,y+71)],4.5,215)
 for j in range(16):
  x=cx+31+j%5*6; yy=y-65+j//5*33; b.line([(x,yy),(x-3,yy+14)],.65,135)
 foot=[(cx-80,y+63),(cx-56,y+62),(cx+20,y+76),(cx+58,y+59),(cx+77,y+61),(cx+82,y+77),(cx+69,y+89),(cx+33,y+103),(cx-58,y+94),(cx-82,y+83)]
 b.poly(foot,248);b.path([(cx-71,y+76),(cx-25,y+83),(cx+26,y+89),(cx+71,y+75)],3.1,0)
 for i in range(17):
  dx=i*7; b.line([(cx-60+dx,y+82+.07*dx),(cx-58+dx,y+87+.06*dx)],1.2,0)
 for x,y1 in [(cx-70,y-100),(cx+29,y-98),(cx+75,y-104),(cx-64,y+77),(cx+29,y+88)]:
  b.ellipse((x-2.2,y1-2.2,x+2.2,y1+2.2),0)
def wall(b,x,y,sc=1):
 def pp(xy):return [(x+a*sc,y+v*sc) for a,v in xy]
 b.poly(pp([(-72,12),(-72,-37),(-62,-38),(-62,-27),(-53,-28),(-53,-43),(-40,-44),(-40,-28),(-30,-29),(-30,-35),(21,-42),(21,-67),(29,-68),(31,-57),(40,-57),(40,-73),(52,-74),(54,-60),(63,-60),(63,-77),(75,-78),(76,-13),(61,-7),(22,-1),(-71,16)]),229)
 for k in range(6):
  b.line(pp([(-68,-21+6*k),(25,-31+6*k),(69,-43+5*k)]),max(.6,.9*sc),0)
 for k in range(16):
  a=-67+k*8;b.line(pp([(a,-20+(k%3)*6),(a+1,-16+(k%3)*6)]),max(.6,sc),0)
def beaconpanel():
 b=Print();cx,cy=262,354
 # Dry stroked fan: each shard stops outside the glass; its taper and break vary.
 for k in range(84):
  th=k*2*pi/84+rng.uniform(-.022,.022);v=np.array([math.cos(th),math.sin(th)]);n=np.array([-v[1],v[0]])
  start=100+rng.uniform(0,18);dist=rng.uniform(140,232)*(1+(k%7==0)*.19)
  if v[1]<-.2:dist*=1.22
  # Avoid a circular medallion: chipped rays never join into a ring.
  org=np.array([cx,cy]);p=org+v*start;end=org+v*dist
  if k%3==0:b.poly([p-n*rng.uniform(1,2.7),p+v*(dist-start)*.56+n*.8,end,p+v*7+n*1.4],226)
  else:b.line([p,p+v*(dist-start)*.43+n*rng.uniform(-1.8,1.8),end],rng.uniform(.65,2.1),rng.randrange(140,228))
  if k%5==0:b.line([end+v*5,end+v*rng.uniform(9,17)],1.1,192)
 # Clear the inside of the cage for a legible wick.
 b.poly([(171,271),(248,217),(314,237),(365,271),(336,470),(270,500),(179,472)],0)
 lantern(b,264,380)
 # Road below: a recessed engraved route rising by switchbacks to the north wall.
 for i in range(4):hill(b,37,626+i*89,16+4*i,455,2.3+i,5)
 pts=[(143,1023),(227,971),(354,938),(388,894),(324,856),(167,838),(132,807),(186,783),(306,759),(345,726),(325,690)]
 ar=spline(pts,320); nu=norm(ar);wd=np.linspace(14,3.2,len(ar))
 # Break the causeway twice; three sections carry separate sentry braziers.
 for ia,iz in [(0,86),(99,193),(207,319)]:
  aa=ar[ia:iz]; nn=nu[ia:iz];ww=wd[ia:iz]
  b.poly(np.concatenate((aa+nn*ww[:,None],(aa-nn*ww[:,None]*.69)[::-1])),223)
  b.line(aa+nn*(ww*.37)[:,None],1.3,0)
  j=ia+4
  while j<iz-4:
   off=rng.uniform(-.44,.14);reach=rng.uniform(.12,.50)
   b.line([ar[j]+nu[j]*wd[j]*off,ar[j+1]+nu[j+1]*wd[j+1]*(off+reach)],.85,0)
   j+=rng.randint(3,8)
 wall(b,302,676,.91)
 for bx,by,ss in [(160,993,1),(351,914,.77),(162,826,.57)]:
  for j in [-1,1]:timber(b,(bx+j*6*ss,by),(bx+j*4*ss,by-28*ss),2.1*ss,12+j)
  b.poly([(bx-13*ss,by-34*ss),(bx+13*ss,by-34*ss),(bx+7*ss,by-26*ss),(bx-7*ss,by-26*ss)],236)
  if ss>.9:flame(b,bx,by-34*ss,15,1)
 # Directional hatching on the cliff below the last wall.
 for i in range(28):
  x=238+i*3.5;b.line([(x,692-(x-260)*.11),(x-8,702+rng.uniform(-7,6))],.8,149)
 return b
def windpanel():
 b=Print()
 # West Road gate, close enough to read split timber and an old round lashing.
 for i in range(9):hill(b,16,600+i*45,21+i*2,503,i*.77,6)
 for j,(a,e,wid) in enumerate([((22,1020),(91,343),34),((142,1082),(195,178),48),((329,1042),(344,256),37),((452,1014),(427,467),28)]):
  timber(b,a,e,wid,780+j)
  aa=np.array(a,float);dd=np.array(e,float)-aa
  for i in range(53):
   tt=rng.uniform(.01,.88);ss=rng.uniform(-.75,.67)*wid
   x,y=aa+dd*tt+np.array([ss,0]);b.taper([(x,y),(x+rng.uniform(-3,3),y-12),(x+rng.uniform(-4,4),y-rng.uniform(17,35))],rng.uniform(.6,1.5),rng.choice([0,0,116]))
 # Two plated poles lie on the diagonal, lashed to broken uprights.
 timber(b,(-38,958),(517,508),19,842)
 timber(b,(-42,842),(525,445),13,825)
 for i in range(4):
  rope(b,[(-7,650+i*10),(73,668+i*12),(165,663+i*11),(204,640+i*15),(217,618+i*13)],4.3,i)
 for i in range(3):
  rope(b,[(300,502+i*10),(315,520+i*13),(337,529+i*12),(360,532+i*13),(384,518+i*10)],4.0,i)
 # A half hitch with two irregular crossing bights. Its hanging tail is visibly frayed.
 rope(b,[(145,713),(179,685),(199,685),(211,707),(205,730),(183,745),(160,740),(149,719),(180,692),(207,676)],6)
 rope(b,[(204,719),(185,747),(204,774),(215,792),(211,828)],5)
 for i in range(8):
  b.path([(209+i*.8,821),(208+i*1.8,841),(202+i*3,851+rng.randrange(0,17))],1.3,210)
 # A torn patrol pennant with creases and nicks. Heavy shadows anchor the folds.
 pts=[(177,232),(220,219),(262,209),(291,186),(322,186),(350,166),(371,165),(357,183),(376,178),(394,169),(376,202),(390,196),(369,222),(337,229),(305,246),(278,248),(252,272),(215,268),(180,296)]
 b.poly(spline(pts,190),236)
 for j in range(16):
  a=180+rng.uniform(0,21);yy=243+j*2.55
  b.taper([(a,yy),(226,yy-8),(251,yy-16),(279,yy-32),(306+rng.uniform(-19,12),yy-36)],rng.uniform(.6,1.9),0)
 # Chips of bark and cold embers drifting up the left margin, against wind.
 for k in range(37):
  xx=rng.uniform(37,448);yy=rng.uniform(62,402);sz=rng.uniform(2,8)
  if xx<115 or xx>303:b.poly([(xx,yy),(xx+sz*.8,yy-sz*2.1),(xx+sz*1.3,yy-sz*2.6),(xx+sz*.6,yy-sz*.2)],rng.randrange(110,219))
 return b
def narrowband(width=120):
 b=Print(width,H)
 # Alternating flame-tipped stakes in a continuous, crossing watch-rope border.
 for x in [8,width-8]:
  b.line([(x,7),(x+1,460),(x-1,752),(x,1110)],1.7,208)
 for j in range(7):
  y=20+j*159;mid=width/2+(-1)**j*4
  timber(b,(mid+1,y+135),(mid-6,y+25),6.2,421+j)
  wall(b,mid-1,y+136,.32)
  for flip in [-1,1]:
   xx=mid+flip*31
   rope(b,[(xx,y+1),(xx+flip*3,y+23),(mid+flip*13,y+48),(mid-flip*8,y+64),(mid-flip*22,y+87),(mid-flip*24,y+109),(mid-flip*13,y+130),(mid+flip*19,y+153)],2.5)
  for i in range(4):
   a=y+49+i*5
   b.path([(mid-9,a),(mid-3,a+3),(mid+6,a+2),(mid+10,a-1)],1.5,85)
  flame(b,mid+1,y+31,24,2)
 return b
def finish(b,seed):
 # Tempered dry cuts taper against irregular paper. No external images take part.
 a=np.array(b.im,dtype='float32')/255;r=np.random.default_rng(seed)
 holes=r.normal(0,1,a.shape);fib=gaussian_filter(holes,(.67,1.75));cut=np.clip((fib-.47)*.72,0,.48)
 a=a*(1-cut)*(1-np.clip(holes-2.05,0,1)*.32)
 return Image.fromarray(np.uint8(np.clip(a*255,0,255)))
def build():
 books=[('ribs',central()),('lantern',beaconpanel()),('watch-post',windpanel()),('border',narrowband())]
 sheet=Image.new('RGB',(844,560),(31,28,23))
 for idx,(name,b) in enumerate(books):
  im=finish(b,idx+4);im.save(P/(name+'_ink.png'))
  sil=Image.new('RGBA',im.size,(218,211,189));sil.putalpha(im);sil.save(P/(name+'_print.png'))
  if idx<3:
   pv=Image.new('RGB',im.size,(217,203,173));pv.paste((36,30,24),mask=im);pv.thumbnail((253,529),Image.Resampling.LANCZOS)
   sheet.paste(pv,(15+idx*270,14))
 sheet.save(P/'original_plate_proof.jpg',quality=94)
if __name__=='__main__':build()

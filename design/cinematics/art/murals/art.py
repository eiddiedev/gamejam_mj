"""Extend the two original carved pages into two continuous panoramic inscriptions.
Only the two finished West Road ink masters are used. The wings are original
landscape engraving, designed and hatched at the final texture resolution.
"""
import numpy as np,math,random,sys
from pathlib import Path
from scipy.ndimage import gaussian_filter,distance_transform_edt
from PIL import Image, ImageDraw, ImageFilter
P=Path(__file__).resolve().parent;old=P.parent/'triptych';sys.path.insert(0,str(P))
import engrave as eg
W,H=1536,864;S=2; TAU=math.tau
def cubic(a,b,c,d,n=84):
 t=np.linspace(0,1,n)[:,None];return (1-t)**3*np.array(a)+3*(1-t)**2*t*np.array(b)+3*(1-t)*t**2*np.array(c)+t**3*np.array(d)
class Copper:
 def __init__(self):
  self.im=Image.new('L',(W*S,H*S));self.d=ImageDraw.Draw(self.im)
 def path(self,q,w=1,col=180):
  if len(q)>1:self.d.line([(int(x*S),int(y*S)) for x,y in q],width=max(1,round(w*S)),fill=round(col),joint='curve')
 def cut(self,q,w=1,col=196):
  p=np.array(q);dr=np.gradient(p,axis=0);nu=np.stack((-dr[:,1],dr[:,0]),axis=1)/np.maximum(.0001,np.linalg.norm(dr,axis=1)[:,None]);wd=w*np.sin(np.linspace(.02,.98,len(q))*math.pi)**.69
  self.poly(np.vstack((p+nu*wd[:,None],(p-nu*wd[:,None]*.27)[::-1])),col)
 def poly(self,q,col=160):
  self.d.polygon([(round(x*S),round(y*S)) for x,y in q],fill=round(col))
 def dot(self,x,y,r,col):self.d.ellipse((int((x-r)*S),int((y-r)*S),int((x+r)*S),int((y+r)*S)),fill=int(col))
def sigm(x):return np.clip(x,0,1)**2*(3-2*np.clip(x,0,1))
def faded(im,opacity):return Image.fromarray(np.uint8(np.asarray(im,dtype='f')*opacity).clip(0,255))
def merge(base,add):
 return Image.fromarray(np.maximum(np.asarray(base),np.asarray(add)).astype('uint8'))
def peaks(x,y,amps,ph):
 return y+amps*(.48*np.sin(x/141+ph)+.22*np.sin(x/62+ph*1.93)+.13*np.sin(x/30-ph*.65)+.105*np.cos(x/15-ph*1.5)+.05*np.cos(x/8-ph)+.025*np.sin(x/3.8+ph*1.9))
def ridge(b,base,amp,ph,depth,r,xmin=-12,xmax=W+12,shadow=1.):
 # The same massif has a toothy upward contour, tapped strata on its flanks,
 # descending shadow wedges, and an increasingly short cross-cut in the scree.
 xx=np.arange(xmin,xmax+1,1.5);crest=peaks(xx,base,amp,ph)
 b.cut(list(zip(xx,crest)),(1.01+depth*.22),118+depth*12)
 for layer in range(8+depth*2):
  xx=np.arange(xmin+r.uniform(0,14),xmax,2.);yy=peaks(xx,base,amp,ph)+3+layer*(1.9+.30*depth)+2.2*np.sin(xx/(17+layer)+ph+layer*.48)
  i=r.randrange(4,15)
  while i+3<len(xx):
   ln=r.randrange(4,19+depth*3);j=min(len(xx),i+ln);p=np.stack((xx[i:j],yy[i:j]),axis=1)
   if len(p)>2:b.cut(p,r.uniform(.43,1.05)*(1+depth*.05),r.randrange(75+depth*4,146+depth*8))
   i=j+r.randint(3,19)
 for item in range(int((xmax-xmin)/4)):
  x=r.uniform(xmin,xmax);hh=peaks(x,base,amp,ph);sl=(peaks(x+2,base,amp,ph)-hh)/2
  if sl>.04 and r.random()<.72:continue
  length=r.uniform(4.5,20+depth*9)*shadow;d=r.uniform(-.6,.25);start=r.uniform(3.5,18)
  b.cut(cubic((x,hh+start),(x-1.5,hh+start+length*.28),(x+d*length*.5,hh+start+length*.64),(x+d*length,hh+start+length),11),r.uniform(.38,.94)*(1+depth*.03),r.randrange(75,167+depth*7))
 for i in range(int((xmax-xmin)/37)):
  x=r.uniform(xmin,xmax);y=peaks(x,base,amp,ph)+r.uniform(15,34+depth*7);wid=r.uniform(4,19);hh=r.uniform(.9,3.9)
  b.poly([(x,y),(x+wid*.38,y-hh),(x+wid,y-hh*.3),(x+wid*.77,y+hh*.23),(x+wid*.22,y+hh*.39)],r.randrange(96,154))
def pine(b,x,y,h,w,r):
 b.path([(x-.34,y),(x+.50,y-h)],max(.4,h*.033),166)
 for k in range(2,9):
  t=k/9;wid=w*t**.83*(.80+.33*r.random());zr=y-h+h*t*.89
  b.poly([(x,zr-h*.20),(x-wid,zr+h*.053),(x-wid*.46,zr+h*.028),(x+wid*.23,zr+h*.033),(x+wid*.86,zr+h*.073)],round(130+60*t))
def groves(b,r,ranges,Hill,amp,ph,sz):
 for lo,hi in ranges:
  for i in range(int((hi-lo)/2.2)):
   x=r.uniform(lo,hi);z=peaks(x,Hill,amp,ph)+r.uniform(-8,15);h=sz*r.uniform(.39,1.32);pine(b,x,z,h,h*r.uniform(.111,.193),r)
def terrain_shards(b,r,xlo,xhi,bottom=850,count=90):
 for j in range(count):
  x=r.uniform(xlo,xhi);y=r.uniform(bottom-105,bottom+7);wid=r.uniform(4,41)*(1+(y-bottom+90)/110);hi=wid*r.uniform(.11,.38)
  xy=[(x-wid*.54,y),(x-wid*.31,y-hi*.56),(x-wid*.04,y-hi),(x+wid*.16,y-hi*.87),(x+wid*.41,y-hi*.43),(x+wid*.55,y-hi*.11),(x+wid*.24,y+hi*.05)]
  b.poly(xy,r.randrange(104,215));b.poly([(x-wid*.41,y-hi*.12),(x-wid*.036,y-hi*.83),(x+wid*.167,y-hi*.74),(x+wid*.05,y-hi*.42)],r.randrange(0,65))
  if wid>9:
   for n in range(4):
    ox=x+r.uniform(-.12,.24)*wid;oy=y-hi*r.uniform(.22,.50);b.path([(ox,oy),(ox+wid*.07,oy-hi*.07)],.47,38)
def roof(b,x,y,w,height=1,dirs=1):
 h=w*.39*height
 b.poly([(x-w*.6,y),(x-w*.12,y-h*1.04),(x+w*.07,y-h*1.28),(x+w*.65,y-h*.15),(x+w*.59,y+.04*h),(x+w*.2,y+h*.12)],190)
 b.poly([(x-w*.42,y-.04*h),(x-w*.08,y-h*.87),(x+w*.09,y-h*.93),(x+w*.4,y-h*.16)],27)
 for i in range(10):
  st=x-w*.14+i*w*.043;xx=st-w*.20
  b.path([(st,y-h*(.90-i*.059)),(xx,y-h*.08)],.55,202)
 b.poly([(x-w*.37,y+h*.019),(x+w*.40,y-h*.06),(x+w*.38,y+h*.50),(x-w*.34,y+h*.53)],148)
 b.poly([(x-w*.029,y+h*.51),(x-w*.02,y+h*.14),(x+w*.053,y+h*.105),(x+w*.064,y+h*.49)],29)
def parapet(b,points,r,thick=9,steps=46):
 p=eg.spline(points,steps*3);nu=eg.norm(p)
 b.poly(np.concatenate((p,(p+np.array([0,thick]))[::-1])),169)
 for j in range(1,len(p)-3,3):
  x,y=p[j];x1,y1=p[j+2];hh=thick*.50
  b.poly([(x,y+.4),(x,y-hh),(x1,y1-hh*.98),(x1,y1+.7)],207)
  if j%9:
   b.path([(x+1,y+thick*.36),(x1+1,y1+thick*.29)],.62,33)
 for j in range(0,len(p)-5,6):
  a0=p[j];a1=p[j+5];b.path([a0+[0,thick*.87],a1+[0,thick*.84]],.75,60)
def keep(b,x,y,w,r):
 # A folded hexagonal tower, with visibly different chisel patterns on the lit
 # and shaded faces. Its merlons diminish into the East wall.
 h=w*.83
 q=[(x-w*.37,y+h*.30),(x-w*.40,y-h*.55),(x-w*.31,y-h*.65),(x-w*.32,y-h*.85),(x-w*.18,y-h*.91),(x-w*.17,y-h*.72),(x-w*.036,y-h*.73),(x-w*.035,y-h*.96),(x+w*.100,y-h*1.01),(x+w*.11,y-h*.78),(x+w*.25,y-h*.77),(x+w*.24,y-h*.99),(x+w*.38,y-h*.93),(x+w*.365,y-h*.70),(x+w*.48,y-h*.59),(x+w*.39,y+h*.19)]
 b.poly(q,209);b.poly([(x-w*.333,y-h*.58),(x+w*.117,y-h*.66),(x+w*.137,y+h*.16),(x-w*.27,y+h*.25)],62)
 for j in range(9):
  yy=y-h*.54+j*h*.091;b.path([(x-w*.31,yy),(x+w*.13,yy-h*.057),(x+w*.415,yy-h*.034)],r.uniform(.65,1.5),r.randrange(42,143))
  for i in range(5):
   xx=x+w*(-.27+i*.13+(j%2)*.049);b.path([(xx,yy-1),(xx+1,yy+h*.045)],.7,170)
 b.poly([(x-w*.104,y+h*.19),(x-w*.11,y-h*.062),(x-.028*w,y-h*.180),(x+w*.041,y-h*.06),(x+w*.04,y+h*.19)],217)
 for j in range(4):b.path([(x+w*(-.30+j*.16),y-h*.40),(x+w*(-.30+j*.16),y-h*.26)],1.8,217)
def pathway(b,points,wstart,wend,r):
 p=eg.spline(points,270);n=eg.norm(p);ws=np.linspace(wstart,wend,len(p))
 b.path(p+n*ws[:,None],1.3,177);b.path(p-n*ws[:,None]*.68,2.1,205)
 for j in range(2,265,2):
  where=r.uniform(-.58,.79);a=p[j]+n[j]*ws[j]*where;tz=r.uniform(.04,.39)
  q=p[j+1]+n[j+1]*ws[j+1]*(where+tz);b.path([a,q],r.uniform(.4,.94),r.randrange(62,177))
def currents(b,r,side,base,ns,nlen):
 for i in range(ns):
  x0=(32 if side<0 else W-32);dd=i*2.71;dy=base+i*3.8
  p=cubic((x0,dy),(x0-side*nlen*.28,dy-34-dd*.34),(x0-side*nlen*.56,dy-38-dd),(x0-side*nlen*.80,dy-10-dd*.56))
  q=cubic(p[-1],(x0-side*nlen*.93,dy-dd*.42),(x0-side*nlen*1.04,dy-24-dd*.1),(x0-side*nlen*1.10,dy-57))
  b.cut(np.concatenate((p,q)),.53+(i%6==0)*.64,r.randrange(72,141))
def original(name,sz):
 im=Image.open(old/(name+'_ink.png')).convert('L');a=np.array(im)
 if name=='ribs':
  # The original hand-cut upper and lower page rules are moved to the perimeter;
  # its two archways, settlement and road retain their original linework.
  HH,WW=a.shape;y,x=np.mgrid[:HH,:WW]
  rules=((x<38)|(x>WW-38)) | ((y>82)&(y<111)) | ((y>2142)&(y<2169))
  a[rules]=0
  im=Image.fromarray(a)
 return im.resize((sz[0]*S,sz[1]*S),Image.Resampling.LANCZOS)
def ink_layer(base,im,x,y,opacity=1):
 paste=Image.new('L',base.size);paste.paste(im,(round(x*S),round(y*S)))
 return merge(base,faded(paste,opacity))
def make(key):
 rng=random.Random(530 if key=='A' else 710);bk=Copper();fg=Copper()
 Y,X=np.mgrid[:H*S,:W*S].astype('f');X/=S;Y/=S
 if key=='A':
  # Four distinct depths of ridges surround the original rib arcade.
  for y,am,ph,dep in [(355,85,2.1,1),(405,98,.64,2),(482,81,1.8,4),(576,97,3.15,5),(671,68,2.42,5),(773,50,4.50,6)]:
   ridge(bk,y,am,ph,dep,rng)
  groves(bk,rng,[(42,200),(242,465),(1080,1288),(1310,1495)],522,78,1.65,31)
  groves(bk,rng,[(66,226),(313,493),(963,1080),(1208,1420)],650,68,2.42,36)
  terrain_shards(bk,rng,30,550,827,130);terrain_shards(bk,rng,1013,1509,827,130)
  # Two hillside encampments are small relative to the giant's bones.
  for j,(xx,yy,wd) in enumerate([(273,585,41),(302,581,27),(329,588,32),(353,580,27),(1232,572,39),(1258,567,28),(1287,576,26)]):
   roof(bk,xx,yy,wd)
  pathway(bk,[(43,799),(165,743),(301,716),(386,674),(302,655),(253,629),(305,604)],17,2.1,rng)
  pathway(bk,[(1455,785),(1332,692),(1230,665),(1127,634),(1241,592)],13,1.9,rng)
  currents(bk,rng,-1,170,12,290);currents(bk,rng,1,193,14,269)
  # The master sits within the panoramic picture: distant wings ease into its
  # original horizon; no vertical page frames or duplicated panels are present.
  sx,sy=468,-2;sw,sh=600,864; heroine=original('ribs',(sw,sh))
  horizontal=sigm(abs(X-(sx+sw*.50))/(sw*.52));bottom=sigm((Y-753)/107)
  terrainmask=np.minimum(1,.015+.98*horizontal+.34*bottom)
  base=faded(bk.im,terrainmask)
  base=ink_layer(base,heroine,sx,sy)
  for side in [-1,1]:
   xx=230 if side<0 else 1285
   for k in range(9):
    p=cubic((xx+side*3,303+k*3.1),(xx-side*48,264+k*2.2),(xx-side*89,281+k*1.8),(xx-side*142,254+k*1.1))
    fg.cut(p,.49 if k%4 else .91,106+k*2)
 else:
  # The original beacon and switchback are preserved to the west. In the east a
  # cliff, an accessible road and a continuous fortification now carry the eye.
  for y,am,ph,dep in [(308,83,.51,1),(382,112,1.8,2),(449,82,.47,3),(539,76,2.65,4),(644,69,1.94,5),(760,71,.78,6)]:
   ridge(bk,y,am,ph,dep,rng)
  groves(bk,rng,[(18,209),(770,951),(1022,1204),(1320,1508)],502,63,1.9,26)
  groves(bk,rng,[(37,180),(778,887),(955,1070),(1307,1478)],651,69,1.94,31)
  terrain_shards(bk,rng,30,265,842,80);terrain_shards(bk,rng,785,1500,845,180)
  currents(bk,rng,-1,170,19,225);currents(bk,rng,1,160,21,277)
  # A terraced, multiply cut escarpment gives the gate a physical drop.
  peak=np.array([(895,493),(956,437),(1033,421),(1088,353),(1162,336),(1228,343),(1304,349),(1382,329),(1460,347)])
  pp=eg.spline(peak,246);fg.path(pp,2.1,197)
  for j in range(1,len(pp)-2,2):
   x,y=pp[j];ln=rng.uniform(9,62)*(1+(x>1070)*.47)
   fg.cut(cubic((x,y+3),(x-1,y+ln*.19),(x-4+rng.uniform(-3,2),y+ln*.62),(x-8+rng.uniform(-7,3),y+ln),17),rng.uniform(.50,1.29),rng.randrange(114,204))
  # Original small gate at the close end of the mapped road; connect to the long
  # distant wall beyond the ridge. It and all structures are engraving only.
  parapet(fg,[(791,458),(861,447),(922,427),(986,421),(1056,385),(1125,362),(1174,355)],rng,9,65)
  parapet(fg,[(1172,354),(1234,359),(1298,346),(1352,338),(1406,320),(1461,332)],rng,10,48)
  for p in [(907,430,18),(1018,408,21),(1100,369,23),(1193,352,43),(1271,349,23),(1382,328,20)]:keep(fg,*p,rng)
  keep(fg,1178,338,53,rng)
  # The faint answering star is itself an array of knife strokes in the same
  # mineral colour, with no light bulb and no physical emissive material.
  cx,cy=1178,284
  for i in range(37):
   ang=-math.pi+rng.uniform(-.023,.023)+i*math.pi/36
   unit=np.array([math.cos(ang),math.sin(ang)]);sta=rng.uniform(5.5,11);end=rng.uniform(17,57)*(1+.42*(i%5==0))
   a=np.array([cx,cy])+unit*sta;z=np.array([cx,cy])+unit*end
   fg.cut(np.linspace(a,z,13),rng.uniform(.64,1.45),rng.randrange(133,226))
  for i in range(7):
   q=math.tau*i/7
   fg.path([(cx+math.cos(q)*2,cy+math.sin(q)*2),(cx+math.cos(q)*6,cy+math.sin(q)*6)],1.1,206)
  pathway(fg,[(889,833),(1045,779),(1009,704),(902,673),(970,626),(1165,612),(1228,557),(1127,523),(1055,492),(1110,438),(1177,381)],16,2.3,rng)
  for j,(xx,yy) in enumerate([(943,681),(1062,491),(1145,430)]):
   roof(fg,xx,yy,20-4*j)
  sx,sy=253,-4;sw,sh=575,851;heroine=original('lantern',(sw,sh))
  # The old isolated battlement is replaced by the road's same chisel stroke.
  # The path now goes all the way from the old lantern road into the sole North Wall.
  gate_removed=np.array(heroine)
  gate_removed[(448-sy)*S:(522-sy)*S,(505-sx)*S:(666-sx)*S]=0
  heroine=Image.fromarray(gate_removed)
  route=[(602,521),(624,508),(662,499),(701,489),(747,481),(791,482),(840,497),(902,511),(968,507),(1012,493),(1055,492)]
  pathway(fg,route,2.45,1.85,rng)
  for k in range(15):
   q=cubic((493,505+k*2.3),(528,495+k*2.1),(566,484+k*2.4),(604,480+k*1.9))
   fg.cut(q,rng.uniform(.46,.88),rng.randrange(79,147))
  horizontal=sigm(abs(X-(sx+sw*.5))/(sw*.62))
  mask=np.minimum(1,.023+.90*horizontal+.14*sigm((Y-742)/103))
  base=faded(bk.im,mask);base=ink_layer(base,heroine,sx,sy)
 base=merge(base,fg.im)
 # Discontinuous edging from the old plate, now moved to the panorama's exterior.
 edge=Copper()
 for end in [1,-1]:
  x=43 if end==1 else W-44
  edge.path([(x,65),(x+end,241),(x,362)],1.65,161)
  edge.path([(x,539),(x-end*1.1,664),(x,788)],1.65,168)
 for j,(start,en) in enumerate([(80,490),(507,878),(923,1447)]):
  edge.path([(start,44),(en-4,44.8),(en,43.7)],1.12,139)
  edge.path([(start,821),(en-8,820.2),(en,821.8)],1.16,148)
 base=merge(base,edge.im);base.save(P/(key+'_ink.png'))
 # Display the whole planar design as a proof before rendering the real stone.
 paper=Image.new('RGB',base.size,(205,190,161));paper.paste((40,34,27),(0,0),base);paper.thumbnail((1100,690),Image.Resampling.LANCZOS);paper.save(P/(key+'_art.jpg'),quality=94)
if __name__=='__main__':
 for k in 'AB':make(k)

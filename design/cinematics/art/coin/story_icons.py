"""Original west-road lamp and northern watchtower engraving for the two coin dies."""
from PIL import Image, ImageDraw
import math, random
import numpy as np
from scipy.interpolate import make_interp_spline
S=1500; random.seed(66)
def img():return Image.new('L',(S,S))
def pt(x,y):return (round((1+x)*S/2),round((1-y)*S/2))
def poly(d,vs,c):d.polygon([pt(*v) for v in vs],fill=c)
def line(d,vs,w=4,c=225):d.line([pt(*v) for v in vs],width=w,fill=c,joint='curve')
def curve(d,vs,w=4,c=225):
 a=np.array(vs);n=len(a);t=np.arange(n);sample=make_interp_spline(t,a,k=min(n-1,3))(np.linspace(0,n-1,13*(n-1)));line(d,sample,w,c)
def curvedpoly(d,vs,c):poly(d,make_interp_spline(np.arange(len(vs)),np.asarray(vs),k=2)(np.linspace(0,len(vs)-1,90)),c)
def oval(d,l,b,r,t,fill=None,out=None,w=4):
 d.ellipse([pt(l,t),pt(r,b)],fill=fill,outline=out,width=w)
def rect(d,x0,y0,x1,y1,c):poly(d,[(x0,y0),(x1,y0),(x1,y1),(x0,y1)],c)
def medallion(d):
 # Broken giant ribs, pointed stakes and castellations turn separately around each die.
 for k in range(72):
  a=k*2*math.pi/72;rad=.777
  def v(x,y):return (math.cos(a)*(rad+y)-math.sin(a)*x,math.sin(a)*(rad+y)+math.cos(a)*x)
  typ=k%3
  if typ==0: # crescent shard of a split rib
   poly(d,[v(-.022,-.010),v(-.013,.006),v(.005,.016),v(.019,.013),v(.005,.010),v(-.007,.000),v(-.014,-.014)],145)
  elif typ==1:poly(d,[v(-.006,-.014),v(.006,-.015),v(.006,.006),v(0,.018),v(-.006,.006)],157)
  else:poly(d,[v(-.018,-.007),v(-.018,.012),v(-.008,.012),v(-.008,.003),v(.006,.003),v(.006,.012),v(.018,.012),v(.018,-.007)],147)
def light():
 im=img();d=ImageDraw.Draw(im);lc=(.135,-.092)
 # Emission shown as individually cut strokes, longer toward open air.
 for i in range(50):
  ang=i*math.tau/50+random.uniform(-.025,.025)
  ln=random.uniform(.38,.60);end=np.array(lc)+np.array([math.cos(ang),math.sin(ang)])*ln
  if np.linalg.norm(end)>.70:continue
  R=random.uniform(.27,.38);start=np.array(lc)+np.array([math.cos(ang),math.sin(ang)])*R
  perp=np.array([-math.sin(ang),math.cos(ang)])*random.uniform(.0025,.0055)
  poly(d,[start+perp,end,start-perp],random.randint(80,160))
 # The split west-road post with fractured top and hand-cut grain.
 poly(d,[(-.426,-.47),(-.399,-.25),(-.383,.405),(-.42,.476),(-.373,.463),(-.376,.577),(-.337,.517),(-.327,.615),(-.302,.491),(-.278,.529),(-.272,.405),(-.282,.10),(-.307,-.272),(-.277,-.495)],183)
 poly(d,[(-.37,-.475),(-.352,-.213),(-.326,.304),(-.338,.491),(-.303,.470),(-.282,.507),(-.293,.18),(-.317,-.173),(-.310,-.49)],109)
 for j in range(5):
  x=-.399+j*.022
  curve(d,[(x,-.441),(x+.007,-.204),(x+.029,.047),(x+.022,.250),(x+.019,.411)],random.choice([2,3,4]),40 if j%2 else 218)
 curve(d,[(-.371,-.10),(-.362,-.07),(-.353,-.045),(-.352,-.092),(-.363,-.131),(-.374,-.138),(-.371,-.10)],3,62)
 # Two worked iron brackets on the splintered post and a wooden cross-arm.
 poly(d,[(-.406,.414),(-.356,.454),(.203,.453),(.231,.428),(.195,.394),(-.311,.381),(-.374,.357)],212)
 poly(d,[(-.393,.379),(.20,.413),(.196,.391),(-.386,.348)],88)
 poly(d,[(-.315,.184),(-.298,.216),(-.082,.389),(-.047,.393),(-.090,.345),(-.296,.156)],177)
 for j in range(2):line(d,[(-.388,.392+j*.022),(.169,.423+j*.010)],3,57)
 for x,y in [(-.346,.395),(-.307,.194),(-.065,.373)]:oval(d,x-.014,y-.014,x+.014,y+.014,48,210,3)
 # Forged hook and a pierced dome-shaped lantern roof.
 curve(d,[(.135,.424),(.135,.39),(.15,.377),(.165,.384)],7,230)
 curve(d,[(.125,.264),(.081,.304),(.085,.353),(.125,.38),(.167,.374),(.189,.342),(.170,.287),(.153,.263)],8,230)
 line(d,[(.115,.254),(.151,.255)],12,212)
 poly(d,[(-.086,.111),(-.059,.139),(.003,.161),(.034,.205),(.078,.219),(.099,.259),(.151,.265),(.167,.219),(.21,.197),(.250,.137),(.31,.122),(.345,.092),(.313,.071),(-.084,.085)],218)
 poly(d,[(-.066,.105),(.11,.125),(.286,.103),(.324,.088),(.297,.065),(.114,.080),(-.082,.079)],111)
 poly(d,[(.124,.249),(.157,.239),(.164,.210),(.208,.184),(.25,.128),(.17,.137)],133)
 for x,y,rx in [(-.015,.14,.013),(.045,.166,.013),(.091,.183,.013),(.192,.160,.014),(.214,.141,.012)]:oval(d,x-rx,y-.009,x+rx,y+.008,34)
 # Three-dimensional impression of faceted iron rails around the panes.
 poly(d,[(-.072,.074),(.114,.071),(.301,.065),(.283,-.291),(.107,-.335),(-.054,-.290)],38)
 poly(d,[(-.049,.044),(.098,.048),(.094,-.297),(-.041,-.270)],74)
 poly(d,[(.122,.047),(.276,.04),(.258,-.265),(.120,-.301)],96)
 for x,y,x2,y2 in [(-.064,.077,-.045,-.284),(.112,.072,.107,-.321),(.293,.066,.269,-.281)]:
  line(d,[(x,y),(x2,y2)],12,239);line(d,[(x+.007,y-.002),(x2+.007,y2)],3,118)
 # A single recognizable wick with two windward tongues; pane reflection is engraved as hatching.
 curvedpoly(d,[(.093,-.228),(.067,-.19),(.078,-.141),(.104,-.100),(.111,-.033),(.142,-.087),(.151,-.127),(.164,-.104),(.174,-.153),(.155,-.211),(.123,-.226),(.093,-.228)],245)
 curvedpoly(d,[(.104,-.215),(.098,-.176),(.126,-.121),(.132,-.165),(.147,-.184),(.125,-.215),(.104,-.215)],112)
 for j in range(4):
  x=-.034+j*.024;line(d,[(x,-.224),(x+.039,-.168)],2,140)
  x=.177+j*.023;line(d,[(x,-.065),(x+.012,-.027)],2,144)
 poly(d,[(-.073,-.279),(.103,-.319),(.275,-.274),(.31,-.287),(.305,-.319),(.101,-.368),(-.08,-.320)],220)
 line(d,[(-.067,-.306),(.103,-.346),(.293,-.298)],3,72)
 # A few torn stalks and shale chips hold the stake against a diagonal valley floor.
 for j in range(8):
  x=-.46+j*.039
  line(d,[(x,-.462-j*.004),(x-.024,-.403+random.uniform(-.03,.03))],3,127)
 for vs in [[(-.56,-.408),(-.422,-.457),(-.218,-.469),(-.127,-.46)],[(-.47,-.493),(-.32,-.512),(-.175,-.493)],[(-.379,-.543),(-.141,-.525),(.051,-.548),(.176,-.536)]]:
  curve(d,vs,4,157)
 medallion(d);return im
def wall():
 im=img();d=ImageDraw.Draw(im)
 # Layered snow shoulders enclosing the northern mountain pass.
 for points,value in [([(-.68,.132),(-.56,.234),(-.46,.175),(-.316,.359),(-.259,.288),(-.101,.481),(-.040,.402),(.046,.565),(.118,.470),(.211,.551),(.341,.334),(.407,.397),(.59,.151),(.654,.098)],88),
 ([(-.675,.058),(-.541,.171),(-.451,.124),(-.336,.229),(-.198,.146),(-.102,.224),(.030,.395),(.076,.310),(.137,.352),(.335,.130),(.44,.194),(.611,.048)],127)]:
  line(d,points,5,value)
  for a,b in zip(points,points[1:]):
   x,y=b
   if b[1]>a[1]:
    line(d,[(x,y),(x-.022,y-.055),(x-.058,y-.089)],3,value)
    line(d,[(x+.005,y-.009),(x+.026,y-.076)],2,value)
 # Two legs of the rampart create a recessed mountain gate on the right.
 def ramp(x1,base1,x2,base2,h0,h1,count):
  poly(d,[(x1,base1),(x2,base2),(x2,base2+h1),(x1,base1+h0)],140)
  for i in range(count):
   u=i/count;v=(i+.54)/count;x=x1+(x2-x1)*u;xp=x1+(x2-x1)*v
   top=base1+(base2-base1)*u+h0+(h1-h0)*u;t2=base1+(base2-base1)*v+h0+(h1-h0)*v
   poly(d,[(x,top-.006),(x,top+.04),(xp,t2+.04),(xp,t2-.005)],203)
   if i%2==0:line(d,[(x+.006,top-.017),(x+.008,top-.067)],2,52)
  for j in range(1,5):
   u=j/5;line(d,[(x1,base1+h0*u),(x2,base2+h1*u)],3,69)
  for j in range(4):
   for i in range(count):
    u=(i+.3+.37*(j%2))/count
    if u>1:continue
    x=x1+(x2-x1)*u;b=base1+(base2-base1)*u;h=h0+(h1-h0)*u;line(d,[(x,b+h*(j+.05)/5),(x-.004,b+h*(j+.96)/5)],2,66)
  line(d,[(x1,base1+h0-.014),(x2,base2+h1-.014)],5,211)
 ramp(-.608,-.291,-.145,-.207,.308,.409,7)
 ramp(.122,-.206,.637,-.106,.344,.167,8)
 # Main blockhouse, projecting battlements and a braced portcullis.
 poly(d,[(-.204,-.296),(-.187,.225),(-.244,.257),(-.243,.364),(-.172,.370),(-.173,.320),(-.115,.316),(-.113,.383),(-.034,.382),(-.031,.318),(.026,.322),(.03,.380),(.107,.375),(.105,.317),(.155,.313),(.158,.355),(.213,.349),(.211,.254),(.160,.225),(.169,-.238),(.081,-.283)],218)
 poly(d,[(.074,-.273),(.069,.235),(.109,.246),(.152,.253),(.152,.237),(.157,-.24)],133)
 line(d,[(-.23,.256),(.072,.237),(.207,.258)],8,95)
 for j in range(6):
  y=-.249+j*.078;line(d,[(-.184,y),(.059,y-.01)],3,135);x=-.14+.08*(j%2);line(d,[(x,y+.007),(x,y+.067)],3,111)
 # Recessed arched gate and old iron grating.
 arch=[(-.130,-.281),(-.125,-.139),(-.111,-.092),(-.081,-.065),(-.043,-.053),(-.004,-.071),(.021,-.112),(.027,-.260)]
 poly(d,arch,35);curve(d,arch,7,239)
 for x in [-.101,-.066,-.032,.001]:line(d,[(x,-.244),(x,-.105 if x in [-.101,.001] else -.082)],4,119)
 line(d,[(-.116,-.166),(.016,-.17)],3,144)
 for x in [-.12,-.015]:poly(d,[(x,.074),(x+.004,.145),(x+.018,.146),(x+.015,.075)],47)
 # Real northern signal brazier on the tower and a torn flag leaning under northern wind.
 poly(d,[(-.129,.385),(-.018,.389),(-.039,.362),(-.101,.362)],239)
 curvedpoly(d,[(-.096,.389),(-.110,.437),(-.081,.464),(-.068,.517),(-.044,.456),(-.030,.475),(-.024,.433),(-.055,.391),(-.096,.389)],229)
 line(d,[(.095,.363),(.098,.562)],7,189)
 poly(d,[(.101,.55),(.235,.523),(.193,.505),(.223,.479),(.100,.506)],172)
 # Foreground snowbank, flints and steps up to the portcullis.
 for vs in [[(-.589,-.302),(-.372,-.341),(-.176,-.318),(-.101,-.302)],[(-.053,-.292),(-.158,-.341),(-.175,-.380),(-.281,-.401)],[(-.014,-.302),(.036,-.345),(-.046,-.42),(-.208,-.48)],[(.152,-.273),(.292,-.283),(.458,-.221),(.551,-.217)]]:
  curve(d,vs,4,171)
 for j in range(6):
  x=-.08-j*.016;y=-.326-j*.022;line(d,[(x-.028,y),(x+.052+j*.009,y+.003)],3,124)
 medallion(d);return im

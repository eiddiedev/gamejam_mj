"""Build full-resolution mint die relief fields from the original hand-cut emblems."""
import numpy as np,math
from PIL import Image,ImageFilter,ImageDraw
from scipy.ndimage import gaussian_filter,distance_transform_edt
from pathlib import Path
from story_icons import light,wall
P=Path(__file__).parent
S=1500
yt,xt=np.mgrid[-1:1:complex(S),-1:1:complex(S)].astype('f');rr=np.hypot(xt,yt);a=np.arctan2(-yt,xt)
rng=np.random.default_rng(25)
def noise(n):
 return np.asarray(Image.fromarray(rng.integers(0,255,(n,n),dtype='uint8')).resize((S,S),Image.Resampling.BICUBIC),dtype='f')/255
for side in ['obverse','reverse']:
 pic=light() if side=='obverse' else wall()
 pic.resize((590,590),Image.Resampling.LANCZOS).save(P/f'{side}_design.png')
 mark=np.asarray(pic,dtype='f')/255
 # Die facets have rounded transitions, broken in the pitted areas of the blank.
 weather=noise(41);tools=noise(158);mineral=noise(349);microgrit=noise(780)
 dt=distance_transform_edt(mark>.34)
 flank=1-np.exp(-dt/2.65)
 embossed=.83*gaussian_filter(mark,1.2)+.17*gaussian_filter(flank,.9)
 age=np.clip(.58+.35*tools+.25*weather-.1*mineral,.46,1.)
 stipple=np.clip((tools*.34+mineral*.47+microgrit*.19-.58)/.30,0,1)**1.7
 base=.55*noise(9)+.3*weather+.15*tools
 # Hammer dimples are irregular ellipses, crossed with finer gouges.
 dents=np.zeros_like(rr)
 for j in range(42):
  cx,cy=rng.uniform(-1,1,2);rx=rng.uniform(.025,.118);ry=rx*rng.uniform(.35,1.5)
  dents-=np.exp(-((xt-cx)/rx)**2-((yt-cy)/ry)**2)*rng.uniform(.0008,.0035)
 scratchIm=Image.new('L',(S,S));sd=ImageDraw.Draw(scratchIm)
 for j in range(280):
  x,y=rng.integers(0,S,2);l=rng.uniform(9,115);theta=rng.normal(-.4,.37) if j%3 else rng.uniform(0,np.pi);w=rng.choice([1,1,1,2,3]);end=[x+l*np.cos(theta),y+l*np.sin(theta)]
  sd.line([(x,y),(round(x+l*.52*np.cos(theta)),round(y+l*.52*np.sin(theta)+rng.normal(0,1.0))),tuple(end)],fill=int(rng.integers(85,240)),width=int(w))
 scratches=gaussian_filter(np.asarray(scratchIm,dtype='f')/255,.51)
 z=(base-.5)*.014 +dents-.0015*scratches-.0018*stipple
 z+=embossed*.028*age
 # Small die scratches outline the two areas of the flan; circular borders are actual geometry too.
 ringoff=.0012*np.sin(6*a+.3)+.0008*np.sin(13*a)
 rad=rr+ringoff
 z+=.0035*np.exp(-((rad-.969)/.012)**2)+.0037*np.exp(-((rad-.756)/.0069)**2)
 z-=.0018*np.exp(-((rad-.737)/.0058)**2)
 z+=.0015*mark
 baseL=59+61*base+9.5*tools+9*mineral+5*microgrit
 # Old silver, black in pits, highlights on the burnished crests.
 edge=np.maximum(0,gaussian_filter(mark,4.)-mark)
 luma=baseL+embossed*(29+38*age)-42*edge-9*stipple-7*scratches
 rgb=np.stack((luma*1.015,luma*1.004,luma*.982),axis=-1)
 Image.fromarray(np.uint8(np.clip(rgb,0,255))).save(P/f'{side}_metal.jpg',quality=97)
 mic=(microgrit-.5)*.32+(mineral-.5)*.23-.23*stipple-.31*scratches+embossed*.11
 Image.fromarray(np.uint8(np.clip(.5+mic,0,1)*255)).save(P/f'{side}_micro.jpg',quality=96)
 np.save(P/f'{side}_die.npy',z.astype('float32'))

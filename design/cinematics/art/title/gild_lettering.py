from pathlib import Path
import numpy as np
import cv2
D=Path(__file__).resolve().parent
W,H=1920,1200
rng=np.random.default_rng(8289)
def texture(h,w):
 return cv2.resize(rng.standard_normal((h,w),dtype='float32'),(W,H),interpolation=cv2.INTER_CUBIC)
def blurred(a,radius):
 # Large optical halos may be filtered on a smaller lattice; only their low frequencies survive.
 factor=1 if radius<10 else (3 if radius<36 else 6)
 if factor==1:return cv2.GaussianBlur(a,(0,0),radius)
 sm=cv2.resize(a,(W//factor,H//factor),interpolation=cv2.INTER_AREA)
 return cv2.resize(cv2.GaussianBlur(sm,(0,0),radius/factor),(W,H),interpolation=cv2.INTER_CUBIC)
def alpha_blend(dst,ink,mask):
 a=mask[...,None]
 return dst*(1-a)+ink*a
def letters():
 word=cv2.imread(str(D/'center_word.png'),cv2.IMREAD_UNCHANGED)
 logo=word[:,:,3].astype('float32')/255.
 logo[965:]=0.
 # Keep the bespoke interlocking outline even along the thin crossbars.
 smooth_alpha=np.clip(logo*1.12,0.,1.)
 h=(smooth_alpha>.45).astype('uint8')
 dist=cv2.distanceTransform(h,cv2.DIST_L2,5)
 outside=cv2.distanceTransform(1-h,cv2.DIST_L2,5)
 coarse=texture(110,170);small=texture(334,467);coarse_ink=texture(440,703)
 fine=rng.standard_normal((H,W),dtype='float32')
 variation=.94+.055*texture(20,34)+.035*coarse
 # The grain remains fixed in the ink while the scanned background's grain advances.
 fiss=np.clip((small-1.02)*.12,0,.24) + np.clip((fine-1.65)*.045,0,.12)
 face=np.clip(smooth_alpha*(.986-fiss),0.,1.)
 pore=np.clip(coarse_ink-1.16,0,1.35)
 grain=4.9*coarse+5.5*small+4.6*fine-7.5*pore
 rim=np.exp(-np.maximum(dist-.3,0)/2.55)*variation
 horizontal=np.linspace(0.,1.,W,dtype=np.float32)[None,:]
 vertical=np.linspace(0.,1.,H,dtype=np.float32)[:,None]
 warm=np.exp(-2.4*((horizontal-.51)**2+(vertical-.41)**2))
 rgb=np.empty((H,W,3),np.float32)
 rgb[...,0]=233+7.6*warm+grain*.67+rim*29
 rgb[...,1]=132+18*warm+grain*.89+rim*69
 rgb[...,2]=39+10*warm+grain*.70+rim*86
 rgb=np.clip(rgb,0,255)[:,:,::-1].copy()
 # Narrow yellow scatter, then progressively warmer, wider amber/red halation.
 bloom=np.zeros((H,W,3),np.float32)
 for radius,color,amount in [(1.8,(255,187,86),.44),(5.4,(254,155,62),.62),(14,(246,129,38),.65),(33,(223,103,31),.58),(74,(198,82,26),.27)]:
  b=blurred(h.astype('float32'),radius)*amount
  bloom+=b[...,None]*np.float32(color[::-1])
 bloom*=np.clip(1+.067*small+.033*fine,.78,1.21)[...,None]
 bloom=np.maximum(bloom,0.)
 return word,face,rgb,bloom
if __name__ == '__main__':
    out=D.parents[1]/'edit/layers'
    word,face,rgb,glow=letters()
    cv2.imwrite(str(out/'gold-face.png'),np.dstack([rgb.astype(np.uint8),np.uint8(face*255)]))
    cv2.imwrite(str(out/'gold-scatter.png'),np.uint8(255*(1-np.exp(-.91*glow/218.))))

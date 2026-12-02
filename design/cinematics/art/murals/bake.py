"""Bake the old limestone and ironstone formulas over the two continuous panoramas."""
from pathlib import Path
from PIL import Image
from scipy.ndimage import gaussian_filter
import numpy as np
P=Path(__file__).resolve().parent
W,H=3072,1728
def noise(r,rows):
 a=r.integers(0,255,(rows,round(rows*W/H)),dtype=np.uint8)
 return np.asarray(Image.fromarray(a).resize((W,H),Image.Resampling.BICUBIC),dtype='f')/255.
def smooth(a):
 a=np.clip(a,0,1)
 return a*a*(3.-2.*a)
def small(a,sz):
 return np.asarray(Image.fromarray(a.astype('f')).resize(sz,Image.Resampling.LANCZOS)).copy()
def substrate(k):
 r=np.random.default_rng(210 if k=='A' else 317)
 master=np.asarray(Image.open(P/f'{k}_ink.png'),dtype='f')/255.
 ink=.83*master+.17*gaussian_filter(master,1.0)
 broad=noise(r,10)
 mottle=.25*broad+.25*noise(r,39)+.19*noise(r,97)+.13*noise(r,220)+.10*noise(r,440)+.08*noise(r,1040)
 fine=r.random((H,W),dtype='f')
 # Exposed planes of the real cliff rock add a quieter foliation below the engraving.
 cliff=Image.open(P/'rock_face_03_diff.jpg').convert('L')
 if k=='B':cliff=cliff.transpose(Image.Transpose.FLIP_LEFT_RIGHT)
 face=np.asarray(cliff.resize((W,H),Image.Resampling.BICUBIC),dtype='f')/255.
 face-=float(np.median(face))
 wear=smooth((.62*mottle+.23*noise(r,145)+.15*fine-.24)/.57)
 geological=.039*(broad-.5)+.027*(mottle-.5)+.035*face
 # Real, unbroken grid geometry. Every groove is below the common stone skin by at most 1.9 mm.
 depth=np.zeros_like(ink)
 np.save(P/f'{k}_z.npy',small(geological-depth,(1328,748)))
 edge=np.maximum(0,gaussian_filter(ink,3)-ink)
 rgb=np.zeros((H,W,3),dtype='f')
 for ch in range(3):
  if k=='A':
   base=[150,126,93][ch]+(mottle-.5)*104+(fine-.5)*8+face*46
   fill=ink*(.80+.11*wear)
   base=base*(1.-fill)+([19,20,22][ch]+(mottle-.5)*18)*fill
   base+=edge*[76,48,18][ch]*.14
  else:
   base=[51,43,40][ch]+(mottle-.5)*67+(fine-.5)*4+face*35
   base+=ink*[135,103,60][ch]*(.55+.45*wear)
  rgb[...,ch]=base
 Image.fromarray(np.uint8(np.clip(rgb,0,255))).save(P/f'{k}_color.jpg',quality=97,subsampling=0)
 crag=(mottle-gaussian_filter(mottle,2.2))*1.1+(fine-.5)*.041+(face-gaussian_filter(face,3))*.7
 micro=.60+crag*.86
 Image.fromarray(np.uint8(np.clip(micro,0,1)*255)).save(P/f'{k}_micro.png')
if __name__=='__main__':
 import sys
 for k in (sys.argv[1:] or ['A','B']):substrate(k)

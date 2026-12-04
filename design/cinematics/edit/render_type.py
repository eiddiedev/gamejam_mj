from pathlib import Path
from functools import lru_cache
import os,json
import numpy as np
from PIL import Image, ImageDraw, ImageFont
D=Path(__file__).resolve().parent
W,H=1920,1200
RES=Image.Resampling.LANCZOS
song=os.environ.get('WATCH_CJK_FONT','/System/Library/Fonts/Supplemental/Songti.ttc')
rows=json.loads((D/'copy.json').read_text())['cards']
@lru_cache(64)
def face(name,px):
    if name=='cn':return ImageFont.truetype(song,px,index=int(os.environ.get('WATCH_CJK_FACE',6)))
    if name=='title':return ImageFont.truetype(song,px,index=0)
    return ImageFont.truetype(str(D/'fonts'/'Forum.ttf' if name=='punct' else D/'fonts'/'thrones.ttf'),px)

def noise(rng, nx,ny, w=W,h=H):
    im=Image.fromarray(rng.normal(127,28,(ny,nx)).clip(0,255).astype('uint8'))
    return (np.array(im.resize((w,h),Image.Resampling.BICUBIC),dtype='float32')-127)/28.

def wrap_rgba(mask,rgb):
    im=Image.new('RGBA',mask.size,rgb);im.putalpha(mask);return im

def words(line,size=104,mode='body',sx=.76,tracking=1.15):
    s=3
    fontname='cap' if mode=='cap' else 'body'
    if mode in ['cn','title']:fontname=mode
    fs=[face('punct' if mode in ('body','cap') and ch in '.,’' else fontname, round(size*s*(.94 if mode=='body' and ch.islower() else 1.))) for ch in line]
    gs=[ch.upper() if mode in ('body','cap') else ch for ch in line]
    advances=[f.getlength(ch) for f,ch in zip(fs,gs)]
    w=int(sum(advances)+tracking*s*len(gs))+s*64; base=round(size*s*1.23)
    img=Image.new('L',(w,round(size*s*1.7)));d=ImageDraw.Draw(img);x=s*25
    for k,(f,ch,ad) in enumerate(zip(fs,gs,advances)):
        d.text((round(x),base),ch,font=f,anchor='ls',fill=255)
        x+=ad+tracking*s
    bb=img.getbbox();cropped=img.crop(bb)
    result=cropped.resize((max(1,round(cropped.width*sx/s)),max(1,round(cropped.height/s))),RES)
    return result,(base-bb[1])/s

def imprinted(mask,seed,rgb=(205,205,194),strength=.11):
    rng=np.random.default_rng(seed)
    a=np.asarray(mask,dtype='float32')/255;h,w=a.shape
    rough=noise(rng,max(3,w//12),max(3,h//8),w,h)
    fine=rng.normal(0,1,(h,w)); ink=np.clip(1+strength*(rough*.45+fine*.5-.42),.50,1)
    return wrap_rgba(Image.fromarray(np.uint8(a*ink*255)),rgb)
def fit_together(im,alpha):
    seen=im.getbbox()
    assert seen
    crop=im.crop(seen)
    if crop.width>1200:
        crop=crop.resize((1200,round(crop.height*1200/crop.width)),Image.Resampling.LANCZOS)
    x=(W-crop.width)//2
    y=558-crop.height//2
    alpha.alpha_composite(crop,(x,y))

def inks(key):
    size={'c1':79,'c2':79,'c3':74,'c4':72,'tag':81}[key]
    return ink_card(*rows[key], size)

def ink_card(en, cn, size):
    step=round(size*1.12)
    slab=Image.new('RGBA',(2300,650))
    drop=words(en[0][0],180,'cap',.78,0)[0]
    dh=step+round(size*.84)
    drop=drop.resize((round(drop.width*dh/drop.height),dh),Image.Resampling.LANCZOS)
    inset=drop.width+15
    slab.alpha_composite(imprinted(drop,800,(215,211,197),.11),(4,10))
    tokens=' '.join(en).split()
    tokens[0]=tokens[0][1:]
    line=''
    lines=[]
    width=1160
    for word in tokens:
        trial=(line+' '+word).strip()
        limit=width-(inset if len(lines)<2 else 0)
        if line and words(trial,size,'body',.72,1.15)[0].width>limit:
            lines.append(line)
            line=word
        else:
            line=trial
    if line:lines.append(line)
    for j,line in enumerate(lines):
        m=words(line,size,'body',.72,1.15)[0]
        y=10+j*step+round(size*.84)-m.height
        slab.alpha_composite(imprinted(m,220+j,(212,209,197),.09),(4+(inset if j<2 else 0),max(0,y)))
    ink=Image.new('RGBA',(W,H))
    fit_together(slab,ink)
    zh=Image.new('RGBA',(W,H))
    for j,line in enumerate([''.join(cn)]):
        m=words(line,39,'cn',1,.5)[0]
        zh.alpha_composite(imprinted(m,108+j,(196,193,181),.03),((W-m.width)//2,941+j*57))
    return ink,zh
if __name__=='__main__':
    for key in rows:
        for lang,layer in zip(('en','zh'),inks(key)):
            layer.save(D/'layers'/f'{key}-{lang}.png')

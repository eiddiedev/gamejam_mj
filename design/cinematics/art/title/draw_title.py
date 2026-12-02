"""Draw the interlocked title from original vector outlines, then print it in ember ink."""
from pathlib import Path
import re,math,sys
import numpy as np
from PIL import Image,ImageDraw,ImageFont,ImageFilter
from scipy.ndimage import gaussian_filter, distance_transform_edt
D=Path(__file__).resolve().parent; ROOT=D.parents[3]
import os
import cv2
w,h=1040,600
S=3
# Every character is a closed custom-drawn silhouette. Shared caps and overshoots
# were drafted against the neighboring letter rather than a font's side bearings.
paths={
'L':'''M 184 18 Q 180 13 189 13 L 257 13 Q 263 15 259 20 L 244 24 Q 233 30 233 44 L 233 259 Q 232 278 241 284 Q 255 292 280 290 L 332 289 Q 353 289 368 277 L 379 265 Q 385 262 384 271 L 375 296 Q 367 315 343 323 Q 316 333 280 319 L 240 304 Q 223 298 200 298 L 166 298 L 166 292 L 181 288 Q 190 285 191 269 L 195 43 Q 195 28 186 25 L 175 22 Q 169 18 176 17 Z''',
'O':'''M 432 59 C 486 56 525 106 524 174 C 523 243 490 300 435 302 C 379 307 344 255 344 184 C 344 116 373 61 432 59 Z M 427 72 C 391 73 372 117 374 174 C 375 236 397 289 440 289 C 477 289 497 244 495 187 C 492 126 467 72 427 72 Z''',
'N':'''M 514 66 Q 509 60 518 60 L 555 60 L 653 238 L 653 89 Q 653 74 645 71 L 634 68 Q 628 61 636 60 L 686 60 Q 693 62 689 66 L 678 70 Q 670 73 669 91 L 669 299 L 657 299 L 543 94 L 543 270 Q 543 285 552 288 L 562 291 Q 569 297 561 299 L 510 299 Q 504 298 507 293 L 519 288 Q 528 284 528 266 L 528 89 Q 527 74 520 70 Z''',
'G':'''M 884 60 Q 891 59 893 65 L 907 104 Q 908 112 902 111 C 877 82 856 69 826 70 C 762 68 728 116 730 183 C 731 249 758 291 810 289 Q 847 288 862 272 L 862 191 L 813 191 L 803 201 L 798 200 L 799 176 L 879 176 Q 894 176 901 168 L 905 170 L 900 189 L 900 280 C 900 298 907 312 919 320 L 930 327 L 928 331 C 908 331 885 319 875 301 L 868 290 Q 839 306 803 304 C 732 307 691 262 689 188 C 688 116 742 54 822 55 Q 851 55 876 66 Z''',
'W':'''M 23 311 Q 20 307 27 305 L 102 305 Q 109 305 105 312 L 95 315 Q 87 318 92 332 L 148 503 L 180 408 L 154 335 Q 149 319 137 316 L 127 313 Q 122 307 129 305 L 190 305 Q 197 306 195 311 L 186 316 Q 181 319 187 335 L 246 501 L 297 337 Q 302 320 288 316 L 280 313 Q 277 307 283 305 L 332 305 Q 338 307 335 312 L 324 317 Q 316 321 310 341 L 238 552 L 227 552 L 185 431 L 145 552 L 132 563 L 56 338 Q 49 320 35 317 Z''',
'A':'''M 426 303 L 437 300 L 505 513 Q 513 537 530 540 L 539 543 L 539 550 L 460 550 L 460 544 L 474 540 Q 481 537 477 523 L 461 471 L 386 471 L 367 527 Q 365 536 371 539 L 385 544 L 384 550 L 324 550 L 325 544 L 337 541 Q 348 535 354 518 Z M 427 351 L 391 456 L 457 456 Z''',
'T':'''M 483 306 L 640 306 Q 651 306 658 297 L 663 299 L 656 353 L 649 353 L 647 339 Q 645 321 629 321 L 595 321 L 595 513 Q 596 538 601 547 L 609 558 Q 611 563 606 563 L 583 551 L 574 578 L 568 581 L 568 339 Q 569 321 560 321 L 518 321 Q 503 321 499 334 L 494 348 L 487 347 L 485 327 L 478 311 Z''',
'C':'''M 780 310 L 789 302 L 806 350 Q 807 357 801 355 Q 776 324 749 321 C 699 313 668 358 669 421 C 669 480 695 532 740 537 C 772 540 791 524 809 503 Q 816 498 814 506 L 802 532 C 783 548 762 554 738 553 C 667 552 631 503 632 428 C 631 360 676 306 737 305 Q 762 305 780 310 Z''',
'H':'''M 809 319 Q 802 314 810 312 L 863 312 Q 871 312 867 319 L 857 323 Q 850 327 850 339 L 849 407 L 952 407 L 952 277 Q 952 263 944 259 L 932 255 Q 927 248 935 246 L 1009 246 Q 1016 249 1010 254 L 997 257 Q 986 260 985 276 L 985 516 Q 984 537 994 545 Q 1003 553 1017 550 L 1024 550 L 1022 556 C 1000 571 977 566 962 552 Q 953 545 941 546 L 926 547 L 925 541 L 938 536 Q 952 531 952 518 L 952 421 L 849 421 L 849 523 Q 849 535 857 538 L 870 543 L 869 550 L 800 550 L 800 544 L 811 540 Q 822 536 822 522 L 822 345 Q 822 331 816 326 Z''',
# The article carries its own long crossbar and small-cap ligature in the upper left.
't':'''M 11 161 L 53 161 L 56 157 L 60 158 L 59 174 L 56 174 L 54 169 L 52 167 L 40 167 L 40 221 Q 40 226 46 228 L 48 230 L 48 232 L 24 232 L 24 230 L 31 227 L 32 166 L 18 166 L 15 174 L 11 175 Z''',
'h':'''M 62 160 L 83 160 L 83 163 L 77 165 L 77 189 L 104 189 L 104 165 L 98 163 L 98 160 L 120 160 L 120 163 L 114 165 L 114 226 L 121 229 L 120 232 L 98 232 L 98 230 L 104 226 L 104 194 L 77 194 L 77 227 L 83 229 L 83 232 L 62 232 L 62 229 L 68 227 L 68 166 L 62 163 Z''',
'e':'''M 126 160 L 170 160 L 172 174 L 169 175 L 164 166 L 141 166 L 141 190 L 160 190 L 165 185 L 167 185 L 166 201 L 164 201 L 161 196 L 141 196 L 141 226 L 163 226 L 170 216 L 173 217 L 170 232 L 126 232 L 126 229 L 132 226 L 132 166 L 125 163 Z''',
}
def segments(d):
    toks=re.findall(r'[MLQCZ]|-?\d+(?:\.\d+)?',d)
    nextpt=lambda i:np.array([float(toks[i]),float(toks[i+1])])
    current=[]; all_= [];p=np.zeros(2);i=0
    while i<len(toks):
        c=toks[i];i+=1
        if c=='Z':
            if current:all_.append(np.array(current));current=[]
            continue
        a=nextpt(i);i+=2
        if c=='M':
            if current:all_.append(np.array(current))
            current=[a];p=a;continue
        if c=='L':current.append(a);p=a;continue
        b=nextpt(i);i+=2;t=np.linspace(0,1,32)[:,None][1:]
        if c=='Q':
            current.extend((1-t)**2*p+2*(1-t)*t*a+t*t*b);p=b
        elif c=='C':
            z=nextpt(i);i+=2
            current.extend((1-t)**3*p+3*(1-t)**2*t*a+3*(1-t)*t*t*b+t**3*z);p=z
    if current:all_.append(np.array(current))
    return all_
def noise(rng,w,h,kx,ky):
    src=rng.normal(0,1,(ky,kx)).astype('float32')
    return cv2.resize(src,(w,h),interpolation=cv2.INTER_CUBIC)
def shape():
    out=np.zeros((h*S,w*S),np.uint8)
    for name,p in paths.items():
        buf=np.zeros_like(out)
        contours=[np.round(a*S).astype('int32') for a in segments(p)]
        cv2.fillPoly(buf,contours,255,lineType=cv2.LINE_AA)
        out=np.maximum(out,buf)
    return Image.fromarray(out).resize((w,h),Image.Resampling.LANCZOS)
def rgba(rgb,alpha):
    im=Image.fromarray(np.uint8(np.clip(rgb,0,255)),'RGB').convert('RGBA')
    im.putalpha(Image.fromarray(np.uint8(np.clip(alpha,0,255))));return im
def body_ink():
    mask=shape();rng=np.random.default_rng(195)
    a=np.array(mask).astype('float32')/255
    yy,xx=np.mgrid[:h,:w].astype('float32')
    hard=a>.4
    inside=distance_transform_edt(hard); edge=np.exp(-inside/2.2)*hard
    texture=3.1*noise(rng,w,h,90,57)+3.3*rng.normal(0,1,(h,w))
    # More muted in the ink trough and warmer along the original woodcut shoulder.
    dy=np.clip(yy/h,0,1);m=5*noise(rng,w,h,13,9)
    light=(3.1*np.sin(yy/83+xx/240)+texture+m + edge*16)
    rgb=np.stack([211-14*dy+light,143-25*dy+light*.82,72-13*dy+light*.62],axis=-1)
    tooth=np.maximum(noise(rng,w,h,350,165)-1.52,0)*.15+np.maximum(rng.normal(0,1,(h,w))-1.99,0)*.22
    tooth+=np.maximum(noise(rng,w,h,173,250)-2.05,0)*.25
    a*=np.clip(1-tooth,.30,1.)
    return rgba(rgb,a*255),mask
def text_layer(s,fn,sz,tracking,centre,y,rgb,wear=.0):
    scale=3;f=ImageFont.truetype(str(fn),sz*scale,index=6 if str(fn).endswith('Songti.ttc') else 0)
    width=round(sum(f.getlength(c) for c in s)+(len(s)-1)*tracking*scale)+30*scale
    m=Image.new('L',(width,sz*scale*2));d=ImageDraw.Draw(m);x=15*scale;base=round(sz*scale*1.3)
    for ch in s:
        d.text((round(x),base),ch,font=f,anchor='ls',fill=255);x+=f.getlength(ch)+tracking*scale
    m=m.crop(m.getbbox());m=m.resize(tuple(round(v/scale) for v in m.size),Image.Resampling.LANCZOS)
    a=np.array(m)/255;hh,ww=a.shape;rng=np.random.default_rng(231);grain=rng.normal(0,3.2,(hh,ww))
    cols=np.stack([c+grain for c in rgb],axis=-1)
    out=Image.new('RGBA',(1920,1200));x=round(centre-ww/2)
    if wear:
        a*=np.clip(1-np.maximum(noise(rng,ww,hh,max(3,ww//2),max(hh//4,3))-1.3,0)*wear,.64,1)
    black=Image.new('RGBA',m.size,(5,4,3));black.putalpha(m.filter(ImageFilter.GaussianBlur(3)))
    out.alpha_composite(black,(x,y+2));out.alpha_composite(rgba(cols,a*255),(x,y))
    return out
def export():
    en=Image.new('RGBA',(1920,1200));letters,blackmask=body_ink()
    # Alpha shadow is ink scattering, not an exterior game UI stroke.
    at=(162,220)
    sh=Image.new('RGBA',(w,h),(6,4,2));sh.putalpha(blackmask.filter(ImageFilter.GaussianBlur(4)))
    en.alpha_composite(sh,(at[0]+1,at[1]+3));en.alpha_composite(letters,at)
    cn=text_layer('长夜守望者',ROOT/'art/ZCOOLXiaoWei-Regular.ttf',75,9,687,846,(210,185,151),.075)
    prompt=text_layer('点击任意处开始',os.environ.get('WATCH_CJK_FONT','/System/Library/Fonts/Supplemental/Songti.ttc'),39,4,960,1062,(204,199,183),0)
    en.save(D/'logo_en.png');cn.save(D/'logo_zh.png');prompt.save(D/'start_prompt.png')
    logo=Image.alpha_composite(en,cn);logo.save(D/'logo.png')
    bg=Image.new('RGBA',(1920,1200),(14,14,13));bg.alpha_composite(logo);bg.alpha_composite(prompt)
    bg.resize((960,600),Image.Resampling.LANCZOS).convert('RGB').save(D/'preview.jpg',quality=95)
    # Outline source, before the variable-density ember pigment.
    svg='<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1040 600">\n<g fill="#cd863f" fill-rule="evenodd">\n'
    for k,p in paths.items():svg+=f'<path id="letter-{k}" d="{p}"/>\n'
    (D/'english-outlines.svg').write_text(svg+'</g></svg>\n')
if __name__=='__main__':export()

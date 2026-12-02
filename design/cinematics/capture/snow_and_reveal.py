"""Optical positive development and exit for the 138-frame northern-fort insert.

Call reveal_fallen(world_bgr, local_frame, card_plate_bgr) before adding type.
Both inputs are matching uint8 OpenCV BGR images. At 24 fps, frames 0 and 137
are the incoming/outgoing unlettered plate, and frames 46 through 128 carry
the rendered 3D scene with continuous windblown near-field snow. No temporal history needed.
"""
from functools import lru_cache
import cv2
import numpy as np


def smoothstep(t):
    q = np.clip(t, 0, 1)
    return q * q * (3.0 - 2.0 * q)


@lru_cache(maxsize=3)
def _paper_front(height, width):
    """Advection, torn pigment and mineral bands stay fixed from frame to frame."""
    rng = np.random.default_rng(71484)
    y, x = np.mgrid[:height, :width].astype(np.float32)
    y /= max(1, height - 1)
    x /= max(1, width - 1)

    def octave(nx, ny):
        knots = rng.standard_normal((ny, nx)).astype(np.float32)
        surface = cv2.resize(knots, (width, height), interpolation=cv2.INTER_CUBIC)
        return np.clip(surface, -2.35, 2.35)

    # Irregular, coherent patches several inches across, over finer pinholes and
    # capillary channels. Warp the fronts themselves, not the castle photograph.
    coarse, contrary = octave(8, 6), octave(10, 7)
    dx = .040 * coarse + .015 * octave(22, 17)
    dy = .043 * contrary + .019 * octave(18, 21)
    stain = .058 * octave(15, 11) + .024 * octave(35, 29)
    stain += .011 * octave(78, 61) + .0046 * octave(157, 114)
    grain = rng.standard_normal((height, width)).astype(np.float32)
    stain += .0038 * np.clip(grain, -2.8, 2.8)
    # Along a worn laid-paper seam an early branch runs from left to upper right.
    # The smaller fronts appear only after the main image has developed around
    # the glove, preventing a circular wipe or three conspicuous expanding discs.
    u, v = x + dx, y + dy
    def pressure(cx, cy, along, across):
        a, b = u - cx, v - cy
        normal = a * .55 + b * .83
        tangent = a * .83 - b * .55
        return np.sqrt((normal * across) ** 2 + (tangent * along) ** 2)
    level = .045 + pressure(.22, .76, 1.16, 1.29)
    level = np.minimum(level, .435 + pressure(.665, .45, .85, 1.0))
    level = np.minimum(level, .665 + pressure(.815, .19, .93, .84))
    level += stain
    # Run broad drier islands into the periphery only. Each key story area receives
    # exactly the same treatment whether the frame used is frame 0 or the last.
    lo, hi = np.percentile(level, [.02, 99.98])
    level = np.clip((level - lo) / (hi - lo), 0., 1.).astype(np.float32)
    return level, grain


_MONO = np.arange(256, dtype=np.float32) / 255
# A positive low-contrast silver print at the front. Actual highlights stay
# highlights; there is no inversion and no synthetic white halo at the edge.
_MONO = np.uint8(np.clip((.025 + .900 * _MONO ** 1.09) * 255, 0, 255))


@lru_cache(maxsize=1)
def _near_flakes():
    rng = np.random.default_rng(112863)
    # Uneven depth layers. Several near flakes blur into broad streaks; many more
    # middle flakes pass as individually readable flakes rather than a noise field.
    groups = []
    for count,depth in [(202,0), (126,1), (69,2), (14,3)]:
        groups.append((depth, rng.uniform(0., 1.48, count), rng.uniform(0., 1.42, count),
                       rng.random(count),rng.random(count),rng.random(count)*2*np.pi))
    # A repeatable broad turbulence texture, only sampled in moving world space.
    knots=rng.normal(0,1,(48,80)).astype(np.float32)
    cloud=cv2.resize(knots,(720,432),interpolation=cv2.INTER_CUBIC)
    broad=cv2.resize(rng.normal(0,1,(13,22)).astype(np.float32),(720,432),
                     interpolation=cv2.INTER_CUBIC)
    return groups, (cloud*.39+broad*.61).astype(np.float32)


@lru_cache(maxsize=3)
def _storm_grid(height,width):
    h,w=max(40,round(height*.16)),max(64,round(width*.16))
    y,x=np.mgrid[:h,:w].astype(np.float32)
    x=(x+.5)/w; y=(y+.5)/h
    keep=np.ones_like(x)
    # Retain local value contrast on the fallen faces, the glove and the broken gate.
    for cx,cy,rx,ry,amount in [(.13,.83,.105,.087,.48),(.46,.893,.085,.075,.48),
                                (.69,.416,.125,.064,.55),(.819,.225,.075,.092,.48)]:
        keep-=amount*np.exp(-.5*(((x-cx)/rx)**2+((y-cy)/ry)**2))
    return x,y,np.maximum(.33,keep)


def _wind_snow(world_bgr,j):
    from math import erf,exp
    t=j/24.; h,w=world_bgr.shape[:2]
    groups,cloud=_near_flakes()
    # Integrating the velocity pulse prevents the flakes from jumping when a gust
    # arrives. The third pulse trails off just as the narration returns to type.
    flow=t; gust=0.
    for c,s,g in [(25/24,.33,.72),(70/24,.49,.98),(113/24,.32,.72)]:
        amp=g*exp(-.5*((t-c)/s)**2)
        gust+=amp
        flow+=g*s*1.253314137*(erf((t-c)/(1.41421356*s))-erf(-c/(1.41421356*s)))
    sh,sw=max(44,round(h*.5)),max(64,round(w*.5))
    scale=w/1920.; field=np.zeros((sh,sw),np.float32)
    for depth,xx,yy,a,b,phi in groups:
        cloudlets=np.zeros_like(field)
        speed=(.17+.16*depth)*(.78+a*.48)
        fall=(.103+.074*depth)*(.71+b*.46)
        x=(xx-speed*flow + .016*np.sin(t*(1.19+a*.85)+phi))%1.48-.24
        y=(yy+fall*flow + .025*np.sin(t*(1.91+b*.52)+phi))%1.42-.21
        for i in np.flatnonzero((x>-.055)&(x<1.055)&(y>-.055)&(y<1.055)):
            phase=phi[i]+t*(1.36+.63*b[i])
            # Individual ice clusters tumble, catching light through a continuous
            # change in projected thickness and exposure. blur is applied per depth.
            base=(.6+.4*a[i])*(.88+.24*gust)
            extent=(6.,16.,32.,46.)[depth]*base*(1+.23*np.sin(phase))
            breadth=(1.9,5.2,10.4,19.)[depth]*base*(.71+.33*np.cos(phase)**2)
            angle=-25-7*b[i]+5*np.sin(phase)
            alpha=(.32,.54,.70,.62)[depth]*(.67+.33*np.cos(phase*.5)**2)*(.82+.20*gust)
            # Quarter-pixel coordinates remove frame-to-frame stair-stepping when
            # foreground snow moves across fine edges at 24 fps.
            cx=int(round(x[i]*sw*4)); cy=int(round(y[i]*sh*4))
            ax=max(2,int(round(extent*scale*2))); ay=max(2,int(round(breadth*scale*2)))
            cv2.ellipse(cloudlets,(cx,cy),(ax,ay),angle,0,360,float(alpha),-1,cv2.LINE_AA,2)
            if depth==3:
                # A loose aggregate of crystals, defocused at lens distance. The
                # offset lobe rotates with the flake instead of forming a fixed bokeh dot.
                offx=int(.48*ax*np.cos(phase+.5)); offy=int(.73*ay*np.sin(phase+.5))
                cv2.ellipse(cloudlets,(cx+offx,cy+offy),(max(2,int(.58*ax)),max(2,int(.81*ay))),
                            angle+12.,0,360,float(.87*alpha),-1,cv2.LINE_AA,2)
        blur=max(.45,(.63,1.04,2.87,6.15)[depth]*scale)
        field+=cv2.GaussianBlur(cloudlets,(0,0),blur)
    # Sparse flakes in the last few centimetres of focal distance: two to five
    # large translucent clumps per gust, drifting in front of the subjects for a
    # moment. Their footprint is a feathered aggregate, not a sharp particle sprite.
    sheets=[
        [( .18,.23,.052,.73),(.66,.52,.036,.69),(.83,.29,.071,.82)],
        [( .10,.39,.042,.70),(.39,.49,.077,.87),(.74,.31,.050,.77),(.92,.62,.037,.61)],
        [( .24,.57,.072,.85),(.63,.26,.048,.72),(.85,.47,.064,.81)]
    ]
    for band,(peak,clumps) in enumerate(zip((25,70,113),sheets)):
        dt=(j-peak)/24.
        if abs(dt)>1.02:continue
        for index,(u0,v0,span,opacity) in enumerate(clumps):
            phase=band*2.17+index*1.63
            a=dt-(index-(len(clumps)-1)*.5)*.095
            timing=np.exp(-.5*(a/(.35+.029*index))**2)
            cx=(u0-a*(.46+.07*index)+.012*np.sin(phase+a*4.))*sw
            cy=(v0+a*(.28+.033*index)+.014*np.sin(phase+a*4.9))*sh
            rad=span*sw*(1.+.13*a+.09*np.sin(phase+a*3.3))
            ya, yb=max(0,int(cy-rad*1.55)),min(sh,int(cy+rad*1.55)+1)
            xa, xb=max(0,int(cx-rad*1.7)),min(sw,int(cx+rad*1.7)+1)
            if xa>=xb or ya>=yb:continue
            ly,lx=np.mgrid[ya:yb,xa:xb].astype(np.float32)
            lx=(lx-cx)/rad;ly=(ly-cy)/rad
            ang=-.44+.15*np.sin(phase+2.4*a)
            along=np.cos(ang)*lx+np.sin(ang)*ly
            normal=(-np.sin(ang)*lx+np.cos(ang)*ly)/(.55+.16*np.sin(phase+2.2*a)**2)
            # A soft downwind core and three overlapping blurred crystal lobes.
            cloudlet=.54*np.exp(-2.65*(along**2+normal**2))
            for offx,offy,power,shape in [(.48,-.11,.28,4.5),(-.28,.31,.25,4.8),(-.37,-.28,.18,6.4)]:
                cloudlet+=power*np.exp(-shape*((along-offx)**2+(normal-offy)**2))
            airmass=(opacity*.78*timing*cloudlet).astype(np.float32)
            part=field[ya:yb,xa:xb]
            part+=airmass*(1.-np.minimum(part,.9))
    vx,vy,preserve=_storm_grid(h,w)
    vapour=np.zeros_like(vx)
    # Windblown powder sweeps diagonal, shallow layers across the risers. These
    # infinite-plane coordinates keep moving even when the camera holds its place.
    for k,(centre,width,force) in enumerate([(.99,.34,.292),(2.91,.42,.346),(4.72,.31,.279)]):
        tau=t-centre
        if abs(tau)>1.45:continue
        lane=.65-.32*vx+.066*tau+.057*np.sin(5.7*vx+1.56*tau+k*1.40)
        lane+=(k-1)*.081
        thickness=.080+.013*k
        shape=np.exp(-.5*((vy-lane)/thickness)**2)*np.exp(-.5*(tau/(width*1.65))**2)
        mx=(vx*310.+flow*(29.+k*12)+k*133).astype(np.float32)
        my=(vy*220.-flow*(14.+k*4)+67*k).astype(np.float32)
        adv=cv2.remap(cloud,mx,my,cv2.INTER_LINEAR,borderMode=cv2.BORDER_WRAP)
        opacity=force*np.clip(.64+.30*adv,0,1.25)
        vapour+=opacity*shape
    # Blowing snow occupies three distinct depth planes. Uphill eddies on the
    # masonry follow the diagonal stair run, while nearer powder lying against the
    # ground sweeps through faster. The differences stay legible on a half-size
    # screen; passing veils soften artificial edges without frosting the faces.
    def drift(sample_x,sample_y,layer):
        return cv2.remap(cloud,(sample_x+layer*67).astype(np.float32),
                         (sample_y+layer*39).astype(np.float32),cv2.INTER_LINEAR,
                         borderMode=cv2.BORDER_WRAP)
    bank=.445-.22*vx+.038*np.sin(4.6*vx+flow*.63)
    rearform=np.exp(-.5*((vy-bank)/.172)**2)
    rearcloud=np.clip(.58+.37*drift(vx*293+flow*23,vy*153-flow*8,4),0,1.24)
    vapour+=rearform*rearcloud*(.105+.042*gust)
    steps=.815-.48*vx+.035*np.sin(8.1*vx+flow*1.39)
    stepform=np.exp(-.5*((vy-steps)/.078)**2)
    salt=drift(vx*365+flow*51,vy*234-flow*21,7)
    vapour+=stepform*np.clip(.69+.40*salt,0,1.32)*(.12+.095*gust)
    slip=.972-.20*vx+.056*np.sin(5.6*vx+flow*.95)
    baseform=np.exp(-.5*((vy-slip)/.095)**2)
    basecloud=drift(vx*331+flow*68,vy*223-flow*27,11)
    vapour+=baseform*np.clip(.65+.45*basecloud,0,1.36)*(.110+.089*gust)
    vapour*=preserve
    field+=cv2.resize(vapour,(sw,sh),interpolation=cv2.INTER_LINEAR)
    alpha=cv2.resize(np.minimum(field,.71),(w,h),interpolation=cv2.INTER_LINEAR)
    color=np.array([238.,231.,224.],np.float32)
    # Limit excess flashes over already-bright snow, like a film-seen near flake.
    return np.uint8(np.clip(np.rint(world_bgr*(1.-alpha[:,:,None])+color*alpha[:,:,None]),0,255))


def reveal_fallen(world_bgr, j, plate_bgr):
    """Input 1920x1200 BGR, local j=0..137, static plate BGR; return a BGR frame."""
    if not isinstance(j, (int, np.integer)) or not 0 <= j <= 137:
        raise ValueError("expected a local frame index in [0,137]")
    if world_bgr.shape != plate_bgr.shape or world_bgr.ndim != 3 or world_bgr.shape[2] != 3:
        raise ValueError("world and plate must be matching HxWx3 BGR frames")
    if world_bgr.dtype != np.uint8 or plate_bgr.dtype != np.uint8:
        raise ValueError("world and plate must use 8-bit samples")

    if j in (0, 137):
        return plate_bgr.copy()
    world_bgr = _wind_snow(world_bgr,j)
    if 46 <= j <= 128:
        return world_bgr
    if j > 128:
        # A short, even optical dissolve ends on exactly the shared letterpress
        # plate so the next card can appear without a second background change.
        a = float(smoothstep((j - 128) / 9.0))
        return cv2.addWeighted(world_bgr, 1.0 - a, plate_bgr, a, 0)

    height, width = world_bgr.shape[:2]
    level, grain = _paper_front(height, width)
    # Genuine card fibers slightly divert the front. Those fibers remain fixed
    # to the page while the underlying 3D movement stays live.
    paper_luma = cv2.cvtColor(plate_bgr, cv2.COLOR_BGR2GRAY).astype(np.float32)
    paper_pore = (paper_luma - cv2.GaussianBlur(paper_luma,(0,0),3.0))
    local_front = level + np.clip(paper_pore / 1900., -.012, .012)

    # 33 frames (1.375 s) spread the positive picture over the former page.
    progress = j / 33.
    # Broad feather and fine fleck belong to the same boundary. No black frame in
    # the middle and no side-to-side curtain, radial iris or modulo-popping noise.
    wet = smoothstep((progress - local_front + .034) / .085)
    # A thin latent positive precedes the dense image. Details of stone/snow
    # emerge in two densities so the transition has detail inside the fronts.
    latent = smoothstep((progress - local_front + .218) / .240)
    wet += (1. - wet) * .25 * latent * smoothstep(j / 7.)
    # Colour also spreads with the chemistry; almost the whole image first reads
    # as an achromatic photograph before the cold air and actual red embers return.
    develop = smoothstep((j - (28.0 + local_front * 9.0)) / 8.0)
    mono = cv2.LUT(cv2.cvtColor(world_bgr, cv2.COLOR_BGR2GRAY), _MONO)
    positive = mono.astype(np.float32)
    positive += np.clip(grain, -2.5, 2.5) * 1.35 * (1. - develop)
    # Restrict this computation to the moving edge. Shaded pyroxene and snow
    # cannot flip in brightness relative to one another, even at the first patch.
    finish = world_bgr.astype(np.float32) * develop[:,:,None] + positive[:,:,None] * (1.-develop[:,:,None])
    return np.uint8(np.clip(np.rint(finish * wet[:,:,None] + plate_bgr * (1.-wet[:,:,None])),0,255))

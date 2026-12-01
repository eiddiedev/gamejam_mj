from pathlib import Path
import sys, math, random, bpy
from mathutils import Vector,Matrix
from math import sin,cos,pi,exp
D=Path(__file__).resolve().parent
game=D.parents[3]
rng=random.Random(349)
bpy.ops.wm.read_factory_settings(use_empty=True)
sc=bpy.context.scene
def group(name):
 c=bpy.data.collections.new(name);sc.collection.children.link(c);return c
land=group('01 | Wind-swept courtyard and mountains')
stairs=group('02 | Broken stair with drifts and frozen joints')
arch=group('03 | Postern, ramparts and split oak doors')
fore=group('04 | Dead hearth and overturned rack')
fig=group('05 | Watchmen and the company beyond the gate')
air=group('06 | Moving air and light')
def obj(name,mesh,c):
 o=bpy.data.objects.new(name,mesh);c.objects.link(o);return o
def mesh(name,vs,fs,c,mats,inds=None):
 data=bpy.data.meshes.new(name);data.from_pydata(vs,[],fs);data.update()
 for m in mats:data.materials.append(m)
 if inds:
  for f,i in zip(data.polygons,inds):f.material_index=i
 return obj(name,data,c)
def buildmat(name,colors,scale,grain=.5,rough=.92,bump=.065,wood=False,rock=False):
 m=bpy.data.materials.new(name);m.diffuse_color=(*colors[1],1);m.use_nodes=True
 nt=m.node_tree;N=nt.nodes;L=nt.links;sh=N.get('Principled BSDF')
 sh.inputs['Roughness'].default_value=rough
 tex=N.new('ShaderNodeTexCoord');vec=tex.outputs['Object']
 if wood:
  v=N.new('ShaderNodeVectorMath');v.operation='MULTIPLY';v.inputs[1].default_value=(16,16,1);L.new(vec,v.inputs[0]);vec=v.outputs[0]
 def noise(sc,detail):
  n=N.new('ShaderNodeTexNoise');n.inputs['Scale'].default_value=sc;n.inputs['Detail'].default_value=detail;n.inputs['Roughness'].default_value=.7;L.new(vec,n.inputs['Vector']);return n.outputs['Fac']
 big=noise(scale,4);fine=noise(scale*10,2.5)
 r=N.new('ShaderNodeValToRGB');r.color_ramp.elements[0].position=.19;r.color_ramp.elements[0].color=(*colors[0],1);r.color_ramp.elements[1].position=.80;r.color_ramp.elements[1].color=(*colors[1],1);L.new(big,r.inputs[0]);color=r.outputs[0]
 if rock:
  photo=N.new('ShaderNodeTexImage');photo.image=bpy.data.images.load(str(game/'scripts/valley/crossings/rock_face_03_diff.jpg'),check_existing=True);photo.projection='BOX';photo.projection_blend=.21
  mult=N.new('ShaderNodeVectorMath');mult.operation='SCALE';mult.inputs['Scale'].default_value=.38;L.new(vec,mult.inputs[0]);L.new(mult.outputs[0],photo.inputs[0])
  mx=N.new('ShaderNodeMixRGB');mx.blend_type='MULTIPLY';mx.inputs[0].default_value=.55;L.new(color,mx.inputs[1]);L.new(photo.outputs[0],mx.inputs[2]);color=mx.outputs[0]
 L.new(color,sh.inputs['Base Color'])
 bn=N.new('ShaderNodeBump');bn.inputs['Strength'].default_value=grain;bn.inputs['Distance'].default_value=bump;L.new(fine,bn.inputs['Height']);L.new(bn.outputs[0],sh.inputs['Normal'])
 return m
stone=[buildmat('Split slate / '+str(i),((.05+i*.009,.069+i*.009,.079+i*.010),(.21+i*.013,.238+i*.013,.246+i*.012)),2.4,.45,rock=True) for i in range(4)]
snow=buildmat('Wind-loaded blue snow',((.31,.396,.45),(.72,.80,.83)),4.4,.33,.9,.055)
ice=buildmat('Refrozen thin crust',((.17,.234,.27),(.49,.58,.62)),3.2,.4,.68)
mud=buildmat('Exposed worn path',((.037,.044,.049),(.124,.15,.16)),3.2,.72,.95,.05,rock=True)
wood=buildmat('Weathered timber, fibrous split grain',((.025,.017,.014),(.19,.112,.068)),3.2,.62,.92,.024,True)
char=buildmat('Split charcoal',((.008,.005,.004),(.049,.031,.026)),4,.86,.98,.03,True)
iron=buildmat('Forged strap, rivets',((.014,.017,.020),(.075,.07,.061)),11,.4,.56,.012)
mount=buildmat('Far blue schist',((.13,.19,.25),(.32,.38,.44)),.65,.36)
# Blue light is soft in a storm. Preserve the occlusion right at weight-bearing
# contacts, where both the open sky and the sky reflected by the snow disappear.
for mat_ao,dist,strength in [(snow,.21,.69),(ice,.18,.50),(mud,.13,.54)]:
 n=mat_ao.node_tree.nodes;l=mat_ao.node_tree.links;bs=n['Principled BSDF']
 albedo=bs.inputs['Base Color'].links[0].from_socket
 ao=n.new('ShaderNodeAmbientOcclusion');ao.inputs['Distance'].default_value=dist;ao.samples=8
 mx=n.new('ShaderNodeMixRGB');mx.blend_type='MULTIPLY';mx.inputs[0].default_value=strength;l.new(albedo,mx.inputs[1]);l.new(ao.outputs['Color'],mx.inputs[2]);l.new(mx.outputs[0],bs.inputs['Base Color'])
def ridge(x,y):return .031*sin(x*1.4+y*1.9)+.015*sin(3.0*x-2.5*y)+.008*sin(6*x+4*y)
def block(name,center,dim,mat,c,wear=.035,top=None,tilt=0):
 w,d,h=dim;rr=min(w,d)*.12
 corners=[(-w/2+rr,-d/2),(w/2-rr,-d/2),(w/2,-d/2+rr),(w/2,d/2-rr),(w/2-rr,d/2),(-w/2+rr,d/2),(-w/2,d/2-rr),(-w/2,-d/2+rr)]
 zbe=min(wear,h*.2);vs=[]
 for z,scal in [(-h/2,.975),(-h/2+zbe,1),(h/2-zbe,1),(h/2,.969)]:
  for x,y in corners:vs.append((x*scal+rng.uniform(-1,1)*min(wear*.4,w*.025),y*scal+rng.uniform(-1,1)*min(wear*.32,d*.025),z+rng.uniform(-1,1)*zbe*.33))
 fs=[tuple(range(7,-1,-1))];inds=[0]
 for j in range(3):
  for i in range(8):
   k=(i+1)%8;fs.append((j*8+i,j*8+k,(j+1)*8+k,(j+1)*8+i));inds.append(0 if top is None or j<2 else int(rng.random()<.31))
 fs.append(tuple(range(24,32)));inds.append(int(top is not None))
 o=mesh(name,vs,fs,c,[mat]+([top] if top else []),inds);o.location=center;o.rotation_euler.z=tilt;return o
def beam(name,a,b,r,mat,c,sides=7):
 a,b=Vector(a),Vector(b);v=b-a;le=v.length;vs=[]
 for z,scal in [(0,1),(.055,1.04),(le*.64,.98),(le,.92)]:
  for k in range(sides):
   angle=k*2*pi/sides;rad=r*scal*(1+.04*sin(2.3*k));vs.append((rad*cos(angle),rad*sin(angle),z+(.03*sin(2*k) if z==le else 0)))
 fs=[tuple(range(sides-1,-1,-1))]
 for j in range(3):
  for k in range(sides):fs.append((j*sides+k,j*sides+(k+1)%sides,(j+1)*sides+(k+1)%sides,(j+1)*sides+k))
 fs.append(tuple(range(3*sides,4*sides)))
 o=mesh(name,vs,fs,c,[mat]);o.location=a;o.rotation_euler=v.to_track_quat('Z','Y').to_euler();return o
def grid(name,x0,x1,y0,y1,nx,ny,zfn,c,mats,materialfn=None,xyfn=None):
 vs=[];fs=[];inds=[]
 for j in range(ny+1):
  for i in range(nx+1):
   x=x0+(x1-x0)*i/nx;y=y0+(y1-y0)*j/ny
   a,b=xyfn(x,y) if xyfn else (x,y)
   vs.append((a,b,zfn(x,y)))
 for j in range(ny):
  for i in range(nx):
   a=j*(nx+1)+i;fs.append((a,a+1,a+nx+2,a+nx+1))
   inds.append(materialfn((i+.5)/nx,(j+.5)/ny) if materialfn else 0)
 o=mesh(name,vs,fs,c,mats,inds)
 for face in o.data.polygons:face.use_smooth=True
 return o
# Two irregular snowbanks flank the swept, greatly flattened floor.
hx,hy=-1.65,-2.36
def courtyard_z(x,y):
 # A swept hollow between the first stair and the hearth. The broad, continuous
 # leeward bed supports prone figures; the heat scar melts below the stone rim.
 native=-.105+ridge(x,y)+.11*(.5+.5*sin(x*.83-y*.20))**3
 flatness=exp(-(((x+1.10)/3.05)**4+((y+1.99)/1.21)**4))
 base=native*(1-flatness)+(-.065+ridge(x,y)*.18)*flatness
 r=((x-hx)/.60)**2+((y-hy)/.415)**2
 return base-.107*exp(-r*r*1.28)+.025*exp(-((r-1.64)/.53)**2)
def floor_material(u,v):
 x=-15+31*u;y=-8+26*v
 r=((x-hx)/.57)**2+((y-hy)/.39)**2
 if r<1.12:return 2
 return 2 if .38<u<.57 and .03<v<.28 and sin(u*33+v*29)+sin(v*41-u*23)>.38 else 0
# Use a nonuniform lattice to resolve footprints around the actors and the hearth.
# The perimeter is the same continuous mesh as the courtyard, with no overlay edge.
def axis_knots(lo,near0,near1,hi,coarse0,fine,coarse1):
 return [lo+(near0-lo)*i/coarse0 for i in range(coarse0)]+[near0+(near1-near0)*i/fine for i in range(fine)]+[near1+(hi-near1)*i/coarse1 for i in range(coarse1+1)]
xs=axis_knots(-15,-3.55,.8,16,28,114,37);ys=axis_knots(-8,-3.45,-.47,18,15,82,50)
vs=[(x,y,courtyard_z(x,y)) for y in ys for x in xs];fs=[];mi=[]
for j in range(len(ys)-1):
 for i in range(len(xs)-1):
  a=j*len(xs)+i;fs.append((a,a+1,a+len(xs)+1,a+len(xs)))
  mi.append(floor_material(((xs[i]+xs[i+1])/2+15)/31,((ys[j]+ys[j+1])/2+8)/26))
courtyard=mesh('Courtyard, wind eroded',vs,fs,land,[snow,ice,mud],mi)
for face in courtyard.data.polygons:face.use_smooth=True
ang=.56;sn=sin(ang);cs=cos(ang)
def P(s,l,z):return (.12+sn*s+cs*l,-.45+cs*s-sn*l,z)
yaw=-ang;run=.65;rise=.200
for i in range(16):
 s=i*run;top=(i+1)*rise-.035;half=2.60+.22*sin(.36*i)
 cuts=[-half];x=-half
 while x<half-.6:
  x+=rng.uniform(.78,1.53)
  if x<half-.40:cuts.append(x)
 cuts.append(half)
 for a,b in zip(cuts,cuts[1:]):
  block('Hand-laid stair nosing',P(s+.34,(a+b)/2,top-.245),(b-a-.013,.72,.49),rng.choice(stone),stairs,.044,tilt=yaw)
 # Taper the snow into each stone nose; let stone show through on the worn inside lane.
 def snow_top(sp,l):
  front=s+.015+.055*sin(l*1.7+i*.75)+.027*cos(l*3-i)
  w=max(0,min(1,(sp-front)/.23))
  crust=.013+.050*(.5+.5*sin(1.43*l+.78*i))+.026*(.5+.5*cos(l*2.2-i*.37))+.061*(abs(l)/half)**3
  return top-.044+w*(crust+.051)+.015*sin(4*sp+.78*l)+.012*cos(5*l-3*sp)
 def snow_x(sv,lv):return P(sv,lv,0)[:2]
 slab=grid('Swept snow pressed onto tread',s-.015,s+run+.02,-half+.022,half-.022,12,42,snow_top,stairs,[snow],xyfn=snow_x)
 solid=slab.modifiers.new('Snowbank depth down to the stones','SOLIDIFY');solid.thickness=.10;solid.offset=1
# Stretcher courses. The back wall recedes from the open gate deep into the left of frame.
def curtain(a,b,height,courses,name,crenels=True):
 a,b=Vector(a),Vector(b);direction=b-a;L=direction.length;v=direction.normalized();rot=math.atan2(v.y,v.x);base=a.z
 dz=height/courses
 for j in range(courses):
  u=0
  while u<L-.07:
   w=min(L-u,rng.uniform(.73,1.65) if u>.01 or j%2==0 else .48)
   pos=a+v*(u+w/2);pos.z=base+(j+.5)*dz
   block(name,tuple(pos),(max(.06,w-.017),.87+rng.uniform(-.028,.028),dz-.016),rng.choice(stone),arch,.05,snow if j==courses-1 else None,rot);u+=w
 if crenels:
  for i in range(int(L/1.50)):
   pos=a+v*(i*1.50+.48);pos.z=base+height+.35+rng.uniform(-.07,.04)
   block('Ice on a broken merlon',tuple(pos),(.78,.91,.79+rng.uniform(-.07,.06)),rng.choice(stone),arch,.07,snow,rot)
def snowdrift(name,center,radii,c):
 x,y,z=center;rx,ry,rz=radii; vs=[(x,y,z+rz)];fs=[]
 nr=4;ns=16
 for j in range(1,nr+1):
  a=(j/nr)*pi/2
  for k in range(ns):
   b=2*pi*k/ns;edge=1+.1*sin(3*b+x)+.052*cos(5*b+y)
   vs.append((x+rx*sin(a)*cos(b)*edge,y+ry*sin(a)*sin(b)*edge,z+rz*cos(a)+.022*sin(2*b)*sin(a)))
 for k in range(ns):fs.append((0,k+1,(k+1)%ns+1))
 for j in range(nr-1):
  for k in range(ns):
   a=1+j*ns+k;b=1+j*ns+(k+1)%ns;fs.append((a,a+ns,b+ns,b))
 o=mesh(name,vs,fs,c,[snow]);
 for face in o.data.polygons:face.use_smooth=True
 return o
for i in range(17):
 j=rng.randrange(16);sg=rng.choice([-1,1]);s0=j*run+rng.uniform(.34,.60);l=sg*rng.uniform(1.52,2.54)
 snowdrift('Lee drift against the side of the stair',P(s0,l,(j+1)*rise+.028),(rng.uniform(.19,.64),rng.uniform(.18,.42),rng.uniform(.05,.16)),stairs)
# Right/left jambs established relative to end of the stairs.
g=10.20;deck=16*rise
gateleft=Vector(P(g,-1.92,deck));gateright=Vector(P(g,1.94,deck))
def extwall(a,b,height):
 for j in range(2):
  pass
curtain((-15,10.8,-.10),(gateleft.x-.20,gateleft.y+.06,-.10),4.45,8,'Weathered curtain masonry')
curtain((gateright.x+.13,gateright.y,-.10),(11.5,12.3,-.10),7.55,13,'Eastern return')
for pos in [(-9.8,11.5),(-4.9,10.9)]:
 cx,cy=pos
 for side in range(4):
  pts=[(cx-1,cy-.89,0),(cx+1,cy-.89,0),(cx+1,cy+.89,0),(cx-1,cy+.89,0)]
  curtain(pts[side],pts[(side+1)%4],4.7 if cx< -7 else 4.98,11,'Curtain watch tower',False)
 for n in (0,1,2):block('Tower merlon',(cx-.8+n*.8,cy-.88,4.99 if cx< -7 else 5.3),(.48,.65,.62),stone[2],arch,.034,snow)
for sign in [-1,1]:
 for j in range(11):
  # Tall jambs, staggered larger stones at the spring line.
  h=.46; x=sign*(1.83+rng.uniform(-.035,.035));block('Splayed postern jamb',P(g,x,j*h+.23),(1.19+(j%2)*.14,1.65,h-.014),stone[(j+1)%4],arch,.05, snow if j in [6,10] else None,yaw)
 for i in range(2):
  block('Impost and drip course',P(g,sign*1.85,5.03+i*.16),(1.44+.06*i,1.90,.20),stone[i],arch,.035,snow if i==1 else None,yaw)
# Broken voussoirs. A few missing wedges leave the gate open to the weather.
for i in range(13):
 a=i*pi/13+.006;b=(i+1)*pi/13-.006
 if i in [6]:continue
 vs=[]
 for deep in [-.85,.86]:
  for t,r in [(a,1.34),(b,1.34),(b,2.20),(a,2.20)]:
   vs.append(P(g+deep,cos(t)*r,5.31+sin(t)*r))
 o=mesh('Arch voussoir in compression',vs,[(3,2,1,0),(4,5,6,7),(0,1,5,4),(3,7,6,2),(0,4,7,3),(1,2,6,5)],arch,[rng.choice(stone),snow],[0,0,0,1,0,0])
 bevel=o.modifiers.new('Worn arch arris','BEVEL');bevel.width=.025;bevel.segments=1
# Upright torn gate leaves; jagged plank ends silhouette the opening.
for sign in [-1,1]:
 for i in range(5):
  l=sign*(1.20-.085*i);s=g+(.28*i-.52);height=2.42+rng.uniform(-.46,.45)
  p=P(s,l,deck);beam('Split gate oak',p,P(s+.13,l+sign*.11,deck+height),.155,wood,arch,5)
 for h in [.48,1.68]:
  beam('Bent gate strap',P(g-.54,sign*1.20,deck+h),P(g+.76,sign*.80,deck+h-.12),.072,iron,arch,5)
grid('Snow on the passage behind the gate',g-.03,g+5,-2.7,2.7,12,12,lambda s,l:deck+.021+ridge(s,l)*.55,land,[snow],xyfn=lambda s,l:P(s,l,0)[:2])
for back in range(3):
 y=15+back*8
 def mz(x,t):
  peaks=[(-11,4.1),(-5.,5.6),(2.5,5.0),(9.2,4.3)]
  ht=max(h-abs(x-px)*.55 for px,h in peaks)+back*.8+.35*sin(x*1.7+back)+.29*sin(x*3)
  return -1+(ht+1)*t+.25*sin(x+t*7)
 grid('Far ridgeline',-23,22,0,1,78,6,mz,land,[mount,snow],lambda u,v: 1 if v>.75+.10*sin(u*23) else 0,xyfn=lambda x,t:(x,y+(1-t)*4))
# Collapsed firewood rack, split logs and snow-capped upright.
for xx,yy in [(-2.87,-.04),(-1.44,.50)]:
 beam('Broken fire rack upright',(xx,yy,courtyard_z(xx,yy)-.075),(xx-.20,yy+.13,1.38),.15,wood,fore,5)
 beam('Snow on gate timber',(xx-.20,yy+.13,1.34),(xx-.20,yy+.13,1.41),.145,snow,fore,5)
for z in [.31,.99]:
 beam('Fallen crossrail',(-3.11,.09,z+.25),(-1.54,.61,z-.08),.105,wood,fore,6)
 beam('Frozen ridge on crossrail',(-3.11,.09,z+.32),(-1.54,.61,z+.00),.051,snow,fore,6)
for i in range(13):
 x=-2.75+rng.random()*1.63;y=-.55+rng.random()*.96
 beam('Scattered split firewood',(x,y,courtyard_z(x,y)-.035),(x+rng.uniform(-.49,.31),y+rng.uniform(-.30,.3),rng.uniform(.20,.47)),rng.uniform(.075,.14),wood,fore,5)
exec(compile((D/'hearth_grounded.py').read_text(),str(D/'hearth_grounded.py'),'exec'))
# Loose fragments and packed snow lie across the tread edges and pile up around the timber.
for i in range(87):
 step=rng.randrange(0,15); lateral=rng.choice([-1,1])*rng.uniform(1.77,2.79)
 size=rng.uniform(.038,.28) if i%7 else rng.uniform(.28,.48)
 block('Ice-stained broken masonry',P(step*run+rng.uniform(.16,.59),lateral,(step+1)*rise+.048),(size,size*rng.uniform(.47,.91),size*rng.uniform(.34,.69)),rng.choice(stone),stairs,min(size*.19,.034),snow if i%3==0 else None,rng.uniform(-1,1))
for x,y,r in [(-2.64,-.51,.40),(-1.97,-.32,.47),(-2.30,-.13,.53),(-1.55,.41,.36),(-2.86,.32,.52)]:
 block('Fallen stone under the rack',(x,y,.08),(r*1.45,r,r*.66),rng.choice(stone),fore,.06,snow,rng.uniform(-.53,.72))
# Small splinters join the intact door leaves to the crumbling lintel.
for i in range(13):
 side=rng.choice([-1,1]);lat=side*rng.uniform(1.06,1.62);length=rng.uniform(.22,1.05)
 beam('Frosted jag at the lintel',P(g-.66,lat,5.94+rng.random()*.54),P(g-.62,lat*.96,5.89-length+.11*rng.random()),rng.uniform(.036,.076),wood,arch,4)
# Real mesh layers in moving local volume give the breached gate a pool of backlight.
def fogbank(name,center,extent,density,seed):
 bpy.ops.mesh.primitive_cube_add(size=1,location=center);o=bpy.context.object
 for link in list(o.users_collection):link.objects.unlink(o)
 air.objects.link(o);o.name=name;o.dimensions=extent
 m=bpy.data.materials.new(name);m.use_nodes=True;n=m.node_tree.nodes;l=m.node_tree.links;n.clear();out=n.new('ShaderNodeOutputMaterial');vol=n.new('ShaderNodeVolumePrincipled');vol.inputs['Color'].default_value=(.59,.68,.78,1);vol.inputs['Anisotropy'].default_value=.26
 tc=n.new('ShaderNodeTexCoord');sep=n.new('ShaderNodeSeparateXYZ');l.new(tc.outputs['Generated'],sep.inputs[0])
 tex=n.new('ShaderNodeTexNoise');tex.noise_dimensions='4D';tex.inputs['Scale'].default_value=2.3;tex.inputs['Detail'].default_value=3.;tex.inputs['W'].default_value=seed;tex.inputs['W'].keyframe_insert('default_value',frame=1);tex.inputs['W'].default_value=seed+.84;tex.inputs['W'].keyframe_insert('default_value',frame=138);l.new(tc.outputs['Generated'],tex.inputs[0])
 grad=n.new('ShaderNodeMath');grad.operation='SUBTRACT';grad.inputs[0].default_value=1;l.new(sep.outputs['Z'],grad.inputs[1]);blend=n.new('ShaderNodeMath');blend.operation='MULTIPLY';l.new(grad.outputs[0],blend.inputs[0]);l.new(tex.outputs[0],blend.inputs[1]);amp=n.new('ShaderNodeMath');amp.operation='MULTIPLY';amp.inputs[1].default_value=density;l.new(blend.outputs[0],amp.inputs[0]);l.new(amp.outputs[0],vol.inputs['Density']);l.new(vol.outputs['Volume'],out.inputs['Volume']);o.data.materials.append(m)
fogbank('Mist behind the gate',(2,14,4.3),(44,17,13),.26,1.)
fogbank('Low spindrift over stairs',(1.9,5.9,3.2),(24,8,4.3),.135,3.)
fogbank('Wind crossing the lower court',(-1,2.3,1.45),(24,10,3.5),.060,6.)
# Wind-driven flakes are thin, faceted chips at three depths in the camera frustum.
# Grouped motion layers move at different world speeds, so nearby flakes have greater optical flow.
flake=bpy.data.materials.new('Diffuse snow grains in the cold air');flake.use_nodes=True
flake.node_tree.nodes['Principled BSDF'].inputs['Base Color'].default_value=(.63,.71,.78,1)
flake.node_tree.nodes['Principled BSDF'].inputs['Roughness'].default_value=.95
flake.node_tree.nodes['Principled BSDF'].inputs['Emission Color'].default_value=(.56,.65,.72,1)
flake.node_tree.nodes['Principled BSDF'].inputs['Emission Strength'].default_value=.34
for layer,(count,ymin,ymax,extent,rad,travel) in enumerate([(840,-4.5,2.,12,.0032,5.3),(1610,.4,11.,17,.0052,6.4),(1750,7.,18.,22,.0055,7.7)]):
 vs=[];faces=[]
 for i in range(count):
  x=rng.uniform(-extent,extent)+travel*.45;y=rng.uniform(ymin,ymax);z=rng.uniform(-.2+1.4,10.5)
  r=rad*rng.uniform(.42,1.55);le=r*rng.uniform(1.25,4.1)
  base=len(vs)
  vs.extend([(x-le,y,z-.32*le),(x-r*.61,y-r*.22,z+r*.65),(x+le,y,z+.32*le),(x+r*.70,y+r*.28,z-r*.69)])
  faces.append((base,base+1,base+2,base+3))
 flakes=mesh('Airborne snow | '+str(layer),vs,faces,air,[flake]);flakes.location=(0,0,0);flakes.keyframe_insert('location',frame=1)
 flakes.location=(-travel,-.091*travel,-.26*travel);flakes.keyframe_insert('location',frame=138)
# Shape highlights with a cold sky, rim from the breach, then ember falloff.
def lamp(name,t,loc,power,col,sz,target=None):
 d=bpy.data.lights.new(name,t);d.energy=power;d.color=col;o=obj(name,d,air);o.location=loc
 if t=='AREA':d.shape='DISK';d.size=sz
 if t=='POINT':d.shadow_soft_size=sz
 if target:o.rotation_euler=(Vector(target)-o.location).to_track_quat('-Z','Y').to_euler()
 return o
sc.world=bpy.data.worlds.new('Overcast light at the northern breach');sc.world.use_nodes=True
back=sc.world.node_tree.nodes['Background'];back.inputs[0].default_value=(.43,.55,.69,1);back.inputs[1].default_value=.49
lamp('Blue open sky, left','AREA',(-6.5,-2.5,8.2),1520,(.77,.86,1),8.5,(1.5,4,1.6))
lamp('Snow glare through the breach','AREA',(3.5,13,8.2),2600,(.77,.89,1),6.,(2,4,.8))
lamp('Reflected snow at camera','AREA',(.8,-4,3.2),140,(.82,.84,.85),3.8,(-.3,1,.3))
lamp('Slumbering hearth','POINT',(hx,hy,.20),2.4,(1,.135,.018),.14)
# If present, use the two posed watchmen and the named soldiers as full mesh instances.
actors=D.parent/'actors.blend'
ref='--draft' in sys.argv
if actors.exists() and not ref:
 with bpy.data.libraries.load(str(actors),link=False) as (src,loaded):
  loaded.collections=[k for k in ['FallenNear','FallenStairs','GateSoldier'] if k in src.collections]
 libs={c.name:c for c in loaded.collections};assert len(libs)==3,libs
 def actor(k,name,loc,rot,scale):
  o=obj(name,None,fig);o.instance_type='COLLECTION';o.instance_collection=libs[k];o.location=loc;o.rotation_euler.z=rot;o.scale=(scale,)*3;return o
 actor('FallenNear','First watchman at the last hearth',(-.93,-1.87,-.032),-.07,1.30)
 actor('FallenStairs','Second watchman fallen on the stair',P(4.26,-.1,7*rise+.026),-ang,1.29)
 for i,(ss,l,scale) in enumerate([(10.81,-.26,1.04),(11.82,-.99,.98),(12.12,.76,1.01),(12.9,-.17,.94)]):
  a=actor('GateSoldier','Soldier in the fog %02d'%i,P(ss,l,deck+.022),-.28+.24*i,scale)
  a.keyframe_insert('location',frame=1);a.location.y-=.20/(1+i);a.location.x-=.065;a.keyframe_insert('location',frame=138)
elif not ref:
 raise ValueError('Missing fully posed watchmen')
if actors.exists() and not ref:
 exec(compile((D/'place_actors.py').read_text(),str(D/'place_actors.py'),'exec'))
# Architectural camera: slow push and restrained left-to-right shift from the hearth to the postern.
camd=bpy.data.cameras.new('36 mm gate from the hearth');camd.lens=32;camd.clip_end=150;cam=obj('Camera | fallen northern watch',camd,air);sc.camera=cam
for f,loc,target in [(1,(-.15,-6.17,.94),(-.06,4.55,1.105)),(138,(.02,-5.91,.98),(.105,4.55,1.19))]:
 cam.location=loc;cam.rotation_euler=(Vector(target)-cam.location).to_track_quat('-Z','Y').to_euler();cam.keyframe_insert('location',frame=f);cam.keyframe_insert('rotation_euler',frame=f)
sc.render.engine='CYCLES';sc.cycles.samples=12;sc.cycles.use_denoising=True
try:
 pref=bpy.context.preferences.addons['cycles'].preferences;pref.compute_device_type='METAL';pref.get_devices()
 for dev in pref.devices:dev.use=(dev.type=='METAL')
 sc.cycles.device='GPU'
except Exception:pass
sc.cycles.max_bounces=4;sc.cycles.volume_bounces=1;sc.render.use_persistent_data=True
sc.render.fps=24;sc.frame_start=1;sc.frame_end=138;sc.render.resolution_x=1920;sc.render.resolution_y=1200;sc.render.resolution_percentage=100
sc.view_settings.view_transform='AgX';sc.view_settings.look='AgX - Medium High Contrast';sc.view_settings.exposure=.05
sc.render.image_settings.file_format='JPEG';sc.render.image_settings.quality=95
sc.frame_set(72)
bpy.context.preferences.filepaths.save_version=0
if not ref:
 bpy.ops.file.pack_all();bpy.ops.wm.save_as_mainfile(filepath=str(D.parent/'northern_postern.blend'),compress=True)
sc.render.resolution_percentage=50;sc.cycles.device='CPU';sc.cycles.samples=11;sc.render.filepath=str(D/('blockout.jpg' if ref else 'posed.jpg'));bpy.ops.render.render(write_still=True)

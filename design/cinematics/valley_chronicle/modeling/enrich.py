# Shader and geometry enrichment for close photography.
def cloth_detail(m,color_hi,color_low,is_original=False,snow=True):
 n=m.node_tree.nodes;l=m.node_tree.links;bs=n.get('Principled BSDF')
 bs.inputs['Roughness'].default_value=.96
 bs.inputs['Sheen Weight'].default_value=.07
 bs.inputs['Sheen Roughness'].default_value=.84
 if 'Specular IOR Level' in bs.inputs:bs.inputs['Specular IOR Level'].default_value=.22
 tc=n.new('ShaderNodeTexCoord')
 def noise(scale,detail=4.):
  a=n.new('ShaderNodeTexNoise');a.inputs['Scale'].default_value=scale;a.inputs['Detail'].default_value=detail;a.inputs['Roughness'].default_value=.65;l.new(tc.outputs['Object'],a.inputs[0]);return a.outputs['Fac']
 def node(op,a,b):
  x=n.new('ShaderNodeMath');x.operation=op
  if isinstance(a,(float,int)):x.inputs[0].default_value=a
  else:l.new(a,x.inputs[0])
  if isinstance(b,(float,int)):x.inputs[1].default_value=b
  else:l.new(b,x.inputs[1])
  return x.outputs[0]
 def color_ramp(inn,low,hi,ea,eb):
  r=n.new('ShaderNodeValToRGB');e=r.color_ramp.elements;e[0].position=ea;e[1].position=eb;e[0].color=(*low,1);e[1].color=(*hi,1);l.new(inn,r.inputs[0]);return r.outputs[0]
 def mix(a,b,factor):
  m=n.new('ShaderNodeMixRGB');m.blend_type='MIX'
  if isinstance(factor,(float,int)):m.inputs[0].default_value=factor
  else:l.new(factor,m.inputs[0])
  l.new(a,m.inputs[1]);l.new(b,m.inputs[2]);return m.outputs[0]
 fl=noise(190,2.7);macro=noise(11.5,4.0);fine=noise(800.,2.)
 dial=node('ADD',node('MULTIPLY',fl,.72),node('MULTIPLY',macro,.28))
 pigment=color_ramp(dial,color_low,color_hi,.27,.72)
 if is_original and bs.inputs['Base Color'].links:
  pigment=mix(bs.inputs['Base Color'].links[0].from_socket,pigment,.68)
 if snow:
  # Patchy accumulation favors upper-facing fabric near the back and shoulder.
  q=n.new('ShaderNodeNewGeometry');sep=n.new('ShaderNodeSeparateXYZ');l.new(q.outputs['Normal'],sep.inputs[0])
  cv=n.new('ShaderNodeVectorMath');cv.operation='DISTANCE';l.new(tc.outputs['Object'],cv.inputs[0]);cv.inputs[1].default_value=(-.14,.06,.34)
  catch=node('MULTIPLY',node('SUBTRACT',.70,cv.outputs['Value']),.34)
  frost=node('ADD',node('ADD',node('MULTIPLY',noise(21.0),.61),node('MULTIPLY',noise(80.,3),.26)),node('MULTIPLY',fine,.13))
  frost=node('ADD',frost,node('MULTIPLY',sep.outputs['Z'],.16));frost=node('ADD',frost,catch)
  edge=node('MULTIPLY',node('SUBTRACT',frost,.843),13.5)
  clip=n.new('ShaderNodeClamp');l.new(edge,clip.inputs[0])
  snow_color=color_ramp(fine,(.32,.34,.34),(.60,.63,.65),.29,.74)
  pigment=mix(pigment,snow_color,clip.outputs[0])
 l.new(pigment,bs.inputs['Base Color'])
 # Wool warp crossing the finer linen. The optical-scale tan fibers are in the albedo as well as relief.
 wv=n.new('ShaderNodeTexWave');wv.wave_type='BANDS';wv.bands_direction='DIAGONAL';wv.inputs['Scale'].default_value=410.;wv.inputs['Distortion'].default_value=5.4;wv.inputs['Detail Scale'].default_value=.8;l.new(tc.outputs['Object'],wv.inputs[0])
 bump=n.new('ShaderNodeBump');bump.inputs['Strength'].default_value=.28;bump.inputs['Distance'].default_value=.0016
 height=node('ADD',node('MULTIPLY',wv.outputs['Fac'],.33),node('MULTIPLY',fine,.67));l.new(height,bump.inputs['Height'])
 if bs.inputs['Normal'].links:l.new(bs.inputs['Normal'].links[0].from_socket,bump.inputs['Normal'])
 l.new(bump.outputs[0],bs.inputs['Normal'])
def enrich_base_materials():
 for i,m in enumerate(mantles):
  cloth_detail(m,[(.076,.072,.067),(.067,.093,.117)][i],[(.010,.012,.014),(.012,.021,.031)][i])
 for nm,low,high in [('Spruce wool',(.031,.041,.043),(.080,.096,.093)),('Weathered umber wool',(.038,.037,.033),(.120,.107,.087)),('Blue grey serge',(.034,.043,.05),(.132,.142,.148))]:
  m=bpy.data.materials.get(nm)
  if m:cloth_detail(m,high,low,True,False)
 # Folded, lightly scuffed leather at the cuffs and along the welt.
 for m in (mit,cuff):
  n=m.node_tree.nodes;l=m.node_tree.links;bs=n.get('Principled BSDF')
  tc=n.new('ShaderNodeTexCoord');nr=n.new('ShaderNodeTexNoise');nr.inputs['Scale'].default_value=145.;nr.inputs['Detail'].default_value=3.;l.new(tc.outputs['Object'],nr.inputs[0])
  ra=n.new('ShaderNodeValToRGB');e=ra.color_ramp.elements;e[0].position=.30;e[1].position=.73;e[0].color=(.039,.028,.022,1);e[1].color=(.163,.111,.074,1);l.new(nr.outputs[0],ra.inputs[0]);l.new(ra.outputs[0],bs.inputs['Base Color'])
def nap_and_darns(pts,near):
 nx,ny,_=pts.shape;rng=random.Random(1902 if near else 1961)
 def surface(t,v):
  t=np.clip(t,0,.99999)*(nx-1);v=np.clip(v,0,.99999)*(ny-1);i,j=int(t),int(v);a,b=t-i,v-j
  return Vector((1-a)*(1-b)*pts[i,j]+a*(1-b)*pts[i+1,j]+(1-a)*b*pts[i,j+1]+a*b*pts[i+1,j+1])
 vs=[];fs=[];idx=[]
 # Small clumps of hooked nap lie along the natural nap of the coat. Larger worn tufts are concentrated on the shoulder seam.
 for k in range(5200):
  if k<2600:t=rng.uniform(.04,.35);vv=rng.uniform(.04,.95)
  elif k<4100:t=rng.uniform(.20,.98);vv=rng.uniform(.12,.86)
  else:t=rng.uniform(.68,.97);vv=rng.choice([rng.uniform(.015,.16),rng.uniform(.86,.985)])
  s=surface(t,vv);s.z+=.0015
  ln=rng.uniform(.0029,.010)*(.75+.6*(t<.35));stem=Vector((-ln,rng.uniform(-.0033,.0033),rng.uniform(.001,.0042)));wd=rng.uniform(.00045,.0015)
  s1=s+stem*.5+Vector((.001,rng.uniform(-.001,.001),rng.uniform(.0005,.002)));j=len(vs);vs.extend([tuple(s+Vector((0,wd,0))),tuple(s-Vector((0,wd,0))),tuple(s1),tuple(s+stem)]);fs.extend([(j,j+1,j+2),(j+1,j+3,j+2)])
  ind=rng.choices([0,1,2],[.46,.49,.05])[0];idx.extend([ind,ind])
 ob=geo('Raised nap and living wool fibers on mantle ridges',vs,fs,[fur[0],mantles[1],fur[1]])
 for poly,j in zip(ob.data.polygons,idx):poly.material_index=j
 # Old shoulder repair: ladder of cross stitches following the physical cloth ridges in their local parametrisation.
 for i in range(20):
  v=.18+i*.024;t=.199+.009*math.sin(v*8);a=surface(t,v);b=surface(t+.013,v+.009)
  a.z+=.003;b.z+=.003;mid=(a+b)*.5+Vector((0,0,.0019));tube('Cross darn on napped mantel', [a,mid,b],[.0008,.0013,.0008],fur[1],4)

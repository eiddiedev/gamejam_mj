"""Build the spent northern hearth against its actual courtyard height.

Execute in build_fort.py's global namespace after courtyard_z and the material,
mesh and fore helpers exist. hx, hy and hearth_contact_report are left available.
"""
def _build_spent_hearth(cx, cy):
    import math, random
    from mathutils import Vector
    from mathutils.bvhtree import BVHTree
    from statistics import mean

    rr = random.Random(87402)
    tau = 2*math.pi
    ca, sa = math.cos, math.sin
    ash = buildmat('Dead hearth / pale flecks in black wood ash',
                   ((.017,.019,.021),(.108,.104,.095)),12,.53,.97,.0045)
    basalt = buildmat('Hearth / wet, smoke-dark split schist',
                      ((.036,.031,.028),(.145,.123,.105)),14,.64,.94,.009,rock=True)
    smoked = buildmat('Hearth / sooted inward shoulders',
                      ((.014,.012,.012),(.079,.067,.060)),19,.53,.97,.006,rock=True)
    frost = buildmat('Hearth / sifted outer frost',
                     ((.22,.259,.268),(.51,.56,.55)),19,.32,.91,.003)
    heart = buildmat('Narrow red interior of a spent ember',
                     ((.174,.011,.001),(.37,.034,.0025)),19,.18,.99,.001)
    sh=heart.node_tree.nodes.get('Principled BSDF')
    sh.inputs['Emission Color'].default_value=(.97,.059,.004,1.)
    sh.inputs['Emission Strength'].default_value=2.15
    whiteheart=buildmat('Hearth / tiny honey-red hot fracture',
                        ((.30,.018,.002),(.64,.063,.004)),21,.15,.9,.001)
    sh=whiteheart.node_tree.nodes.get('Principled BSDF')
    sh.inputs['Emission Color'].default_value=(1.,.193,.009,1.)
    sh.inputs['Emission Strength'].default_value=3.4
    info={'ring_stones':0,'charcoal_pieces':0,'glowing_fissures':0,
          'minimum_stone_embed_m':100.,'minimum_coal_embed_m':100.,
          'lowest_top_exposure_m':100.,'ash_contact_samples':0}
    def polygon_tests(outline):
        # Sample the complete footprint using barycentric fan triangles.
        mx=mean(v[0] for v in outline); my=mean(v[1] for v in outline)
        for a,b in zip(outline,outline[1:]+outline[:1]):
            for k in range(12):
                for l in range(12-k):
                    u=k/11;v=l/11
                    yield (mx*(1-u-v)+a[0]*u+b[0]*v,
                           my*(1-u-v)+a[1]*u+b[1]*v)
    def stone_xy(a,r):
        # Shared variable widths and rough fracture angles give the ring a worn oval footprint.
        return (cx+r*(.631+.017*sa(3*a+.31)+.018*sa(5*a))*ca(a),
                cy+r*(.440+.014*ca(4*a-.58))*sa(a))
    joints=[i*tau/10.0+rr.uniform(-.065,.065) for i in range(10)]
    for i,a0 in enumerate(joints):
        a1=joints[(i+1)%10]+(tau if i==9 else 0.)
        a0+=.016;a1-=.018
        if i==6:a1-=.11
        if i==7:a0+=.20;a1-=.085
        if i==8:a0+=.14
        inner=rr.uniform(.619,.690);outer=rr.uniform(.986,1.055)
        # Six exterior vertices and four inner ones. The inner arc is traversed backwards.
        outline=[stone_xy(a0+.027,inner+.045),stone_xy(a0,outer-.112),
                 stone_xy(a0+.04,outer-.028),stone_xy(a0+(a1-a0)*.41,outer),
                 stone_xy(a1-.051,outer-.017),stone_xy(a1,outer-.077),
                 stone_xy(a1-.013,inner+.076),stone_xy(a1-.058,inner),
                 stone_xy(a0+(a1-a0)*.59,inner-.012),stone_xy(a0+.051,inner+.011)]
        mx=mean(p[0] for p in outline);my=mean(p[1] for p in outline)
        samples=[courtyard_z(x,y) for x,y in polygon_tests(outline)]
        # A shared low bottom below the lowest height across the stone footprint
        # prevents air openings even around the inner lip of the melted basin.
        bottom=min(samples)-rr.uniform(.050,.066)
        cap=rr.uniform(.080,.135) if i not in (1,7) else rr.uniform(.057,.079)
        top=max(samples)+cap
        leanx,leany=rr.uniform(-.109,.08),rr.uniform(-.105,.075)
        top_z=[top+leanx*(x-mx)+leany*(y-my)+rr.uniform(-.011,.013) for x,y in outline]
        if i in (6,7,8,9):
            # The fire tender has worn the near lip down. The two broken stones
            # open a sightline into the raked-out ash instead of a ring of blocks.
            remaining={6:.038,7:.019,8:.023,9:.047}[i]
            top_z=[courtyard_z(mx+(x-mx)*.844,my+(y-my)*.844)+remaining+
                   .012*(j in (1,2,3,4))+.0045*sa(2.2*j+i)
                   for j,(x,y) in enumerate(outline)]
            top=mean(top_z)
        vs=[];fs=[];idx=[];n=len(outline)
        for layer in range(4):
            scale=[.942,1.,.987,.844][layer]
            for (x,y),z in zip(outline,top_z):
                vv=bottom if layer==0 else (bottom+.049 if layer==1 else z-(.022 if layer==2 else 0))
                vs.append((mx+(x-mx)*scale,my+(y-my)*scale,vv))
        fs.append(tuple(range(n-1,-1,-1)));idx.append(0)
        for layer in range(3):
            for j in range(n):
                l=(j+1)%n
                fs.append((layer*n+j,layer*n+l,(layer+1)*n+l,(layer+1)*n+j))
                idx.append(1 if j>=7 else 0)
        # Frost touches only the outboard top lip. The snuffed working face is sooted.
        mid=len(vs);vs.append((mx,my,top+.006))
        for j in range(n):
            fs.append((3*n+j,3*n+(j+1)%n,mid))
            idx.append(2 if (j in (2,3) and i in (0,2,3,4,5,8)) else (1 if j in (7,8) else 0))
        o=mesh('Fire-worn grounded schist %02d'%(i+1),vs,fs,fore,[basalt,smoked,frost],idx)
        o['min_embed_m']=min(samples)-bottom
        o['min_exposed_cap_m']=min(z-courtyard_z(mx+(x-mx)*.844,my+(y-my)*.844) for z,(x,y) in zip(top_z,outline))
        assert o['min_embed_m']>.045 and o['min_exposed_cap_m']>.009
        info['ring_stones']+=1;info['minimum_stone_embed_m']=min(info['minimum_stone_embed_m'],o['min_embed_m'])
        info['lowest_top_exposure_m']=min(info['lowest_top_exposure_m'],o['min_exposed_cap_m'])
    # The ash follows the actual melted ground. Dense triangulation keeps its curled
    # edge buried, and provides the exact support surface for the coal below.
    ns=76;nr=10;av=[(cx,cy,courtyard_z(cx,cy)+.027)]
    af=[];ai=[]
    for j in range(1,nr+1):
        u=j/nr
        for i in range(ns):
            th=tau*i/ns
            edge=1+.037*sa(5*th+.7)+.017*sa(9*th)
            x=cx+.530*u*edge*ca(th);y=cy+.372*u*edge*sa(th)
            height=.005+.022*(1-u*u)+.005*sa(20*x+11*y)*(.1+.9*u)*(1-u)
            if j==nr:height=-.009
            av.append((x,y,courtyard_z(x,y)+height))
        ring=1+(j-1)*ns
        for i in range(ns):
            k=(i+1)%ns
            if j==1:af.append((0,ring+i,ring+k));ai.append(0)
            else:
                a=ring-ns+i;b=ring-ns+k;c=ring+k;d=ring+i
                af.extend([(a,d,c),(a,c,b)]);ai.extend([0,0])
    ash_obj=mesh('Dished ash, buried rim, no air gap',av,af,fore,[ash],ai)
    for f in ash_obj.data.polygons:f.use_smooth=True
    support=BVHTree.FromPolygons(av,af,all_triangles=True)
    def ash_z(x,y):
        hit=support.ray_cast(Vector((x,y,2.)),Vector((0,0,-1.)),5.)[0]
        assert hit is not None,(x,y)
        return hit.z
    # Split billets are placed once; small fragments occupy the gaps without forming
    # a free-standing heap. Add fissures to actual charcoal top triangles by raycast.
    lumps=[(-.046,-.202,.512,.128,.19,True),(.023,.077,.43,.116,.24,True),
           (.188,-.116,.245,.082,.52,True),(-.225,.088,.209,.078,-.58,False),
           (.143,-.18,.258,.076,-.77,True),(.271,.064,.104,.064,.66,False),
           (-.222,-.137,.094,.057,-.31,False),(.10,.166,.11,.052,.47,False),
           (-.345,-.021,.10,.066,1.04,False),(-.081,.179,.114,.050,-.17,False),
           (.264,-.021,.084,.052,-.79,False),(-.276,.137,.071,.045,.28,False),
           (-.026,-.011,.179,.069,-.60,True),(.130,-.186,.071,.038,.89,False)]
    for n,(xoff,yoff,length,width,ang,live) in enumerate(lumps):
        mx,my=cx+xoff,cy+yoff
        def xy(u,v):
            xx=u*length;yy=v*width
            return mx+ca(ang)*xx-sa(ang)*yy,my+sa(ang)*xx+ca(ang)*yy
        uv=[(-.50,-.23),(-.349,-.49),(.306,-.48),(.482,-.24),(.49,.195),(.323,.469),(-.319,.506),(-.474,.256)]
        outline=[xy(u,v) for u,v in uv]
        floor=[ash_z(x,y) for x,y in polygon_tests(outline)]
        info['ash_contact_samples']+=len(floor)
        base=min(floor)-.017
        # Old oak chars down into thin oblongs; keep their tops near the ash, never
        # perched on an arbitrary world Z. All bottom faces are below the grey bed.
        roof=max(floor)+width*rr.uniform(.31,.49)
        vv=[(x,y,base) for x,y in outline];ff=[tuple(range(7,-1,-1))]
        for j,(u,v) in enumerate(uv):
            x,y=xy(u*.91,v*.76);vv.append((x,y,roof+rr.uniform(-.006,.003)))
            ff.append((j,(j+1)%8,8+(j+1)%8,8+j))
        x,y=xy(-.18,.03);vv.append((x,y,roof+.009))
        x,y=xy(.24,-.02);vv.append((x,y,roof+.010))
        # Two ridges divide each split, giving the fracture an actual supporting face.
        for face in [(8,9,16),(9,10,17),(9,17,16),(10,11,17),(11,12,17),
                     (12,13,17),(13,14,16),(13,16,17),(14,15,16),(15,8,16)]:ff.append(face)
        o=mesh('Spent oak split %02d'%(n+1),vv,ff,fore,[char])
        o['below_ash_m']=min(floor)-base
        assert o['below_ash_m']>=.016
        info['charcoal_pieces']+=1;info['minimum_coal_embed_m']=min(info['minimum_coal_embed_m'],o['below_ash_m'])
        if not live:continue
        topfaces=ff[-10:]
        surface=BVHTree.FromPolygons(vv,topfaces,all_triangles=True)
        def fixed(pt,lift=.00060):
            hit=surface.ray_cast(Vector((pt[0],pt[1],2.)),Vector((0,0,-1.)),5.)[0]
            assert hit is not None
            return (pt[0],pt[1],hit.z+lift)
        for branch in range(2):
            pts=[(-.335,-.07),(-.236,.07),(-.165,.015),(-.085,.141),(.002,.090),(.104,.177),(.204,.08),(.325,.15)]
            if branch:pts=[(-.080,.14),(-.035,.045),(.004,-.021),(.09,-.09)]
            rv=[];rf=[];mi=[]
            for j,(u,v) in enumerate(pts):
                fade=1-abs((j+.15)/(len(pts)-.7)*2-1)
                wid=(.014+(.144 if n in (0,4) else .092)*max(0,fade))*(.72 if branch else 1)
                rv.extend([fixed(xy(u,v-wid)),fixed(xy(u,v+wid))])
                if j:rf.append((2*j-2,2*j,2*j+1,2*j-1));mi.append(int(j in (3,4,5) and n in (0,2,4) and not branch))
            mesh('Heat in checks of split %02d.%d'%(n+1,branch+1),rv,rf,fore,[heart,whiteheart],mi)
            info['glowing_fissures']+=1
    return info

hx,hy=-1.65,-2.36
hearth_contact_report=_build_spent_hearth(hx,hy)
print('Hearth actual-ground attachment:',hearth_contact_report,flush=True)

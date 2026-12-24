import bpy, math, os, json
from mathutils import Vector, Matrix
from math import sin,cos,pi
OUT=os.path.dirname(os.path.abspath(__file__))
MODELS=os.path.join(OUT,'models'); RENDERS=os.path.join(OUT,'renders')
os.makedirs(MODELS,exist_ok=True); os.makedirs(RENDERS,exist_ok=True)

def rgb(s):
    a=[int(s[i:i+2],16)/255 for i in (0,2,4)]
    return tuple(v/12.92 if v<=.04045 else ((v+.055)/1.055)**2.4 for v in a)

def mat(name,h,metal=0,rough=.7):
    m=bpy.data.materials.new(name); m.diffuse_color=(*rgb(h),1); m.use_nodes=True
    p=m.node_tree.nodes.get('Principled BSDF'); p.inputs['Base Color'].default_value=m.diffuse_color; p.inputs['Metallic'].default_value=metal;p.inputs['Roughness'].default_value=rough
    return m
C={}
def palette():
    for name,h,metal,rough in [('concrete','b4b9b4',0,.82),('slab','8f9692',0,.86),('dark','37434a',.18,.62),('white','e7e9e3',.05,.45),('wall','b8c7c7',0,.72),('blue','386f83',.25,.43),('roof','5f7986',.3,.5),('glass','315560',.25,.27),('frame','c6d0c9',.3,.42),('metal','969e9f',.55,.43),('steel','56666b',.58,.4),('yellow','f0bb49',.16,.52),('red','b75648',.2,.52),('pipe','577e91',.2,.47),('water','417f88',.1,.25),('sewage','697d55',.03,.39),('soil','879b69',0,.96),('road','555e5e',0,.84),('grass','78945c',0,.97),('sand','acac83',0,.95),('river','3f818b',.1,.25),('bush','567a45',0,.9),('black','253331',.1,.78),('light','f3d9a2',0,.45),('rust','8e7260',.2,.64)]:C[name]=mat(name,h,metal,rough)

def assign(o,m):o.data.materials.append(C[m]);return o

def bevel(o,b):
    if b>0:
        mod=o.modifiers.new('edge bevel','BEVEL');mod.width=b;mod.segments=1
        norm=o.modifiers.new('weighted normals','WEIGHTED_NORMAL');norm.keep_sharp=True
    return o

def box(name,xyz,dim,m,b=.06,rot=0):
    bpy.ops.mesh.primitive_cube_add(size=1,location=xyz);o=bpy.context.object;o.name=name;o.dimensions=dim; o.rotation_euler.z=rot
    bpy.ops.object.transform_apply(location=False,rotation=False,scale=True);assign(o,m);return bevel(o,b)

def cyl(name,xyz,r,dep,m,r2=None,n=24,axis=None):
    bpy.ops.mesh.primitive_cone_add(vertices=n,radius1=r,radius2=r if r2 is None else r2,depth=dep,location=xyz);o=bpy.context.object;o.name=name
    if axis is not None:o.rotation_euler=Vector(axis).to_track_quat('Z','Y').to_euler()
    assign(o,m)
    for p in o.data.polygons:p.use_smooth=len(p.vertices)==4
    return o

def pipe(name,a,b,r,m='pipe',n=16):
    a,b=Vector(a),Vector(b);return cyl(name,(a+b)/2,r,(b-a).length,m,n=n,axis=b-a)

def elbowpath(name,pts,r,m='pipe'):
    for i,(a,b) in enumerate(zip(pts[:-1],pts[1:])):pipe(name+str(i),a,b,r,m)
    for p in pts[1:-1]:
        bpy.ops.mesh.primitive_uv_sphere_add(segments=12,ring_count=6,radius=r,location=p);assign(bpy.context.object,m)

def ring(name,pos,outer,inner,h,m,n=48):
    vs=[];faces=[]
    for z,r in [(pos[2]-h/2,outer),(pos[2]+h/2,outer),(pos[2]+h/2,inner),(pos[2]-h/2,inner)]:
        vs.extend([(pos[0]+r*cos(i*2*pi/n),pos[1]+r*sin(i*2*pi/n),z) for i in range(n)])
    for j in range(4):
        k=(j+1)%4
        for i in range(n):q=(i+1)%n;faces.append((j*n+i,j*n+q,k*n+q,k*n+i))
    me=bpy.data.meshes.new(name);me.from_pydata(vs,[],faces);me.update();o=bpy.data.objects.new(name,me);bpy.context.collection.objects.link(o);assign(o,m);return o

def pad(w,d):
    box('concrete foundation',(0,0,-.24),(w,d,.48),'concrete',.15)
    box('paved surface',(0,0,.045),(w-.5,d-.5,.12),'slab',.08)

def rail(a,b,z=1.2,spacing=2.2):
    a,b=Vector(a),Vector(b);v=b-a;steps=max(1,math.ceil(v.length/spacing))
    for i in range(steps+1):
        p=a+v*i/steps;pipe('rail bollard',(p.x,p.y,p.z),(p.x,p.y,p.z+z),.055,'yellow',8)
    for f in (.54,1):pipe('rail guard',a+Vector((0,0,z*f)),b+Vector((0,0,z*f)),.046,'yellow',8)

def fence(a,b,spacing=3):
    a,b=Vector(a),Vector(b);v=b-a;steps=max(1,math.ceil(v.length/spacing))
    for i in range(steps+1):
        p=a+v*i/steps;pipe('steel fence post',p,p+Vector((0,0,2)),.075,'steel',8)
    for z in (.3,1.05,1.85):pipe('fence rail',a+Vector((0,0,z)),b+Vector((0,0,z)),.035,'steel',8)
    # deliberately open bars so the phone-scale silhouette stays clean
    for i in range(steps*3):
        p=a+v*(i+.5)/(steps*3);pipe('fence picket',p+Vector((0,0,.25)),p+Vector((0,0,1.85)),.018,'metal',6)

def building(name,x,y,w,d,h,body='wall',roof='roof'):
    b=.15
    box(name+' wall',(x,y,h/2+.15),(w,d,h),body,b)
    box(name+' concrete plinth',(x,y,.21),(w+.35,d+.35,.42),'concrete',.05)
    box(name+' roof',(x,y,h+.32),(w+.65,d+.65,.4),roof,.1)
    box(name+' fascia',(x,y,h+.12),(w+.5,d+.5,.18),'dark',.03)
    # blue horizontal cladding band
    box(name+' side band',(x+w/2+.018,y,h-.55),(.06,d,.57),'blue',.01)
    box(name+' front band',(x,y-d/2-.018,h-.55),(w,.06,.57),'blue',.01)
    for i in range(max(1,int(w/4))):
        xx=x-w/2+(i+.5)*w/max(1,int(w/4));zz=h*.59
        box('window frame',(xx,y-d/2-.046,zz),(min(2.2,w*.28),.14,1.1),'frame',.03)
        box('glazing',(xx,y-d/2-.13,zz),(min(1.94,w*.25),.045,.83),'glass',.01)
    for i in range(max(1,int(d/4))):
        yy=y-d/2+(i+.5)*d/max(1,int(d/4));zz=h*.59
        box('window frame',(x+w/2+.045,yy,zz),(.14,1.95,1.08),'frame',.03)
        box('glazing',(x+w/2+.125,yy,zz),(.045,1.69,.82),'glass',.01)
    return h+.52

def door(x,y,w=2.1,h=2.6):
    box('service entry',(x,y,h/2+.14),(w,.17,h),'dark',.04);box('entry lintel',(x,y-.14,h+.19),(w+.45,.7,.16),'white',.03)
    box('entry step',(x,y-.55,.19),(w+.45,1.1,.32),'concrete',.03)

def shutter(x,y,w=3.3,h=3.35):
    box('roller shutter',(x,y,h/2+.17),(w,.18,h),'steel',.035)
    for i in range(8):box('shutter seam',(x,y-.1,.2+h*(i+.5)/8),(w*.96,.018,.026),'dark',0)

def louvers(x,y,z,w,h,side=False):
    box('ventilator frame',(x,y,z),(.15,w,h) if side else (w,.15,h),'dark',.025)
    for i in range(6):box('louver',(x+.1,y,z-h/2+(i+.5)*h/6),(.06,w*.9,.07),'metal',0) if side else box('louver',(x,y-.1,z-h/2+(i+.5)*h/6),(w*.9,.06,.07),'metal',0)

def skidpump(x,y,z=0,scale=1):
    box('pump skid',(x,y,z+.16),(3.4*scale,1.5*scale,.32),'dark',.07)
    cyl('electric motor',(x-.55*scale,y,z+.8*scale),.52*scale,1.5*scale,'blue',n=16,axis=(1,0,0))
    for k in range(6):cyl('motor cooling fin',(x-1.16*scale+k*.2*scale,y,z+.8*scale),.56*scale,.055*scale,'steel',n=12,axis=(1,0,0))
    cyl('pump volute',(x+.72*scale,y,z+.78*scale),.72*scale,.67*scale,'pipe',n=20,axis=(0,1,0));cyl('flange',(x+.72*scale,y-.45*scale,z+.78*scale),.42*scale,.19*scale,'metal',axis=(0,1,0),n=16)
    cyl('discharge neck',(x+.72*scale,y,z+1.42*scale),.28*scale,.67*scale,'pipe',n=14)
    cyl('top flange',(x+.72*scale,y,z+1.74*scale),.41*scale,.13*scale,'metal',n=16)

def tank_horizontal(x,y,z,r,length):
    cyl('diesel tank',(x,y,z),r,length,'metal',n=24,axis=(0,1,0))
    for end in (-1,1):
        cyl('tank end cap',(x,y+end*length/2,z),r,.27,'steel',r2=r*.88,n=24,axis=(0,end,0))
    for yy in (y-length*.32,y+length*.32):
        box('tank saddle',(x,yy,z-r-.14),(r*1.5,.8,.55),'concrete',.06)
        cyl('tank band',(x,yy,z),r+.04,.16,'dark',n=24,axis=(0,1,0))
    cyl('fill hatch',(x,y,z+r+.16),.38,.32,'dark',n=16)

def make_wind():
    pad(19,16);cyl('tower base',(0,1,.36),3.3,.72,'concrete',n=32);cyl('tower bottom collar',(0,1,.89),1.65,.4,'steel',n=32)
    cyl('tapered tower',(0,1,25),1.48,48.2,'white',r2=.8,n=32)
    box('access door',(0,-.4,2.1),(1.03,.12,2.4),'steel',.05)
    box('generator nacelle',(0,1,49.1),(2.6,5.4,2.6),'white',.25)
    box('nacelle ventilation',(1.31,1.4,49.1),(.15,2.0,.9),'dark',.04)
    box('switch cabinet',(5,2,1.02),(2.6,1.7,2),'blue',.12)
    for xx in (-3,0,3):box('guard bollard',(xx,-5,.48),(.17,.17,.9),'yellow',.04)
    before=set(bpy.context.scene.objects)
    # Rotor faces the service side; local origin at hub; exported separately around this axis.
    hub=(0,-2,49.1)
    cyl('rotor hub',hub,1.32,1.7,'white',r2=.98,n=24,axis=(0,-1,0))
    for k in range(3):
        theta=2*pi*k/3 + .02;vs=[];fs=[]
        stations=[(0,1.28,.55),(2.6,1.7,.45),(6,2.1,.34),(12,1.62,.24),(19,.88,.14),(25,.25,.06),(27,.07,.035)]
        for length,w,t in stations:
            radial=Vector((sin(theta),0,cos(theta)));cross=Vector((cos(theta),0,-sin(theta)))
            for u,v in [(-.48,-.13),(-.27,.38),(.17,.5),(.5,.02),(.13,-.4),(-.28,-.46)]:
                p=Vector(hub)+radial*(length+1.05)+cross*(u*w+.015*length)+Vector((0,-v*t,0));vs.append(tuple(p))
        for j in range(len(stations)-1):
            for i in range(6):q=(i+1)%6;fs.append((j*6+i,j*6+q,(j+1)*6+q,(j+1)*6+i))
        fs.extend([(5,4,3,2,1,0),tuple(range((len(stations)-1)*6,len(stations)*6))]);me=bpy.data.meshes.new('blade');me.from_pydata(vs,[],fs);me.update();o=bpy.data.objects.new('turbine blade',me);bpy.context.collection.objects.link(o);assign(o,'white');o.data.materials.append(C['red']);
        for p in me.polygons:
            if p.index>=30 and p.index<36:p.material_index=1
    return (set(bpy.context.scene.objects)-before,hub)

def make_diesel():
    pad(43,32);building('generator hall',-6,3,23,16,7.3,'wall','roof')
    for x in (-12,-6,0):shutter(x,-5.09,4.1,4.1)
    for x in (-12,-6,0):
        box('rooftop air duct',(x,3,7.95),(3.8,2.4,.8),'metal',.13);box('air outlet',(x,3,8.4),(3.2,1.8,.14),'dark',.07)
        cyl('exhaust stack',(x,8,11),.46,7.1,'metal',n=20);cyl('exhaust red band',(x,8,13.6),.49,1.1,'red',n=20);cyl('stack rain cap',(x,8,14.65),.62,.18,'dark',n=20)
    box('fuel containment berm',(13,3,.4),(13,20,.65),'concrete',.2)
    for x in (10,16):tank_horizontal(x,4,2.4,1.85,12)
    elbowpath('fuel feed',[(10,-2,2.45),(10,-4,2.45),(10,-4,.5),(4,-4,.5)],.19,'yellow');elbowpath('fuel feed',[(16,-2,2.45),(16,-5,2.45),(16,-5,.6),(10,-5,.6)],.19,'yellow')
    building('control annex',10,-10,6,5,3.4);door(10,-12.6,1.35,2.25)
    # Compact outdoor transformer rack
    box('transformer foundation',(-13,-10,.25),(9,5,.4),'concrete',.1)
    for x in (-15,-11):
        box('transformer', (x,-10,1.65),(2.6,2.6,2.6),'steel',.1)
        for i in range(6):box('cooling fins',(x+1.4,-11+i*.4,1.55),(.35,.13,2.2),'metal',.01)
        for xx in (-.7,0,.7):cyl('insulator',(x+xx,-10,3.48),.21,1.2,'white',n=12)
    for a,b in [((-20.5,15,0),(20.5,15,0)),((20.5,15,0),(20.5,-15,0)),((-20.5,15,0),(-20.5,-15,0)),((-20.5,-15,0),(-5,-15,0)),((5,-15,0),(20.5,-15,0))]:fence(a,b)
    box('driveway',(0,-11,.13),(9,8,.13),'road',.05)

def make_intake():
    pad(19,17);box('river platform',(0,-7.8,-.3),(14,5.5,.65),'concrete',.12)
    for x in (-5,5):box('platform pile',(x,-9.4,-1.55),(1.1,1.1,2.7),'concrete',.1)
    building('intake control booth',-5,3.8,6,5,3.5);door(-5,1.23,1.25,2.15)
    for x in (0,4.8):
        skidpump(x,-2.4,scale=.95)
        elbowpath('river intake',[(x+.68,-2.85,.79),(x+.68,-5.4,.79),(x+.68,-5.4,-.8),(x+.68,-10.9,-.8)],.37,'pipe')
        cyl('screened inlet',(x+.68,-10.6,-.8),.65,.65,'metal',axis=(0,1,0),n=24)
        for xx in (-.38,-.19,0,.19,.38):pipe('screen bars',(x+.68+xx,-10.94,-1.15),(x+.68+xx,-10.94,-.43),.038,'dark',8)
        elbowpath('delivery main',[(x+.68,-2.4,1.65),(x+.68,-2.4,2.45),(x+.68,4.8,2.45),(x+.68,4.8,.5)],.28,'blue')
        for yy in (-.8,3.8):box('pipe support',(x+.68,yy,1.15),(.35,.45,2.3),'steel',.025)
    for nx in (-1.5,7.2):
        for yy in (-4.6,.7):box('shelter column',(nx,yy,2.1),(.27,.27,4.2),'steel',.04)
    box('pump shelter',(2.85,-1.95,4.27),(9.45,6.3,.34),'roof',.1)
    for yy in (-4.6,.7):box('shelter fascia',(2.85,yy,4.1),(9.4,.18,.45),'blue',.04)
    rail((-7,-9.9,.12),(-1.5,-9.9,.12));rail((6.4,-9.9,.12),(7,-9.9,.12));rail((-7,-9.9,.12),(-7,-6,.12));rail((7,-9.9,.12),(7,-6,.12))
    box('electrical cabinet',(7,5.3,1.1),(1.6,1.5,2.1),'blue',.07)

def make_house():
    pad(29,24);building('water pumping hall',-3.5,3,17,15,6.5);shutter(-6.8,-4.6,3.6,3.5);door(-.8,-4.6,1.6,2.4);louvers(-9.7,-4.61,5.15,3,1.1)
    for x in (-8,0):box('roof ventilator',(x,4,7.23),(2.8,2.4,.68),'metal',.09)
    # Pressurised clean water reservoir and valve cabinet
    cyl('reservoir plinth',(9,3,.31),4.4,.62,'concrete',n=40);cyl('clean water tank',(9,3,2.75),3.9,4.3,'blue',n=40);cyl('tank lid',(9,3,5.03),4.02,.32,'metal',r2=3.5,n=40);cyl('top access port',(9,3,5.31),.68,.24,'dark',n=20)
    for z in (1.05,4.25):ring('tank circumferential seam',(9,3,z),3.98,3.88,.12,'metal',40)
    for x in (4,9):skidpump(x,-6.7,scale=.87)
    elbowpath('pressure trunk',[(4.65,-6.7,1.65),(4.65,-6.7,2.5),(9,-6.7,2.5),(9,-1,2.5),(9,-1,3.35)],.34,'pipe')
    elbowpath('delivery trunk',[(9.65,-6.7,1.65),(9.65,-6.7,2.5),(12.4,-6.7,2.5),(12.4,-6.7,.55),(12.4,-10.5,.55)],.33,'blue')
    for x in (4,9):
        cyl('valve handwheel',(x+.65,-6.7,2.8),.38,.09,'red',n=16)
    rail((1.7,-9.8,.14),(13,-9.8,.14));rail((13,-9.8,.14),(13,-3,.14)); box('service drive',(-5,-8,.12),(8,6,.12),'road',.07)

def make_outfall():
    pad(23,13)
    box('concrete retaining sill',(0,-3.9,.1),(21,1.4,2.8),'concrete',.12)
    # 3 concrete discharge mouths protrude toward river with a genuinely open rim
    for x in (-6.3,0,6.3):
        box('channel base',(x,-6.2,-.78),(5.5,7.8,.55),'concrete',.1)
        box('channel side',(x-2.65,-6.2,-.05),(.45,7.8,1.8),'slab',.06);box('channel side',(x+2.65,-6.2,-.05),(.45,7.8,1.8),'slab',.06)
        o=ring('open outfall culvert',(0,0,0),1.45,1.05,2.25,'concrete',36);o.location=(x,-4.7,-.03);o.rotation_euler.x=pi/2
        # dark recessed end rather than closed cap at front
        cyl('recessed culvert interior',(x,-4.1,-.03),1.08,.07,'dark',n=32,axis=(0,1,0))
        box('effluent stream',(x,-8.2,-.45),(2.4,4.7,.055),'sewage',.22)
        for i in range(3):box('flow ripple',(x,-6.9-i*1.15,-.41),(1.8,.085,.024),'water',.02)
    building('inspection cabin',-5,2.4,5.2,4.2,3.25);door(-5,.2,1.25,2.1)
    for x in (0,5.8):box('inspection hatch',(x,2.2,.19),(3.1,2.5,.29),'steel',.12)
    rail((-10,-3.55,1.48),(10,-3.55,1.48));rail((-10,-3.55,1.48),(-10,-6,1.48));rail((10,-3.55,1.48),(10,-6,1.48))

def clarifier(x,y,r):
    cyl('clarifier slab',(x,y,.28),r+.5,.55,'concrete',n=48);ring('clarifier sidewall',(x,y,1.53),r,r-.48,2.6,'concrete',48);ring('clarifier edge',(x,y,2.88),r+.1,r-.5,.22,'metal',48);cyl('settling water',(x,y,2.42),r-.49,.08,'water',n=48)
    cyl('central drive',(x,y,2.9),.85,1.0,'blue',n=24)
    box('rotary bridge',(x,y,3.11),(r*1.84,.97,.22),'steel',.07);rail((x-r*.92,y-.43,3.22),(x+r*.92,y-.43,3.22),.85,2.6);rail((x-r*.92,y+.43,3.22),(x+r*.92,y+.43,3.22),.85,2.6)
    ring('central stilling well',(x,y,2.65),1.95,1.78,.55,'metal',24)

def basin(x,y,w,d):
    box('aeration tank base',(x,y,.25),(w,d,.5),'concrete',.08)
    for xx in (x-w/2+.22,x+w/2-.22):box('basin wall',(xx,y,1.53),(.44,d,2.65),'concrete',.05)
    for yy in (y-d/2+.22,y+d/2-.22):box('basin wall',(x,yy,1.53),(w,.44,2.65),'concrete',.05)
    box('process water',(x,y,2.35),(w-.94,d-.94,.07),'sewage',.03)
    for i in range(3):
        yy=y-d*.28+i*d*.28;pipe('aerator shaft',(x-w*.41,yy,2.48),(x+w*.41,yy,2.48),.15,'steel')
        for xx in (-w*.22,0,w*.22):cyl('aerator ring',(x+xx,yy,2.48),.58,.2,'metal',n=12,axis=(1,0,0))
    box('basin walk',(x,y,2.87),(1.1,d,.17),'steel',.03);rail((x-.48,y-d*.48,2.97),(x-.48,y+d*.48,2.97),.85)

def make_treatment():
    pad(59,45);clarifier(-13,8,10.1);clarifier(12,8,10.1);basin(-12,-10.2,21,13);basin(11,-10.2,20,13)
    building('treatment control',22,-5.4,8.5,10.8,5.2);door(22,-10.85,1.5,2.4)
    for x in (-25,-20):
        cyl('sludge vessel',(x,-16,2.0),1.8,3.6,'steel',n=24);cyl('sludge vessel lid',(x,-16,3.86),1.88,.25,'metal',r2=1.25,n=24)
    elbowpath('process manifold',[(-23,-1.5,.6),(-23,-1.5,1.5),(21,-1.5,1.5),(21,-1.5,.6)],.31,'pipe')
    for x in (-13,12):elbowpath('clarifier feed',[(x,-1.5,1.5),(x,2,1.5),(x,2,.55)],.3,'pipe')
    for x in (-12,11):elbowpath('aerator feed',[(x,-1.5,1.5),(x,-4,1.5),(x,-4,2.9)],.3,'blue')
    box('service road',(0,-19.2,.13),(44,4.3,.15),'road',.07)
    for a,b in [((-28.5,21.5,0),(28.5,21.5,0)),((28.5,21.5,0),(28.5,-21.5,0)),((-28.5,21.5,0),(-28.5,-21.5,0)),((-28.5,-21.5,0),(-6,-21.5,0)),((6,-21.5,0),(28.5,-21.5,0))]:fence(a,b,4)

# Export three mesh layers at most (rotor is separately animated in game).
def join_parts(objects,name,origin=(0,0,0)):
    objects=[o for o in objects if o.type=='MESH'];bpy.ops.object.select_all(action='DESELECT')
    for o in objects:
        bpy.context.view_layer.objects.active=o;o.select_set(True)
        for mod in list(o.modifiers):
            try:bpy.ops.object.modifier_apply(modifier=mod.name)
            except RuntimeError:pass
        o.select_set(False)
    for o in objects:o.select_set(True)
    bpy.context.view_layer.objects.active=objects[0];bpy.ops.object.join();o=bpy.context.object;o.name=name
    bpy.context.scene.cursor.location=origin;bpy.ops.object.origin_set(type='ORIGIN_CURSOR');return o

def preview_scene(w,d,shore,extent):
    ground_y=30 if shore else 0
    box('terrain context',(0,ground_y,-.61),(1000,1000 if not shore else 60,.28),'grass',0)
    if shore:
        # upper shore at y=-10; visual water and bank are NOT included in exported models
        edge=-6.3 if d==13 else -8.4
        bpy.data.objects['terrain context'].dimensions=(1000,100,.28);bpy.data.objects['terrain context'].location.y=50+edge
        box('bank strip',(0,edge-.45,-.74),(1000,.9,.28),'sand',0)
        box('river water',(0,edge-50,-.72),(1000,100,.08),'river',0)
    else:
        box('service road context',(0,-d/2-4,-.43),(w+17,8,.18),'road',.04)
        for x in range(-int(w/2+8),int(w/2+8),5):box('road markings',(x,-d/2-4,-.32),(2.5,.15,.015),'white',0)
    sc=bpy.context.scene
    world=bpy.data.worlds.new('Daylight') if not sc.world else sc.world;sc.world=world;world.use_nodes=True;world.node_tree.nodes['Background'].inputs[0].default_value=(.56,.68,.81,1);world.node_tree.nodes['Background'].inputs[1].default_value=.42
    bpy.ops.object.light_add(type='SUN',location=(30,-40,55));sun=bpy.context.object;sun.rotation_euler=(.55,-.46,-.42);sun.data.energy=2.1;sun.data.angle=.12
    bpy.ops.object.camera_add();cam=bpy.context.object;sc.camera=cam
    # models centered in an orthographic mobile-game-like elevated viewpoint
    center=Vector((0,0,min(5,extent*.095)));cam.location=center+Vector((1.0,-1.45,.99)).normalized()*160;cam.rotation_euler=(center-cam.location).to_track_quat('-Z','Y').to_euler();cam.data.type='ORTHO';cam.data.ortho_scale=extent
    if extent>100:
        center=Vector((0,0,35));cam.location=center+Vector((.65,-2,.68)).normalized()*190;cam.rotation_euler=(center-cam.location).to_track_quat('-Z','Y').to_euler()
    sc.render.engine='CYCLES';sc.cycles.samples=32;sc.cycles.use_denoising=False;sc.cycles.max_bounces=4;sc.render.resolution_x=820;sc.render.resolution_y=580;sc.render.resolution_percentage=100
    sc.view_settings.view_transform='AgX';sc.render.image_settings.file_format='PNG';sc.render.threads_mode='FIXED';sc.render.threads=8

specs=[('wind_turbine',make_wind,19,16,False,123),('diesel_power',make_diesel,43,32,False,61),('river_intake_pump',make_intake,19,17,True,31),('water_pump_house',make_house,29,24,False,43),('sewage_outfall',make_outfall,23,13,True,38),('wastewater_recycling',make_treatment,59,45,False,83)]
only=os.environ.get('ONLY_MODELS','').split(',')
report=[]
for name,make,w,d,shore,extent in specs:
    if only[0] and name not in only:continue
    bpy.ops.object.select_all(action='SELECT');bpy.ops.object.delete(use_global=False);C.clear();palette()
    rotor=make();objects=set(bpy.context.scene.objects);meshes=[]
    if rotor:
        r,origin=rotor;meshes.append(join_parts(objects-r,name+'_static'));meshes.append(join_parts(r,'Rotor',origin))
    else:meshes.append(join_parts(objects,name+'_static'))
    bpy.ops.object.select_all(action='DESELECT');triangles=0
    for o in meshes:o.select_set(True);o.data.calc_loop_triangles();triangles+=len(o.data.loop_triangles)
    bpy.context.view_layer.objects.active=meshes[0]
    bpy.ops.export_scene.gltf(filepath=os.path.join(MODELS,name+'.glb'),export_format='GLB',use_selection=True,export_apply=True,export_yup=True,export_materials='EXPORT')
    report.append(dict(name=name,footprint_m=[w,d],shore=shore,triangles=triangles,mesh_count=len(meshes)))
    print('EXPORTED',report[-1],flush=True)
    preview_scene(w,d,shore,extent);bpy.context.scene.render.filepath=os.path.join(RENDERS,name+'.png');bpy.ops.render.render(write_still=True)
    print('RENDERED',name,flush=True)
manifest=os.path.join(OUT,'model_manifest.json')
if only[0] and os.path.exists(manifest):
    old=json.load(open(manifest));changed={o['name']:o for o in report};report=[changed.get(o['name'],o) for o in old]
with open(manifest,'w') as f:json.dump(report,f,indent=2)

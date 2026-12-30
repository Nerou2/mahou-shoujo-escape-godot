"""Bake independent inspection meshes. Run with Python, numpy, trimesh and Pillow."""
from collections import defaultdict
from pathlib import Path
from math import sin, cos, pi, tau
import numpy as np
import trimesh as tm
from PIL import Image

OUT = Path(__file__).resolve().parents[1] / "items/models/gear"
OUT.mkdir(exist_ok=True)
parts = defaultdict(list)
group = "Body"
palette = {
    "steel":"cbd3df", "dark":"45465a", "gold":"ffc45a", "brass":"b37644",
    "ink":"242133", "edge":"100e1b", "plum":"944c98", "grape":"552667",
    "wine":"992136", "red":"cc384f", "pink":"f2638b", "milk":"fff6ec",
    "ice":"acc2df", "pearl":"e4e7f2", "liner":"746884", "jade":"5cf7bb",
    "latex":"202236", "onyx":"100d24", "Fibre":"325faa", "cord":"abc6ef",
    "tape":"363441", "fabric":"d8d1ea", "seam":"a49ab6", "lcd":"183747",
    "blue":"274b90", "foil":"9193ac"
}
angles = np.arange(48)*tau/48
def put(mat, mesh, pos=(0,0,0)):
    mesh.apply_translation(pos)
    parts[group,mat].append(mesh)

def save(name):
    global group
    scene = tm.Scene()
    for (section, mat), pieces in parts.items():
        mesh = tm.util.concatenate(pieces)
        mesh.update_faces(mesh.nondegenerate_faces(height=1e-7))
        mesh.remove_unreferenced_vertices()
        assert np.isfinite(mesh.vertices).all()
        metal = mat in ("steel","dark","gold","brass","foil")
        gloss = mat in ("latex","blue","onyx","milk","grape","pink")
        color = [round(255*(c/255)**2.2*(.49 if mat in ("fabric","milk","pearl") else .77)) for c in bytes.fromhex(palette[mat])] + [255]
        material = tm.visual.material.PBRMaterial(name=mat, baseColorFactor=color,
            metallicFactor=.7 if metal else .08, roughnessFactor=.19 if gloss else (.26 if metal else .47),
            doubleSided=True)
        if name=="cloth_wad" and mat=="pearl":
            material.alphaMode="BLEND"
            material.baseColorFactor=color[:3]+[86]
            material.roughnessFactor=.16
        mesh.visual = tm.visual.TextureVisuals(material=material)
        if mat=="sapphire":
            # A one-dimensional gradient avoids a seam on the rotating sphere.
            t = mesh.vertices @ [-.36, .76, .54] / .72
            stops = np.array([[38,14,79],[48,58,147],[31,129,225],[52,222,238],[174,252,255]])
            u = np.linspace(-1,1,128)
            rgb = np.column_stack([np.interp(u,[-1,-.42,.18,.75,1],c) for c in stops.T])
            material.baseColorTexture = Image.fromarray(np.tile(rgb.astype(np.uint8),(8,1,1)))
            mesh.visual.uv = np.column_stack([.5+.49*t, np.full(len(t),.5)])
            material.roughnessFactor = .15
        if mat in ("frost","aqua","sapphire"):
            material.emissiveFactor = {"frost":[.47,.77,.94],"aqua":[.01,.09,.14],"sapphire":[.004,.012,.07]}[mat]
        scene.add_geometry(mesh, node_name=section+"_"+mat, geom_name=section+"_"+mat)
    scene.export(str(OUT/(name+".glb")),include_normals=True)
    parts.clear()
    group = "Body"

def ball(mat, p, r, level=2):
    obj = tm.creation.icosphere(subdivisions=level)
    obj.apply_scale(r)
    put(mat,obj,p)

def grid(mat, data, wrap=True, close=False):
    v = np.array(data,dtype=float)
    n,m = v.shape[:2]
    a,b = np.indices((n if close else n-1,m if wrap else m-1)).reshape(2,-1)
    i,j = (a+1)%n,(b+1)%m
    q = np.stack([a*m+b,a*m+j,i*m+j,i*m+b],axis=1)
    f = np.vstack([q[:,[0,1,2]],q[:,[0,2,3]]])
    put(mat,tm.Trimesh(v.reshape(-1,3),f,process=False))

def smooth(path, count=5):
    p=np.array(path,float)
    tangent=np.gradient(p,axis=0)
    points=[]
    for i in range(len(p)-1):
        for t in np.arange(count)/count:
            f=t*t*(3-2*t)
            points.append((1-f)*p[i]+f*p[i+1]+t*(1-t)*((1-t)*tangent[i]-t*tangent[i+1]))
    return np.array(points+[p[-1]])

def tube(mat, path, r=.022, sides=10, loop=False):
    pts=smooth(path) if len(path)>=4 and sides>=18 and not loop else np.array(path,float)
    tang=np.roll(pts,-1,0)-np.roll(pts,1,0) if loop else np.gradient(pts,axis=0)
    tang/=np.linalg.norm(tang,axis=1)[:,None]
    normal=np.eye(3)[np.argmin(abs(tang[0]))]
    frames=[]
    for t in tang:
        normal=normal-t*np.dot(t,normal)
        normal/=np.linalg.norm(normal)
        frames.append([normal,np.cross(t,normal)])
    a=np.arange(sides)*tau/sides
    grid(mat,pts[:,None,:]+r*(np.array(frames).transpose(0,2,1)@np.stack([np.cos(a),np.sin(a)])).transpose(0,2,1),close=loop)

def ring(mat,x,y,z,w,h,r=.024,plane="xy",power=1):
    def s(t): return np.sign(t)*abs(t)**power
    pts=[(w*s(sin(a)),h*s(cos(a)),0) for a in angles]
    tube(mat,np.array(pts)[:,[0,2,1] if plane=="xz" else [0,1,2]]+[x,y,z],r,12,True)

def lathe(mat, profile,x=0,z=0,ratio=1):
    grid(mat,[[(x+r*sin(a),y,z+r*ratio*cos(a)) for a in angles] for y,r in profile])

def box(mat,p,size,angle=0):
    half=np.array(size)*.5
    radius=min(.028,min(half)*.42)
    corners=tm.creation.box(2*(half-radius)).vertices
    offsets=tm.creation.icosphere(subdivisions=1).vertices*radius
    obj=tm.convex.convex_hull((corners[:,None]+offsets).reshape(-1,3))
    obj.apply_transform(tm.transformations.rotation_matrix(angle,[0,0,1]))
    put(mat,obj,p)

def stitches(path,mat="liner",step=.069):
    p=np.array(path)
    length=np.r_[0,np.cumsum(np.linalg.norm(np.diff(p,axis=0),axis=1))]
    count=max(2,round(length[-1]/step))
    t=(np.arange(count)[:,None]+[.15,.85])*length[-1]/count
    ends=np.stack([np.interp(t,length,c) for c in p.T],axis=2)
    for start,end in ends:
        tube(mat,[start,end],.0045,5)

def buckle(x,y,z,w=.17,h=.115,mat="steel"):
    ring(mat,x,y,z,w,h,.024,"xy",.36)
    tube("dark",[(x-w,y-h*.62,z),(x-w,y+h*.62,z)],.029,16)
    tube(mat,[(x-w,y,z+.014),(x,y,z+.028),(x+w,y,z+.031)],.014)
    ball(mat,(x+w,y,z+.031),.015)
    for side in (-1,1):
        ring(mat,x-w,y+side*h*.56,z,.03,.03,.005,"xz")

def strap(mat,y,w,d,h,sag=0,z=0):
    def row(dy,dr):
        return [((w+dr)*sin(a),y+dy-sag*cos(a),z+(d+dr)*cos(a)) for a in angles]
    grid(mat,[row(dy*h,r) for dy,r in [(-.5,-.025),(-.5,0),(-.44,.012),(.44,.012),(.5,0),(.5,-.025)]],close=True)
    for side in [-1,1]:
        tube("edge",row(.44*h*side,.012),.009,7,True)
        if mat!="steel":
            line=row(.319*h*side,.014)
            stitches(line+[line[0]])
        for a in [.48,.7,.92]:
            center=np.array([side*(w+.015)*sin(a),y-sag*cos(a),z+(d+.015)*cos(a)])
            ball("edge",center,.018,1)
            tangent=np.array([side*w*cos(a),sag*sin(a),-d*sin(a)])
            tangent/=np.linalg.norm(tangent)
            tube("steel",[center+.021*(cos(t)*tangent+[0,sin(t),0]) for t in np.linspace(0,tau,16,endpoint=False)],.006,7,True)
    buckle(0,y-sag,z+d+.04,min(.18,w*.35),h*.56)

def bell(x,y,z,r):
    ball("gold",(x,y,z),r,3)
    for dy in (-.084,.12):
        ring("brass",x,y+dy*r,z,.994*r,.994*r,.018*r,"xz")
    lathe("brass",[(y+.94*r,.29*r),(y+1.018*r,.25*r),(y+1.018*r,0)],x,z)
    ring("gold",x,y+.02*r,z,1.02*r,1.02*r,r*.07,"xz")
    ring("brass",x,y+1.12*r,z,r*.21,r*.26,.04*r+.009)
    ball("edge",(x,y-.27*r,z+.956*r),(.156*r,.15*r,.035*r))
    tube("edge",[(x,y-r*sin(a),z+1.005*r*cos(a)) for a in np.linspace(.27,2.86,24)],.045*r)

def ribbon(mat,pts,width,depth=.035):
    p=smooth(pts)
    tangent=np.gradient(p,axis=0)
    tangent/=np.linalg.norm(tangent,axis=1)[:,None]
    # Keep the width axis continuous as a band curves around the back.
    across=np.cross([0,0,1],tangent)
    for i in range(len(p)):
        if np.linalg.norm(across[i])<1e-6:
            across[i]=across[i-1] if i else [1,0,0]
        if i and across[i]@across[i-1]<0:
            across[i]*=-1
        across[i]/=np.linalg.norm(across[i])
    normal=np.cross(tangent,across)
    u=width*.5*across
    v=depth*normal
    section=[(1,-.74),(.91,-1),(-.91,-1),(-1,-.74),(-1,.74),(-.91,1),(.91,1),(1,.74)]
    rows=np.stack([p+s*u+k*v for s,k in section],axis=1)
    grid(mat,np.concatenate([np.full_like(rows[:1],p[0]),rows,np.full_like(rows[:1],p[-1])]))
    for s in (-1,1):
        tube("seam" if mat=="fabric" else "dark" if mat=="steel" else "edge",p+s*.91*u+v,.008,7)
        if mat in ("ink","fabric") and width>=.11:
            stitches(p+s*.68*u+v,"seam" if mat=="fabric" else "liner")

strap("ink",.22,1,.74,.38)
ring("steel",0,-.03,.83,.082,.11,.022)
bell(0,-.46,.83,.30)
save("bell_collar")

for variant in ("bell_ring","tension_ring","vibration_ring"):
    for x in (-.48,.48):
        ring("steel",x,.2,0,.28,.32,.047)
        for side in [-1,1]:
            ball("steel",(x+.15*side,.48,0),.083)
        if variant=="bell_ring":
            ring("steel",x,-.19,0,.06,.10,.019)
            bell(x,-.58,0,.237)
        elif variant=="vibration_ring":
            ball("grape",(x,-.38,0),(.187,.35,.18),3)
            ring("gold",x,-.29,0,.19,.18,.014,"xz")
            ball("jade",(x,-.4,.18),.033)
        else:
            ball("wine",(x,-.18,0),(.14,.13,.12))
    if variant=="tension_ring":
        for j in range(19):
            t=(j-9)/9
            ring("steel",.455*t,-.56+.35*t*t,0,.062,.044,.015,"xy" if j%2 else "xz")
    save(variant)

# Curve the full ten-bead strand so it remains legible at inspection scale.
def strand(t):
    return np.array([.42*sin(t*4.55-.92),1.17-2.07*t,.128*sin(t*6.3)])
ts=np.linspace(0,1,301)
dist=np.r_[0,np.cumsum(np.linalg.norm(np.diff([strand(t) for t in ts],axis=0),axis=1))]
tube("dark",[strand(t) for t in ts[::5]],.026,14)
for j,t in enumerate(np.interp(np.linspace(0,dist[-1]-.07,10),dist,ts)):
    pos=strand(t)
    r=.119-.0034*j
    ball("latex",pos,r,3)
    for side in (-1,1):
        if j==0 and side==-1: continue
        axis=strand(t+.001)-strand(t-.001)
        ball("foil",pos+side*axis*r/np.linalg.norm(axis),.032)
x,y,z=strand(1)
tube("dark",[(x,y,z),(x-.08,y-.12,z)],.028)
ball("steel",(x-.08,y-.12,z),.051)
ring("steel",x-.08,y-.30,z,.163,.181,.026)
save("beads")

# Swivel, ferrule, curved shank and single ball.
ring("steel",0,1,0,.18,.2,.036)
ring("dark",0,.796,0,.082,.082,.026,"xz")
lathe("steel",[(.585,.057),(.609,.083),(.751,.083),(.773,.054),(.773,0)])
for y in [.625,.658,.73]: ring("dark",0,y,0,.083,.083,.009,"xz")
tube("steel",[(0,.63,0),(0,.35,.01),(.015,-.2,.078),(.055,-.538,.125),(.112,-.72,.14),(.218,-.807,.14),(.38,-.824,.14),(.515,-.75,.14),(.576,-.586,.14),(.576,-.29,.14)],.052,28)
for y in [-.494,-.457]: ring("dark",.576,y,.14,.055,.055,.008,"xz")
ball("steel",(.576,-.274,.14),.18,4)
save("anal_hook")

def wand():
    lathe("pearl",[(-1.26,0),(-1.24,.095),(-1.16,.13),(-.15,.215),(.24,.2),(.37,.154),(.38,0)])
    lathe("pink",[(.1,.209),(.18,.21)])
    ring("foil",0,-.11,.206,.062,.144,.008,"xy",.67)
    for y in [.096,.183]:
        ring("foil",0,y,0,.21,.21,.005,"xz")
    ball("pink",(0,-.11,.203),(.056,.136,.024))
    ball("milk",(0,-.04,.227),.017)
    lathe("foil",[(.36,.117),(.64,.125)])
    for y in np.linspace(.4,.6,8): ring("steel",0,y,0,.124,.124,.009,"xz")
    lathe("milk",smooth([(.59,0),(.6,.19),(.64,.24),(.86,.235),(.99,.186),(1.04,.107),(1.06,0)],3))
    ring("ice",0,.69,0,.24,.24,.009,"xz")
wand()
save("wand")
wand()
group="Harness"
strap("ink",.49,.75,.46,.146,z=-.36)
save("wand_strapped")
# The insert is exported from Pearl_3V_v3.blend by build_pearl_insert.py.
ball("plum",(0,-.35,0),(.385,.61,.38),3)
ring("gold",0,-.28,0,.386,.38,.018,"xz")
tube("grape",[(0,.22,0),(0,.52,.05)]+[(.23-.23*cos(a),.52+.35*sin(a),.05) for a in np.linspace(.1,tau,40)],.036)
ball("jade",(0,-.43,.379),.042)
save("vibration_egg")

def cloth(mat,x,y,z,w,h,tilt=0):
    def warp(u,v):
        ripple=.014*sin(u*9+v*5)+.01*sin(13*v-u*4)
        if mat=="pearl":
            ripple=.006*sin(u*16+v*3)+.17*np.exp(-5*u*u)*(1-.62*v*v)
        if mat=="tape":
            u+=.007*sin(43*v)*abs(u)**10
            ripple*=.52
        return np.array([x+w*u*cos(tilt)-h*v*sin(tilt), y+h*v*cos(tilt)+w*u*sin(tilt),
                z-.21*u*u+ripple])
    uv=np.linspace(-1,1,49)
    sheet=np.array([[warp(u,v) for u in uv] for v in uv])
    grid(mat,sheet,False)
    if mat!="pearl":
        grid("liner" if mat=="tape" else mat,sheet[::-1]-[0,0,.016],False)
    else:
        for v in [-.87,.86]:
            tube("milk",[warp(u,v) for u in uv],.006)
    for path in [sheet[0],sheet[-1],sheet[:,0],sheet[:,-1]]:
        tube(mat,path-[0,0,.008],.009,7)
    if mat=="fabric":
        stitches([warp(u,.74) for u in uv],"seam",.052)
    if mat=="tape":
        for v in [-.94,.93]:
            tube("dark",[warp(u,v) for u in uv],.004,6)

for i in [-1,1]: cloth("tape",0,0,i*.029,1,.192,i*.63)
save("x_gag")

# Gather the fabric behind the strip with fluted folds.
def fold(t,a):
    r=(1-t*t)**.5*(1+.11*sin(9*a+4*t)+.045*cos(15*a-5*t))
    return [.48*t,.286*r*cos(a),-.02+.32*r*sin(a)]
grid("fabric",[[fold(t,a) for a in np.arange(96)*tau/96] for t in np.linspace(-1,1,45)])
for j in range(9):
    tube("seam",[fold(t,(j*tau-pi/2-4*t)/9) for t in np.linspace(-.94,.94,32)],.008)
cloth("pearl",0,0,.187,.833,.31,.08)
save("cloth_wad")

for i in range(4): cloth("fabric",0,.105*i,.025*i,1,.094,.035*i)
for i in [-1,1]:
    ball("pearl",(i*.84,.16,-.14),(.16,.29,.19))
    ribbon("fabric",[(i*.87,.17,-.15),(i*1.05,-.03,-.28),(i*1.17,-.5,-.21)],.19)
save("cloth_gag")

def faceband(w,h,z,mat="ink"):
    for i in [-1,1]:
        ribbon(mat,[(i*w,0,z),(i*.94,0,.16),(i*1.02,0,-.17),(i*.77,0,-.62),(i*.46,0,-.73),(0,0,-.77)],h)
        for t in [.14,.36]:
            px=w+(.94-w)*t
            ball("steel",(i*px,0,z+(.16-z)*t+.057),.031)
        px=.76
        pz=z+(.16-z)*(px-w)/(.94-w)
        ring("steel",i*px,0,pz,.071,h*.61,.018,"xy",.52)
    buckle(0,0,-.807,.132,h*.536)

faceband(.23,.19,.54)
ring("steel",0,0,.57,.255,.325,.048)
ring("grape",0,0,.52,.23,.303,.044)
for s in [-1,1]:
    ring("steel",s*.31,0,.554,.07,.121,.016,"xy",.46)
    ball("dark",(s*.258,0,.61),(.051,.074,.025))
    ball("steel",(s*.258,0,.632),.022)
ring("dark",0,0,.603,.245,.31,.012)
save("opener")
faceband(.53,.25,.52)
for i in [-1,1]:
    ribbon("ink",[(i*.56,0,.53),(i*.33,.3,.57),(0,.58,.59)],.116)
    ball("steel",(i*.41,.18,.59),.032)
ring("steel",0,.58,.59,.106,.115)
ribbon("ink",[(0,.68,.59),(0,1.21,.39),(0,1.38,-.09),(0,1.18,-.48),(0,0,-.78)],.146)
ball("latex",(0,-.05,.5),(.57,.337,.27),3)
ring("edge",0,-.05,.606,.538,.317,.023,"xy",.8)
for a in angles[::4]:
    ball("steel",(.522*sin(a),-.05+.301*cos(a),.61),.015)
for s in [-1,1]:
    tube("dark",[(s*.326*sin(t),-.05+.305*cos(t),.5+.27*(1-(.326*sin(t)/.57)**2-(.305*cos(t)/.337)**2)**.5) for t in np.linspace(.14,pi-.14,30)],.01)
for y,z in [(.83,.585),(.98,.54),(1.12,.476)]:
    ring("foil",0,y,z,.021,.021,.007)
    ball("edge",(0,y,z),.015)
save("muzzle")
for core in [False,True]:
    if not core:
        for y in [-.11,.11]:
            group="Band"
            for side in (-1,1):
                ribbon("ink",[(side*.46,y,.57),(side*.91,y,.18),(side*.92,y,-.3),(0,y,-.68)],.094)
        group="Mask"
        def panel(u,v):
            return np.array([u*(.52+.115*v),.36*v,.63-.14*u*u-.09*(1-v*v)*u*u])
        uv=np.linspace(-1,1,25)
        # Bridge the central bore to the four outer edges, leaving the core removable.
        for dz in [0,-.042]:
            for side in [-1,1]:
                for swap in [True,False]:
                    def patch(u,t):
                        outer=panel(*((u,side) if swap else (side,u)))
                        inner=np.r_[.222*outer[:2]/np.linalg.norm(outer[:2]),.63]
                        return (1-t)*inner+t*outer+[0,0,dz]
                    grid("ink",[[patch(u,t) for u in uv] for t in np.linspace(0,1,10)],False)
        grid("dark",[[[.222*cos(a),.222*sin(a),z] for a in angles] for z in [.585,.679]])
        for edge in (-1,1):
            for path in [[panel(u,edge) for u in uv],[panel(edge,v) for v in uv]]:
                tube("edge",np.array(path)-[0,0,.021],.024)
            stitches([panel(u,.91*edge) for u in uv],step=.045)
            stitches([panel(.94*edge,v) for v in uv],step=.045)
        ring("dark",0,0,.643,.307,.307,.012)
        for s in [-1,1]:
            for h in [-1,1]:
                center=panel(.757*s,h*.667)
                ball("steel",center,(.04,.04,.027))
                ball("dark",center-[0,0,.043],(.037,.037,.015))
        ring("steel",0,0,.67,.256,.256,.05)
        ring("foil",0,0,.696,.213,.213,.011)
        for side in [-1,1]:
            for y in [-.11,.11]:
                ring("foil",side*.502,y,.516,.054,.072,.014,"xy",.45)
    group="Core"
    ball("latex",(0,0,.02),(.23,.23,.42),3)
    ball("ink",(0,0,.41),(.14,.14,.31))
    ring("steel",0,0,.713,.17,.17,.024)
    ball("dark",(0,0,.696),(.16,.16,.049))
    ring("edge",0,0,.734,.108,.108,.013)
    for z in [.284,.35,.418]: ring("dark",0,0,z,.14,.14,.01)
    ball("latex",(0,0,.743),(.094,.094,.022))
    save("plug_core" if core else "mouth_plug")

for sep in [False,True]:
    for x in ([-.45,.45] if sep else [0]):
        for i in range(7):
            y=(i-3)*.176
            r=(.385 if sep else .82)*(1-.014*(i-3)**2)
            def turn(a): return .048*sin(a+i)+y
            grid("tape" if i%2 else "dark", [[(x+r*sin(a),turn(a)+h,.35*cos(a)) for a in angles] for h in [-.105,.105]])
            tube("edge",[(x+r*sin(a),turn(a)+.102,.35*cos(a)) for a in angles],.011,7,True)
        ribbon("tape",[(x-r*.8,-.49,.26),(x,0,.373),(x+r*.78,.46,.26)],.16)
    save("tape_separate" if sep else "tape_together")
strap("ink",0,.99,.73,.286)
for i in [-1,1]:
    box("ink",(i*.51,.01,.685),(.235,.405,.098),-i*.13)
    ball("steel",(i*.51,.088,.748),.034)
save("garter")

strap("steel",.33,1.06,.74,.22,.19)
ribbon("steel",[(0,.27,.796),(0,-.27,.78),(0,-.62,.51),(0,-.76,-.1),(0,-.52,-.54),(0,.51,-.74)],.324)
ring("dark",0,-.073,.85,.102,.13,.029)
box("gold",(0,-.203,.865),(.244,.202,.105))
ball("edge",(0,-.2,.925),(.019,.048,.01))
save("chastity_belt")

def braid(path):
    p=np.array(path)
    for j in range(3):
        t=np.linspace(0,tau*12,len(p))+tau*j/3
        tube("Fibre",p+np.stack([.018*np.sin(t),.026*np.cos(t),.028*np.sin(t)],1),.032,7)
for chest in [False,True]:
    for j in range(4):
        braid([(sin(a),.115*j+(.19 if chest else .32)*cos(a),.57*cos(a)) for a in np.linspace(0,tau,144)])
    for s in [-1,1]:
        if chest:
            braid([(s*.7*sin(a),.22+.36*cos(a),.66*cos(a)) for a in np.linspace(0,tau,144)])
        else:
            braid([(s*.04,.32+.14*sin(a)-1.2*cos(a*.5)**2,.62*sin(a)) for a in np.linspace(-pi,pi,144)])
    for i in range(3): ring("Fibre",0,.32+.048*i,.651,.148,.096,.033,"xz")
    save("chest_rope" if chest else "crotch_rope")
for s in [-1,1]:
    for i in range(3):
        tube("Fibre",[(s*.49+.43*sin(a),.31+.11*i,.61*cos(a)) for a in angles],.051,10,True)
        tube("Fibre",[(s*.25+.26*sin(a),-.52+.102*i,.34*cos(a)) for a in angles],.049,10,True)
    braid([(s*(.37+.22*sin(a)),.97*cos(a),.62*sin(a)) for a in np.linspace(0,tau,144)])
save("upper_rope")

def shoulders(h):
    for s in [-1,1]:
        ribbon("ink",[(s*.27,h-.26,.31),(s*.535,h,.27),(s*.54,h+.21,.07),(s*.46,h+.2,-.16),(s*.26,h-.23,-.32)],.13)
        buckle(s*.46,h-.09,.33,.091,.061)
        ball("steel",(s*.37,h-.17,.355),.026)

shoulders(0)
ribbon("ink",[(-.31,-.26,.31),(0,-.35,.31),(.31,-.26,.31)],.14)
ring("steel",0,-.35,.35,.104,.104)
save("shoulder_strap")
strap("wine",0,.76,.38,.21)
save("reinforcement_belt")
for variant in ["reinforced_armbinder","prayer_armbinder","prayer_bag"]:
    prayer = variant != "reinforced_armbinder"
    bag = variant == "prayer_bag"
    group="Shoulders"
    shoulders(.82)
    for s in (-1,1):
        ribbon("ink",[(s*.26,.59,-.32),(s*.18,.39,-.35),(s*.05,.23,-.37)],.124)
        ball("steel",(s*.125,.32,-.39),.022)
    ring("steel",0,.16,-.37,.094,.099,.018)
    ribbon("ink",[(0,.07,-.37),(0,-.08,-.38),(0,-.25,-.32 if not prayer else -.36)],.122)
    ball("steel",(0,.014,-.412),.022)
    group="Sleeve"
    for side in [-1,1]:
        ribbon("ink",[(side*.27,.56,.31),(side*.17,.38,.31),(side*.13,.23,.21)],.09)
    shell="ink" if bag else ("onyx" if prayer else "wine")
    trim="wine" if bag else ("plum" if prayer else "red")
    profile=([(-1.15,0),(-1.09,.32),(-.92,.49),(-.5,.61),(0,.71),(.19,.59),(.3,.25),(.86,.24),(1.12,.112),(1.16,0)]
             if prayer else [(-1.19,0),(-1.12,.187),(-.83,.26),(-.22,.376),(.3,.48),(.73,.68),(.78,.65),(.76,.59),(.37,.42)])
    grid(shell,[[(w*sin(a),y,min(.36,w*.85)*cos(a)) for a in angles] for y,w in smooth(profile)])
    for s in [-1,1]:
        tube("dark",[(s*.132,-.92,.329 if prayer else .183),(s*.147,-.52,.361 if prayer else .243),(s*.154,.21,.34)],.02)
        for j in range(7):
            y=-.82+j*.149
            z=min(.342,.183+.218*(y+.84)) if not prayer else .37
            ring("brass" if bag else "steel",s*.11,y,z,.025,.026,.011)
            if j<6: tube("cord" if bag else "fabric",[(s*.11,y,z),(-s*.11,y+.149,z+.015)],.015)
    if bag:
        # Sewn side panels and a pull ring on the rear face, between the two belts.
        for s in (-1,1):
            for a in (.65,pi-.65):
                line=[(s*(w+.006)*sin(a),y,(min(.36,w*.85)+.006)*cos(a)) for y,w in smooth(profile) if -1.09<y<1.08]
                tube("grape",line,.017)
                stitches([(x+s*.024,y,z) for x,y,z in line],"cord",.052)
        ribbon("wine",[(0,.145,-.34),(0,.075,-.396),(0,-.026,-.416)],.112)
        ball("brass",(0,.068,-.43),.026)
        ring("gold",0,-.115,-.426,.096,.107,.019)
    if prayer:
        ball("fabric",(0,.14,.412),(.062,.047,.049))
        for s in [-1,1]:
            line=[(s*.14*w,y,-min(.36,w*.85)*.992) for y,w in smooth(profile) if -1.1<y<.19]
            tube("edge",line,.01)
            stitches([(x+s*.026,y,z+.002) for x,y,z in line])
            tube("fabric",[(s*.22*(1-cos(a)),.145-.246*sin(a)-.15*(1-cos(a)),.412) for a in angles],.025,10,True)
    for upper in [False,True]:
        group="UpperBand" if upper else "WristBand"
        y,w,d=((-0.42,.649,.38) if upper else (.36,.273,.22)) if prayer else ((.498,.608,.39) if upper else (-.64,.326,.273))
        strap(trim,y,w,d,.157)
    save(variant)

for open_sleeve in [False,True]:
    strap("ink",.65,.357,.32,.156)
    for s in [-1,1]:
        ribbon("fabric",[(s*.17,.577,.103),(s*.436,.452,.096),(s*.615,.208,.123)],.244)
        sleeve=[(s*.25,.58,0),(s*.53,.493,0),(s*.69,.32,0),(s*.78,.17,.01)]
        ribbon("ink",[(s*.20,.63,-.26),(s*.12,.39,-.37),(-s*.32,.125,-.36)],.12)
        ball("steel",(-s*.3,.135,-.407),.026)
        for y in [-.18,-.04]:
            ring("seam",s*.766,y,.08-(y+.11)*.35,.191,.19,.012,"xz")
        ribbon("ink",[(s*.229,.635,.27),(s*.481,.455,.25),(s*.615,.04,.21)],.118)
        ring("ink",s*.766,-.11,.08,.198,.206,.052,"xz")
        if open_sleeve:
            pts=[(s*.76,-.24,.12),(s*.77,-.61,.23),(s*.69,-.91,.36)]
            ring("seam",s*.718,-.82,.32,.19,.19,.019,"xz")
        else:
            pts=[(s*.76,-.245,.12),(s*.68,-.4,.34),(s*.47,-.48,.43),(s*.12,-.5+s*.08,.507),(s*-.58,-.411+s*.12,.36)]
        tube("fabric",sleeve+pts,.185,24)
        ball("fabric",pts[-1],.185)
    strap("ink",.125,.65,.41,.13)
    ribbon("ink",[(0,.6,.33),(0,.12,.439)],.105)
    if not open_sleeve:
        tube("ink",[(0,-.5+.285*sin(a),.5+.2*cos(a)) for a in angles],.065,12,True)
        for s in [-1,1]:
            tube("edge",[(s*.063,-.5+.285*sin(a),.5+.2*cos(a)) for a in angles],.012,8,True)
        buckle(0,-.52,.766,.092,.087)
    save("jacket_open" if open_sleeve else "jacket")

for second,black in [(False,False),(False,True),(True,True)]:
    skin="latex" if black else "blue"
    profile=[(-1.43,.028),(-1.36,.096),(-1.15,.077),(-.92,.127),(-.69,.12),(-.46,.167),(-.19,.25),(-.055,.248),(.158,.167),(.32,.2),(.485,.26),(.62,.269),(.69,.225),(.745,.095),(.82,.094)]
    if not second: profile += [(.891,.138),(1.04,.147),(1.145,.129),(1.21,.085),(1.239,0)]
    grid(skin,[[(r*sin(a),y,r*(.8 if y<.66 else 1.1)*cos(a)+(.054 if second else 0)*sin(3*y)) for a in angles] for y,r in smooth(profile)])
    for s in [-1,1]:
        for y,w in [(0,.22),(.3,.194)]:
            tube("dark",[(s*w*sin(a),y+.037*cos(2*a),w*.82*cos(a)+(.054 if second else 0)*sin(3*y)) for a in np.linspace(0,pi,28)],.006)
        tube(skin,[(s*.19,.635,-.04),(s*.278,.538,-.084),(s*.254,.257,-.125),(s*.09,.061,-.19),(0,-.082,-.202)],.071,18)
        tube("dark",[(s*r*.84,y,r*.46+(.054 if second else 0)*sin(3*y)) for y,r in profile[1:14]],.006)
    for y,w in [(.765,.102),(-.731,.127),(-1.17,.084)]:
        ring("dark",0,y,.054*sin(3*y) if second else 0,w,w*(1.1 if y>0 else .81),.01,"xz")
    if second:
        ring("dark",0,.81,.035,.097,.12,.011,"xz")
        ribbon(skin,[(0,.786,.157),(0,.92,.205),(0,.96,.201)],.227)
        ball(skin,(0,.921,.19),(.119,.066,.071))
        ball(skin,(0,-1.358,.051),(.09,.066,.149))
        tube("edge",[(0,-1.33,-.073),(0,-1.476,-.079)],.012)
    else:
        tube("steel",[(0,y,r*1.1+.006) for y,r in profile[14:]],.008)
        ring("steel",0,.815,.127,.022,.033,.007)
    tube("dark",[(0,y,-r*.8-.007+(.054 if second else 0)*sin(3*y)) for y,r in profile[3:14]],.009)
    for t in np.linspace(-.65,.63,34):
        r=np.interp(t,*np.array(profile).T)
        z=(.054 if second else 0)*sin(3*t)-r*.8
        box("steel",(0,t,z-.009),(.015,.014,.012))
    tube("steel",[(0,.58,-.16),(0,.588,-.251)],.012)
    ring("steel",0,.548,-.251,.016,.041,.007)
    save("latex_suit_ii" if second else ("latex_suit_black" if black else "latex_suit"))

ring("steel",0,1.035,0,.086,.231,.049)
lathe("steel",[(-1.275,.001),(-.94,.037),(.82,.059),(.882,.052),(.89,0)])
for j in range(5): ring("gold",0,.63+j*.039,0,.06,.06,.014,"xz")
save("needle")
box("ink",(0,0,0),(.87,1.95,.29))
ring("foil",0,0,.145,.408,.935,.021,"xy",.16)
box("lcd",(0,.572,.153),(.645,.41,.035))
for k in range(4): box("jade",(-.217+.142*k,.5+.031*k,.18),(.091,.09+.062*k,.02))
for i in [-1,1]:
    for j in range(3):
        ball("pink" if j==0 else "ice",(i*.169,.107-.329*j,.149),(.116,.112,.063))
        box("milk",(i*.169,.107-.329*j,.211),(.123,.023,.008))
        if i==1: box("milk",(i*.169,.107-.329*j,.211),(.023,.123,.008))
save("remote")

skills="home swift eye sense reserve breath blade power affinity current focus stride patience wave balance toes endurance lucid pyramid contortion luck projection speaker plumber ecstasy firearms bolt_mastery".split()
for index,skill in enumerate(skills):
    accent="ice" if index<8 or skill in ("plumber","bolt_mastery") else ("jade" if index<15 or skill=="projection" else "gold")
    box("ink",(0,0,0),(2.31,1.325,.273))
    box("edge",(0,.54,0),(2.34,.261,.306))
    box(accent,(0,.012,.152),(.776,.77,.043))
    box("lcd",(0,.017,.183),(.67,.615,.02))
    for s in [-1,1]:
        ring("dark",s*.743,.01,.145,.278,.33,.035,"xy",.47)
        ball("edge",(s*.743,.01,.16),(.259,.259,.028))
        ring("pearl",s*.743,.01,.181,.135,.135,.037)
        for a in np.arange(6)*tau/6:
            ball("steel",(s*.743+.105*sin(a),.01+.105*cos(a),.19),.029,1)
    for j in range(5):
        box(accent,(-.24+.12*j,0,.2),(.066,.441 if (index+1)&(1<<j) else .134,.023))
    box(accent,(0,-.526,.15),(1.96,.054,.019))
    save("video_"+skill)

for sharp in [False,True]:
    outline=([(-.99,-.54),(-.53,.17),(.975,.91),(.5,-.16),(.066,-.34),(.1,-.52),(-.61,-.9)] if sharp else
             [(-.97,-.57),(-.6,.02),(-.38,.04),(-.35,.19),(.96,.93),(.18,-.14),(-.02,-.16),(.01,-.33),(-.65,-.82)])
    for i,(x,y) in enumerate(outline):
        u,v=outline[(i+1)%len(outline)]
        tri=[[x,y,0],[u,v,0],[-.19,-.12,.129],[-.19,-.12,-.09]]
        put(("plum" if sharp else "Fibre") if i>=len(outline)//2 else ("fabric" if sharp else "ice"),
            tm.Trimesh(tri,[[1,0,2],[0,1,3]],process=False))
    tube("steel",[(x,y,0) for x,y in outline],.012,8,True)
    save("sharp_shard" if sharp else "pointed_shard")

# Inventory exhibits are front-facing. Floor props keep their original meshes.
palette.update(petrol="186777",amber="ed8c32",paper="ffefcc",mint="49c9be",navy="1c354e")

def bar(mat,x,y,z,w,h=.03,d=.012,a=0):
    box(mat,(x,y,z),(w,h,d),a)

def disc(mat,x,y,z,r,d=.012):
    put(mat,tm.creation.cylinder(r,d,sections=32),(x,y,z))

def star(x,y,z,r,mat):
    pts=[(x+r*sin(a)*(1 if i%2==0 else .48),y+r*cos(a)*(1 if i%2==0 else .48),z)
         for i,a in enumerate(np.arange(10)*tau/10)]
    tube(mat,pts,.018,9,True)

for master in (True,False):
    metal="gold" if master else "steel"
    if master:
        for i in range(4):
            a=i*pi/2+pi/4
            bar(metal,.246*cos(a),.66+.246*sin(a),0,.59,.147,.14,a+pi/2)
        ring("brass",0,.66,0,.133,.133,.043)
        for s in [-1,1]:
            bar("brass",s*.195,.66,0,.128,.054,.054)
        disc("grape",0,.66,0,.109,.042)
        ball("plum",(0,.66,.03),(.094,.094,.058))
        for s in (-1,1):
            disc("paper",s*.344,.66,.074,.034)
    else:
        ring("steel",0,.69,0,.39,.355,.095,"xy",.48)
        ring("dark",0,.69,.088,.39,.355,.013,"xy",.48)
        bar("navy",0,.37,.02,.5,.146,.156)
        for x in [-.14,0,.14]: disc("gold",x,.37,.103,.027)
    lathe(metal,[(-1.14,0),(-1.14,.075),(-1.08,.105),(.28,.105),(.37,.148),(.39,0)])
    for y in [.25,.18,-.6,-.68]:
        ring("brass" if master else "dark",0,y,0,.112,.112,.022,"xz")
    bar("paper" if master else "ice",-.038,-.21,.096,.014,.68)
    for s in ([1] if master else [-1,1]):
        for j,w in enumerate([.38,.24,.31] if master else [.24,.14,.26,.18]):
            bar(metal,s*w/2,-.782-.091*j,0,w,.096,.118)
    save("master_key" if master else "safe_key")

for vault in [False,True]:
    for archive in [False,True]:
        accent=("gold" if archive else "mint") if vault else ("plum" if archive else "blue")
        base="ink" if vault else "pearl"
        bar(base,0,0,0,2.12,1.32,.088)
        bar(accent,-.68,0,.045,.68,1.28)
        bar("navy",.32,.425,.046,1.24,.225)
        bar("steel",-.27,0,.047,.024,1.26)
        if vault:
            ring("gold",-.68,.14,.085,.19,.202,.034,"xy",.61)
            bar("navy",-.68,-.108,.095,.498,.364,.08)
            disc("gold",-.68,-.08,.14,.058)
            bar("gold",-.68,-.16,.14,.044,.104)
            for j in range(4):
                x=-.12+j*.278
                bar("lcd",x,-.02,.065,.23,.29)
                for a in [0,pi/3,-pi/3]: bar(accent,x,-.02,.078,.134,.02,.008,a)
        else:
            star(-.68,.09,.08,.25,"gold")
            for j in range(6):
                bar("gold",-.054+.18*(j%2),.144-.098*(j//2),.057,.164,.085)
            for y in [.14,.04,-.06]: bar("dark",.622,y,.057,.56)
        if archive:
            for j in range(3): bar("paper",.14,.38+.05*j,.063,.5,.024)
        else:
            bar("mint",.14,.425,.066,.38,.114)
            bar("navy",.14,.425,.076,.33,.075)
            bar("mint",.14,.35,.063,.15,.02)
        for j in range(21):
            bar(accent,-.14+j*.052,-.41,.06,.014+.01*(j%3),.18)
        bar("edge",0,.347,-.05,2.1,.268)
        bar("paper",0,-.017,-.05,1.81,.211)
        bar(accent,.56,-.43,-.05,.66,.093)
        save(("vault_" if vault else "access_")+("archive" if archive else "monitor"))

for heavy in (False,True):
    for s in [-1,1]:
        z=.044*s
        grip="wine" if heavy else "petrol"
        w=.238 if heavy and s<0 else .178
        h=.34 if heavy and s<0 else .215
        ring(grip,s*.288,-.708,z,w,h,.068)
        ring("edge",s*.288,-.708,z+.059,w,h,.012)
        tube("steel",[(s*.19,-.49,z),(s*.142,-.321,z),(0,0,z),(-s*.06,.225,z)],.065,16)
        tip=.24 if heavy else .32
        pts=[(s*x,y,z+dz) for dz in [-.034,.034] for x,y in [(.067,.012),(-.105,.11),(-tip,1.115),(-tip+.049,1.043)]]
        put("steel",tm.convex.convex_hull(pts))
        tube("paper",[(s*.056,.064,z+.034),(-s*tip,1.115,z+.034)],.01)
    disc("dark",0,0,0,.13,.197)
    disc("gold",0,0,.11,.09,.04)
    bar("brass",0,0,.131,.126,.022,.009,.62)
    save("leather_shears" if heavy else "scissors")

bar("ink",0,0,-.095,1.69,2.03,.12)
bar("navy",0,0,-.027,1.56,1.89,.048)
for i in range(6):
    x=-.618+.248*i
    bar("steel",x,.212,.031,.043,1.03,.037)
    tube("steel",[(x,.71,.031),(x,.78,.031),(x+.087,.81+.033*(i%3),.031),(x+.112,.764+.045*(i%2),.031)],.023)
    bar("petrol" if i%2 else "dark",x,-.385,.048,.135,.841,.091)
    disc("gold",x,-.72,.102,.026)
bar("ink",0,-.37,.118,1.6,.284,.062)
for y in [-.47,-.27]: stitches([(-.77,y,.15),(.77,y,.15)])
disc("brass",0,-.37,.168,.079,.036)
save("pick_kit")

# A sprung steel pick with a few intact turns at the grip and a hooked tip.
def straightened_spring():
    def point(x, y, z):
        return (.8*x-.6*y, .6*x+.8*y, z)
    helix = [point(-1.05+.139*t, .148*cos(tau*t), .148*sin(tau*t))
             for t in np.linspace(0,3.75,121)]
    stem = smooth([[-.529,0,-.148],[-.48,.047,-.105],[-.375,.045,-.032],
                   [-.23,.016,0],[.26,-.018,0],[.72,.015,0],
                   [.91,.048,0],[1.015,.17,0],[1.104,.184,0]])
    wire = helix + [point(*p) for p in stem[1:]]
    tube("steel",wire,.047,16)
    for p in [wire[0],wire[-1]]: ball("steel",p,.047)
    tube("brass",[point(-.346,.04,-.02),point(-.2,.012,0)],.062,16)
    save("straight_spring")
straightened_spring()

for s in [-1,1]:
    grid("amber", [[(x,y,s*(.018+.163*(1-x*x/.49)*(1-y*y)+.006*cos(29*x))) for x in np.linspace(-.7,.7,32)] for y in np.linspace(-1,1,29)],False)
    bar("gold",0,s*.946,0,1.43,.148,.05)
    for j in range(31): bar("brass",-.68+.045*j,s*.946,.025,.012,.126)
    bar("gold",s*.694,0,0,.046,1.89,.05)
disc("paper",0,.061,.17,.371,.042)
ball("petrol",(0,.002,.2),(.151,.162,.02))
put("petrol",tm.convex.convex_hull([(x,y,z) for z in [.196,.211] for x,y in [(-.148,.044),(.148,.044),(0,.332)]]))
save("oil_pouch")

lathe("navy",[(-1,0),(-1,.31),(-.78,.48),(.69,.48),(.91,.29),(.91,0)])
for s in [-1,1]:
    for y in [.53,.71]: ring("steel",0,s*y,0,.48,.48,.041,"xz")
    bar("dark",s*.424,0,.22,.083,.946,.097)
lathe("foil",[(.88,.267),(1.065,.267),(1.08,0)])
bar("edge",0,0,.464,.714,.632,.084)
bar("lcd",0,0,.512,.645,.535)
tube("mint",[(x,y,.53) for x,y in [(-.307,0),(-.16,0),(-.087,.166),(.031,-.17),(.136,.06),(.18,0),(.31,0)]],.024)
for a in angles[::3]:
    bar("dark",.27*sin(a),.989,.27*cos(a),.023,.136,.023)
save("shock_capsule")

forms="packing returns test inspection drone latch work_order test_order shift ledger service shipping overhaul".split()
for i,name in enumerate(forms):
    color=["petrol","wine","navy","plum","blue","blue","amber","petrol","grape","wine","navy","blue","petrol"][i]
    plan=i in [4,5,12]
    ink="ice" if plan else color
    bar(color,0,0,-.09,1.58,2.14,.14)
    bar(color,-.753,0,0,.107,2.13,.118)
    for j in range(3):
        bar("blue" if plan else "paper",.036+j*.013,.01*j,.032*j,1.363,1.942,.031,(2-j)*.017)
    for j in range(2):
        bar("gold" if plan else color,.774,.653-.12*(i%6)-.39*j,.003,.157,.29,.032)
    for y in [-.677,0,.677]:
        ring("steel",-.717,y,.063,.118,.09,.018,"xz")
    bar(ink,-.19,.746,.085,.681,.089)
    for j in range(4):
        bar(ink,.262+.104*j,.746,.085,.063,.128 if (i+1)&(1<<j) else .044)
    bar(ink,.032,.602,.085,1.209,.021)
    if plan:
        for j in range(11):
            bar("petrol",0,.49-.108*j,.084,1.154,.008,.006)
            bar("petrol",-.541+.108*j,-.05,.084,.008,1.08,.006)
        if i==4:
            for s in [-1,1]:
                bar(ink,0,0,.095,.956,.032,.012,s*.71)
                for t in [-1,1]: ring(ink,s*.351,t*.3,.1,.162,.162,.015)
            bar("mint",0,0,.111,.206,.36)
        else:
            for r in [.11,.236,.416]: ring(ink,0,0,.1,r,r,.014,"xy",.41 if i==5 else 1)
            for a in np.arange(8)*pi/4:
                bar("mint",.343*cos(a),.343*sin(a),.11,.143,.039,.011,a)
            if i==5: bar(ink,0,-.11,.12,.057,.2)
        bar(ink,.03,-.673,.09,1.2,.019)
        bar(ink,.399,-.78,.09,.404,.079)
    else:
        columns=2+i%4
        rows=5+i%5
        for j in range(rows+1): bar(ink,.039,.474-j*1.032/rows,.086,1.163,.009)
        for j in range(columns+1): bar(ink,-.543+j*1.163/columns,-.042,.086,.01,1.04)
        for j in range(rows):
            y=.474-(j+.5)*1.032/rows
            bar(ink,-.485+.23/columns,y,.09,.48/columns,.034)
            if i in [2,7,10]:
                x=.024+.197*sin(j*2+i)
                disc("red",x,y,.106,.028)
                if j: tube("red",[(prev,y+1.032/rows,.106),(x,y,.106)],.01)
                prev=x
            else:
                for k in range(1,columns):
                    bar(ink,-.55+1.163*(k+.5)/columns,y,.09,(.35+.123*((i*j+k)%4))/columns,.028)
        ring("red",.399,-.683,.113,.14,.14,.018,"xy",1 if i%2 else .32)
        bar("red",.399,-.683,.116,.213,.046,.011,.32)
        for j in range(12): bar("navy",-.494+j*.041,-.754,.089,.014+.009*(j%2),.164)
    if i in [0,2,6,7,10]:
        bar("foil",0,.984,.093,.604,.162,.07)
        ring("steel",0,1.089,.077,.124,.096,.026)
    save("doc_"+name)

bar("onyx",0,0,0,.97,2.06,.27)
ring("gold",0,0,.137,.45,.994,.022,"xy",.16)
bar("lcd",0,.544,.142,.794,.592,.042)
for k in range(5): bar("mint",-.26+.13*k,.432+.035*k,.168,.075,.105+.07*k)
for j in range(3):
    y=.06-.347*j
    bar("dark",0,y,.156,.718,.263,.064)
    disc("gold",0,y,.193,.049)
    for s in [-1,1]:
        bar("paper",s*.23,y,.194,.12,.023)
    bar("paper",.23,y,.194,.024,.12)
bar("dark",0,-.241,-.133,.752,1.286,.035)
for j in range(4): bar("edge",0,-.59+j*.061,-.155,.55,.021)
save("remote_rare")

# Relics
palette.update(sapphire="ffffff", frost="e1fcff", aqua="39bcd7", cobalt="3456c5", violet="9255ed")

def glint(center, radius, radial=False):
    # A four-pointed jewel with a raised centre and a closed back.
    edge = [(sin(a)*(.78 if i%2==0 else .28),cos(a)*(1 if i%2==0 else .28),0)
            for i,a in enumerate(np.arange(8)*tau/8)]
    faces = [(8,i,(i+1)%8) for i in range(8)] + [(9,(i+1)%8,i) for i in range(8)]
    mesh = tm.Trimesh(np.array(edge+[(0,0,-.22),(0,0,.22)])*radius,faces,process=False)
    if radial:
        mesh.apply_transform(tm.geometry.align_vectors([0,0,1],center))
    put("frost",mesh,center)

ball("sapphire",(0,0,0),.72,4)
ring("gold",0,0,0,.74,.74,.037)
for z in [-.058,.058]:
    ring("brass",0,0,z,.719,.719,.012)
# Gold orbital rail and inset stones.
axis = np.array([cos(.69),sin(.69),0])
cross = np.array([-sin(.69)*.56,cos(.69)*.56,.828])
def orbit(a):
    return axis*cos(a) + cross*sin(a)
tube("gold",[orbit(a) for a in angles],.031,12,True)
for a in [0,pi/2,pi,pi*1.5]:
    at = orbit(a)
    ball("gold",at,.085)
    ball("aqua",at+at*.035,.063)
for a in [.16,.32,pi+.16,pi+.32]:
    ball("gold",orbit(a),.045)
glint((-.50,.31,.422),.176,True)
glint((-.31,.523,.391),.073,True)
save("lincoln_orb")

# The blade's lenticular section has separate planar bevels on both faces.
blade = [(-.25,.116,.052),(-.12,.162,.074),(.18,.193,.079),
         (.42,.176,.073),(.69,.127,.058),(.92,.057,.03),(1.06,.001,.001)]
for side in [-1,1]:
    for face in [-1,1]:
        for mat,start,end in [("frost",(.78,.41),(1,0)),
                              ("aqua" if side*face<0 else "cobalt",(.08,1),(.78,.41)),
                              ("ice",(0,1.12),(.08,1))]:
            rows = [[(side*x*w,y,face*z*h) for x,z in (start,end)] for y,w,h in blade]
            grid(mat,rows if side*face==1 else rows[::-1],wrap=False)
    pts = [(side*x,y,0) for x,y in [(0,-.241),(.18,-.242),(.31,-.195),(.393,-.114)]]
    tube("gold",pts,.043,20)
    ball("gold",pts[-1],.051)
    ball("aqua",(side*.391,-.103,.024),.034)
lathe("grape",[(-.93,.085),(-.88,.076),(-.41,.076),(-.32,.11)])
for i in range(7):
    y = -.853+i*.071
    tube("violet",[(.077*sin(a),y+.032*cos(a),.077*cos(a)) for a in angles],.021,10,True)
for y in [-.89,-.36]:
    ring("gold",0,y,0,.092,.092,.025,"xz")
ball("gold",(0,-.97,0),(.119,.11,.104))
ball("gold",(0,-.254,0),(.16,.17,.115))
for face in [-1,1]:
    ball("violet",(0,-.97,.064*face),.064)
    ball("cobalt",(0,-.248,.079*face),(.112,.123,.066))
    glint((0,-.242,.145*face),.079)
    for y,r in [(-.03,.036),(.075,.022),(.15,.012)]:
        ball("gold",(0,y,face*.085),r)
for pieces in parts.values():
    for mesh in pieces:
        mesh.apply_transform(tm.transformations.rotation_matrix(-.70,[0,0,1]))
save("blink_dagger")

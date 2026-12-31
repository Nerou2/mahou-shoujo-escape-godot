"""Bake the eight portable item exhibits. Run with Python, numpy and trimesh."""
from math import cos, sin, pi, tau

import numpy as np
import trimesh as tm

from build_equipment import FINISH, export, gem, grid, parts, pipe


PORTABLE_FINISH = {
    "Ink": ("192944", .41, .15), "Slate": ("405576", .36, .26),
    "Alloy": ("7e99ae", .3, .52), "Ice": ("b9cad4", .32, .09),
    "Gold": ("f0ad47", .26, .53), "Honey": ("d18134", .31, .52),
    "Light": ("ffda83", .27, .18), "Flame": ("d34c24", .32, .08),
    "Coral": ("d4364c", .33, .15), "Foil": ("89a2bb", .4, .26),
    "Lagoon": ("11626d", .31, .14), "Aqua": ("239d96", .32, .1),
    "Pine": ("20515a", .72, .0), "Teal": ("266562", .66, .0),
    "Seafoam": ("53a693", .58, .0), "Vanilla": ("cdb48c", .48, .02),
    "Velvet": ("492b76", .71, .0), "Silk": ("643887", .54, .08),
    "Lilac": ("9d68c4", .36, .15), "Grape": ("42277c", .22, .29),
    "Violet": ("5837b7", .18, .25), "Iris": ("8555e4", .2, .25),
    "Mist": ("b68aec", .2, .1), "Spark": ("73ebff", .22, .08)
}


def rotate(x=0, y=0, z=0):
    return tm.transformations.euler_matrix(x, y, z)[:3, :3]


def save(name, x=0, y=0, z=0):
    # The pixel inspection camera looks from +Y with -Z pointing up on screen.
    orientation = rotate(-pi/2) @ rotate(x, y, z)
    for batch in parts.values():
        for mesh in batch:
            mesh.vertices = mesh.vertices @ orientation.T
            assert np.isfinite(mesh.vertices).all()
    export("gear/" + name)


def stroke(mat, path, r, sides=10):
    pipe(mat, path, r, sides)
    parts[mat][-1].invert()


def bezier(a, b, c, d, n=18):
    t = np.linspace(0, 1, n)[:, None]
    return np.array([(1-t)**3, 3*t*(1-t)**2, 3*t*t*(1-t), t**3])[:, :, 0].T @ [a,b,c,d]


def ring(mat, center, radius, wire, axis=(0,0,1)):
    mesh = tm.creation.torus(radius, wire, major_sections=48, minor_sections=10)
    mesh.apply_transform(tm.geometry.align_vectors([0,0,1], axis))
    parts[mat].append(mesh.apply_translation(center))


def turn(mat, pos, profile, axis=(0,0,1), steps=48):
    mesh = tm.creation.revolve(profile, sections=steps)
    mesh.apply_transform(tm.geometry.align_vectors([0,0,1], axis))
    parts[mat].append(mesh.apply_translation(pos))


def disk(mat, pos, r, depth, axis=(0,0,1), bevel=.012, steps=48):
    h = depth / 2
    b = min(bevel, h*.75, r*.25)
    turn(mat, pos, [(0,-h), (r-b,-h), (r,-h+b), (r,h-b), (r-b,h), (0,h)], axis, steps)


def plate(mat, outline, z, depth, bevel=.012, tilt=None, center=(0,0,0), triangles=None):
    # CCW outlines, with separate flat caps and narrow rolled edges.
    edge = np.array(outline, dtype=float)
    mid = edge.mean(axis=0)
    extent = np.ptp(edge, axis=0)
    inner = mid + (edge-mid)*(1 - np.minimum(.45, 2*bevel/extent))
    h = depth/2
    b = min(bevel, h*.8)
    section = [(inner,h), (edge,h-b), (edge,-h+b), (inner,-h)]
    rows = [np.column_stack((np.vstack((pts,pts[0])), np.full(len(pts)+1,z+at))) for pts,at in section]
    grid(mat, rows)
    if triangles is None:
        triangles = [[0,j,j+1] for j in range(1,len(edge)-1)]
    for face, direction in [(rows[0],1),(rows[-1],-1)]:
        parts[mat].append(tm.Trimesh(face[:-1], np.array(triangles)[:,::direction], process=False))
    for mesh in parts[mat][-3:]:
        if tilt is not None:
            mesh.vertices = mesh.vertices @ tilt.T
        mesh.apply_translation(center)


def block(mat, pos, size, bevel=.012, tilt=None):
    x,y,d = size
    x,y = x/2,y/2
    r = min(bevel,x*.7,y*.7)
    outline = []
    for i,(a,b) in enumerate([(1,1),(-1,1),(-1,-1),(1,-1)]):
        for t in np.linspace(i*pi/2,(i+1)*pi/2,4):
            outline.append((a*(x-r)+r*cos(t), b*(y-r)+r*sin(t)))
    plate(mat, outline, 0, d, bevel, tilt, pos)


def pouch():
    # Sealed perimeter with a puffed, slightly crimped foil belly.
    shape = [(-.98,.84),(-.91,.84),(.57,.83),(.65,.82),(.89,.255)]
    def face(u,v,side=1):
        width = np.interp(v, *zip(*shape))
        inflate = max(0,1-(abs(u)/.94)**5) * max(0,1-abs((v+.03)/.93)**6)
        fold = .018*cos(22*u+v*7)*abs(u)**2 + .011*sin(17*v+8*u)*abs(v)**3
        return [u*width, v, side*(.028+(.26+fold)*inflate)]
    for side in (1,-1):
        for lo,hi,mat in [(-.98,-.82,"Foil"),(-.82,-.75,"Ice"),(-.75,-.68,"Lagoon"),
                          (-.68,.31,"Aqua"),(.31,.39,"Lagoon"),(.39,.65,"Ice"),(.65,.89,"Foil")]:
            grid(mat, [[face(u,v,side) for u in np.linspace(side,-side,37)]
                       for v in np.linspace(lo,hi,max(3,int(26*(hi-lo))))])
        for y in [-.93,-.89]:
            stroke("Slate", [face(x,y,side) for x in (-.98,.98)], .009)
        for sign in (-1,1):
            stroke("Alloy", [face(sign*.963,v,side) for v in np.array(shape)[:,0]], .012)
            stroke("Lagoon", [face(sign*.84,v,side) for v in np.linspace(-.78,.61,18)], .014)
    for y in [.498,.568]:
        stroke("Lagoon", [face(u,y) for u in np.linspace(-.78,.78,24)],.012,8)
    for sign in (-1,1):
        grid("Foil", [[face(sign,v,side) for side in (-sign,sign)] for v in np.array(shape)[:,0]])
    for y in [-.98,.89]:
        block("Foil",(0,y,0),(face(1,y)[0]*2,.024,.06),.008)
    # Raised, enamel lightning on the front. Batch markings on the reverse.
    disk("Lagoon",(0,-.18,.232),.491,.129)
    ring("Ice",(0,-.18,.30),.453,.013)
    bolt = [(.14,.38),(-.31,-.22),(-.055,-.22),(-.14,-.70),(.31,-.09),(.058,-.09)]
    for mat,k,z in [("Ink",.86,.308),("Gold",.78,.333)]:
        outline = [(u*k,(v+.16)*k-.18) for u,v in bolt]
        plate(mat,outline,z,.031,.008,triangles=[(0,1,2),(0,2,5),(2,3,5),(5,3,4)])
    block("Ice",(0,-.16,-.296),(.8,.64,.036),.04)
    for i in range(13):
        block("Ink",(-.302+i*.05,-.28,-.319),(.013+.01*(i%3),.22,.012),.003)
    for y,w in [(.05,.63),(-.05,.45)]:
        block("Lagoon",(0,y,-.319),(w,.04,.012))
    for mat,y,r,h in [("Ice",.881,.258,.084),("Slate",.956,.19,.09),("Alloy",1.095,.216,.22)]:
        disk(mat,(0,y,0),r,h,(0,1,0))
    for a in np.arange(24)*tau/24:
        block("Foil",(.213*sin(a),1.093,.213*cos(a)),(.026,.164,.024),.008,rotate(y=a))
    save("energy_pouch",.13,-.26,-.11)


def screwdriver():
    axis = (0,1,0)
    disk("Alloy",(0,-.52,0),.077,1.2,axis)
    # Flatten the shaft to a broad, chisel-ground slotted tip.
    for mat,levels in [("Alloy",[(-1.08,.077,.077),(-1.19,.12,.044),(-1.27,.126,.037)]),
                       ("Slate",[(-1.27,.126,.037),(-1.43,.129,.026),(-1.47,.129,.007)])]:
        grid(mat, [[(w*cos(a),y,d*sin(a)) for a in np.linspace(tau,0,33)] for y,w,d in levels])
    block("Steel",(0,-1.47,0),(.257,.013,.016),.003)
    turn("Flame",(0,0,0),[(0,.04),(.26,.04),(.277,.12),(.242,.32),(.254,.53),
                          (.298,.94),(.289,1.16),(.24,1.27),(.14,1.3),(0,1.3)],axis)
    for mat,y,r,h in [("Gunmetal",-.02,.14,.13),("Ink",.065,.322,.154),
                      ("Alloy",.029,.331,.034),("Ink",1.24,.269,.10),("Gold",1.30,.202,.042)]:
        disk(mat,(0,y,0),r,h,axis)
    for a in np.arange(8)*tau/8:
        for mat,w,offset in [("Ink",.055,0),("Gold",.027,.048)]:
            path = [(sin(a)*(r+offset),y,cos(a)*(r+offset)) for y,r in
                    [(.23,.219),(.31,.228),(.53,.245),(.94,.282),(1.1,.278),(1.16,.257)]]
            stroke(mat,path,w)
            for pt in (path[0],path[-1]):
                gem(mat,pt,w,1)
    for y in [0.165,0.20,1.18]:
        ring("Honey",(0,y,0),.266 if y<1 else .284,.012,axis)
    save("screwdriver",.12,-.13,-.735)


def wedge():
    # Side cheeks, a ribbed TPU ramp and a darker non-slip sole.
    side = [(-1.17,-.36),(1.07,-.36),(1.07,.38),(.94,.38),(-1.17,-.205)]
    plate("Slate",side,0,1.11,.044)
    block("Ink",(-.05,-.391,0),(2.25,.104,1.14),.035)
    angle = .27
    R = rotate(z=angle)
    for mat,height,d in [("Alloy",.093,.068),("Honey",.143,.086)]:
        block(mat,(-.075,height,0),(2.225,d,1.155),.022,R)
    for i in range(9):
        x = -.979+i*.231
        block("Gold",(x,.213+(x+.075)*np.tan(angle),0),(.19,.087,1.11),.033,R)
    for side in [-1,1]:
        plate("Ink",[(-.70,-.29),(.927,-.29),(.927,.215)],.554*side,.024,.01)
        for i in range(3):
            block("Gold",(.26+i*.17,-.168,.571*side),(.075,.17,.015),.008,rotate(z=-.45))
        for x,y in [(-.86,-.263),(.969,.274)]:
            disk("Steel",(x,y,.565*side),.046,.035,steps=16)
    for x in np.linspace(-1.06,.956,11):
        block("Slate",(x,-.454,0),(.084,.036,1.03))
    save("door_wedge",.48,-.62,-.05)


def grip_mat():
    # A continuous rolled lip, with contrasting top and backing, open at both ends.
    block("Pine",(0,-.088,.25),(1.7,.104,1.94),.04)
    block("Teal",(0,-.015,.25),(1.7,.066,1.94),.034)
    for x in np.linspace(-.675,.675,5):
        for z in np.linspace(-.29,1.01,5):
            block("Seafoam",(x,.022,z),(.304,.055,.285),.025)
    for sign in (-1,1):
        block("Seafoam",(sign*.832,.016,.26),(.036,.05,1.88))
    for z in np.linspace(-.54,1.14,10):
        block("Teal",(0,-.141,z),(1.57,.026,.068),.012)
    angles = np.linspace(0,3.75*pi,108)
    def spiral(x,t,delta=0):
        r = .373-.022*t+delta
        return (x,.281-r*cos(t),-.715-r*sin(t))
    for mat,lo,hi in [("Pine",.058,.013),("Teal",.013,-.025),("Seafoam",-.025,-.066)]:
        if mat != "Teal":
            d = lo if mat == "Pine" else hi
            grid(mat,[[spiral(x,t,d) for x in [-.85,.85]] for t in (angles if d==hi else angles[::-1])])
        for x in [-.85,.85]:
            grid(mat,[[spiral(x,t,d) for d in (lo,hi)] for t in (angles if x<0 else angles[::-1])])
    for t in np.linspace(1.8,4.8,11):
        stroke("Teal", [spiral(x,t,.058) for x in [-.824,.824]],.009)
    grid("Teal", [[spiral(x,angles[-1],d) for x in [-.85,.85]] for d in [-.066,.058]])
    for sign in [-1,1]:
        stroke("Pine",[spiral(.85*sign,t,-.066) for t in angles],.009,6)
    save("grip_mat",.735,-.56,-.10)


def magnet_hook():
    # Pot magnet, recessed poles on the mounting face and a bent brass shank.
    for mat,z,r,d in [("Ink",-.395,.727,.17),("Alloy",-.23,.76,.314),
                      ("Coral",-.245,.768,.195),("Steel",-.066,.75,.058),
                      ("Slate",-.035,.622,.042),("Foil",-.017,.571,.048),
                      ("Honey",.033,.269,.128),("Gold",.099,.208,.08)]:
        disk(mat,(0,.55,z),r,d,bevel=.029)
    for sign in [-1,1]:
        disk("Steel",(sign*.302,.55,-.483),.262,.04)
        for i in range(2 if sign>0 else 1):
            block("Ink",(sign*.302,.55,-.506),(.19,.039,.016),tilt=rotate(z=i*pi/2 if sign>0 else 0))
    for a in np.arange(6)*tau/6:
        x,y = .475*sin(a),.55+.475*cos(a)
        disk("Gunmetal",(x,y,.019),.057,.044,steps=8)
        block("Ink",(x,y,.042),(.072,.018,.01),.004,rotate(z=a))
        block("Slate",(.76*sin(a),.55+.76*cos(a),-.242),(.072,.029,.2),.01,rotate(z=-a))
    # The shank runs out along +Z, curves towards -Y, then returns along +Y.
    arc = [(0,.29+.26*cos(a),.265+.26*sin(a)) for a in np.linspace(0,pi/2,18)]
    bend = [(.358-.358*cos(a),-.834-.358*sin(a),.525) for a in np.linspace(0,pi,36)]
    stroke("Gold",[(0,.55,.065)]+arc+[(0,-.55,.525)]+bend+[(.716,-.72,.525)],.097,20)
    gem("Light",(.716,-.719,.525),(.101,.107,.101),3)
    for y in [.042,.193]:
        disk("Honey",(0,y,.525),.127,.054,(0,1,0))
    disk("Ink",(0,.118,.525),.115,.114,(0,1,0))
    save("magnet_hook",.48,-.50,.04)


def silence():
    # Folded brocade charm with a knotted cord, gold edging and hanging fringes.
    shape = [(-.704,-.76),(.704,-.76),(.704,.351),(.385,.719),(-.385,.719),(-.704,.351)]
    plate("Velvet",shape,0,.197,.052)
    for side in [1,-1]:
        plate("Silk",np.array(shape)*.949,.102*side,.075,.035)
        for mat,s,r in [("Gold",.835,.022),("Lilac",.754,.01)]:
            line = [(s*x,s*y,.149*side) for x,y in shape+[shape[0]]]
            stroke(mat,line,r)
        for x in [-.451,.451]:
            block("Light",(x,-.488,.148*side),(.086,.086,.023),.006,rotate(z=pi/4))
        for x in [-.145,.145]:
            ring("Honey",(x,.483,.151*side),.071,.017)
            disk("Velvet",(x,.483,.146*side),.054,.014)
            stroke("Light",[(x,.483,.163*side),(x*.62,.609,.20*side),(0,.724,.132*side)],.031)
    block("Light",(-.36,-.061,.16),(.16,.215,.058))
    plate("Light",[(-.29,-.169),(-.047,-.368),(-.047,.247),(-.29,.046)],.16,.058,.009)
    for side in [1,-1]:
        block("Light",(.257,-.061,.169),(.36,.068,.049),.019,rotate(z=side*.79))
        curve = bezier([0,.765,.07],[side*.962,1.248,.05],[side*.34,1.417,-.125],[0,.748,0],32)
        stroke("Gold",curve,.047)
        stroke("Gold",[(0,.35,-.15),(.33*side,-.056,-.15),(0,-.482,-.15)],.025)
    block("Gold",(0,-.056,-.16),(.194,.194,.034),.02,rotate(z=pi/4))
    gem("Honey",(0,.754,0),(.142,.112,.166))
    ring("Light",(0,.768,0),.135,.024,(0,1,0))
    for i in [-1,0,1]:
        x = i*.319
        for j in range(-2,3):
            stroke("Gold" if j%2 else "Light", [(x,-.77,0),(x+.013*j,-.90,0),(x+.041*j,-1.113+.035*abs(i),.016*j)],.019)
        disk("Honey",(x,-.841,0),.073,.094,(0,1,0))
        ring("Light",(x,-.855,0),.072,.012,(0,1,0))
    save("silence",.12,.24,.087)


def watch():
    turn("Honey",(0,0,0),[(0,-.218),(.78,-.20),(.932,-.152),(.99,-.062),
                          (.99,.066),(.942,.169),(.821,.189),(0,.189)],steps=80)
    for mat,z,r,w in [("Gold",-.107,.967,.028),("Gold",.127,.927,.074),
                      ("Light",.162,.886,.032),("Ink",.172,.818,.028),("Honey",.041,.991,.02)]:
        ring(mat,(0,0,z),r,w)
    disk("Vanilla",(0,0,.192),.811,.032,steps=80)
    for i in range(60):
        a = tau*i/60
        major = i%5 == 0
        r = .691 if major else .747
        block("Ink" if major else "Honey",(r*sin(a),r*cos(a),.212),
              (.052,.164,.022) if major else (.02,.064,.013),.006,rotate(z=-a))
        if major:
            gem("Honey",(.578*sin(a),.578*cos(a),.216),.023,1)
    ring("Honey",(0,0,.211),.534,.009)
    ring("Honey",(0,0,.211),.487,.005)
    # Raised, separately layered hands with a red counterbalanced second hand.
    for a,length,z in [(0,.57,.237),(2.122,.441,.263)]:
        plate("Ink",[(-.041,-.101),(.041,-.101),(.057,length*.71),(0,length),(-.057,length*.71)],
              z,.023,.007,rotate(z=-a))
        block("Gold",(.46*length*sin(a),.46*length*cos(a),z+.014),(.021,.40*length,.01),.005,rotate(z=-a))
    stroke("Coral",[(.16,.149,.289),(-.474,-.434,.289)],.012)
    disk("Honey",(0,0,.292),.104,.055)
    disk("Light",(0,0,.324),.052,.022)
    # Winding crown, bail and side pusher.
    for a,h,r in [(0,.23,.155),(.724,.18,.118)]:
        axis = np.array([sin(a),cos(a),0])
        disk("Honey",axis*1.03,r*.58,.16,axis)
        disk("Gold",axis*(1+h*.73),r,.114,axis)
        for i in range(16):
            b = i*tau/16
            u = np.array([cos(a)*sin(b),-sin(a)*sin(b),cos(b)])
            stroke("Honey",[axis*t+u*r for t in (1+h*.73-.041,1+h*.73+.041)],.012,6)
    ring("Gold",(0,1.191,-.052),.206,.036)
    disk("Gold",(0,0,-.213),.767,.047)
    disk("Honey",(0,0,-.239),.648,.022)
    ring("Light",(0,0,-.254),.59,.016)
    for a in np.arange(8)*pi/4:
        plate("Gold",[(0,.064),(.102,.216),(0,.497),(-.102,.216)],-.264,.034,.012,rotate(z=a))
    disk("Ink",(0,0,-.274),.116,.04)
    save("watch",.24,.285,.125)


def stone():
    # Diamond-cut girdle. Split vertices at every facet for flat highlights.
    outline = np.array([(-.992,.221),(0,-1.05),(.992,.221),(.563,.853),(-.563,.853)])
    def face(mat, *verts):
        parts[mat].append(tm.Trimesh(verts,[[0,i,i+1] for i in range(1,len(verts)-1)],process=False))
    for side in [-1,1]:
        def xyz(x,y,z):
            return (side*x,y,z*side)
        a,b,c,d,e = [xyz(x,y,.076) for x,y in outline]
        p,q,r,s = xyz(-.485,.218,.377),xyz(0,-.498,.316),xyz(.485,.218,.377),xyz(0,.783,.336)
        center = xyz(0,.14,.54)
        for color,tri in [("Mist",(a,p,e)),("Iris",(e,p,s)),("Violet",(e,s,d)),
                          ("Mist",(s,r,d)),("Iris",(d,r,c)),("Grape",(a,b,p)),
                          ("Violet",(p,b,q)),("Grape",(q,b,r)),("Iris",(r,b,c)),
                          ("Iris",(p,center,s)),("Violet",(s,center,r)),
                          ("Violet",(p,q,center)),("Grape",(center,q,r))]:
            face(color,*tri)
        # Four-point crystalline inlay follows the slope of the gem.
        points = [(0,.664,.393),(-.108,.245,.503),(-.428,.165,.408),(-.104,.071,.488),
                  (0,-.41,.362),(.104,.071,.488),(.428,.165,.408),(.108,.245,.503)]
        for j in range(8):
            face("Spark" if j%2 else "Ice", xyz(0,.156,.635),xyz(*points[j]),xyz(*points[(j+1)%8]))
        for sign in [-1,1]:
            gem("Gold",xyz(sign*.623,.469,.225),(.064,.093,.063),1)
    for i,(x,y) in enumerate(outline):
        u,v = outline[(i+1)%len(outline)]
        face("Grape",(x,y,.076),(x,y,-.076),(u,v,-.076),(u,v,.076))
        stroke("Gold",[(x,y,0),(u,v,0)],.023)
        gem("Honey",(x,y,0),.049,2)
    save("stone",.114,-.184,-.048)


if __name__ == "__main__":
    FINISH.update(PORTABLE_FINISH)
    pouch()
    screwdriver()
    wedge()
    grip_mat()
    magnet_hook()
    silence()
    watch()
    stone()

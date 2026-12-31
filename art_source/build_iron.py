"""Build Iron's inspection mesh. Field sprites are drawn by bake_iron.cjs."""

from build_pixel_props import Model

BLACK, JOINT, GUN, PLATE = '111827', '263040', '3d4f63', '627b8f'
EDGE, SILVER, BONE = '91afbd', 'bed3d3', 'f2ead0'
RED, RUST, GOLD, FIRE, LIGHT = 'b33924', '77302b', 'ed8a23', 'ffbf33', 'fff6ad'


def core(m, y, z, r, axis='z'):
    for i, (size, c) in enumerate([(1.14, BLACK), (1.02, EDGE), (.91, JOINT), (.77, GOLD),
                                  (.67, BLACK), (.54, RED), (.45, FIRE), (.3, LIGHT)]):
        m.disc(0, y, z+i*.68, size*r, 1.5, c, axis, 16, .34)
    for a in range(0, 360, 45):
        with m.turn((0,y,z), a, 'z'):
            m.box(0, y+r, z+1.6, 2.7, 2.6, 1.2, GUN, .2)
            m.box(0, y+r, z+2.3, 1.5, .8, .4, BONE)


def torso(m):
    b, d = m.box, m.disc
    # Rear power pack and two shrouded exhaust stacks.
    b(0,60,-13,34,35,13,BLACK,2,3)
    b(0,62,-19,22,27,5,GUN,1,2)
    for y in range(53,73,4):
        b(0,y,-22,16,2.2,3,JOINT,.5)
        b(0,y+.55,-23.6,14,.7,.5,EDGE)
    for s in [-1,1]:
        x = s*17
        d(x,68,-14,5,30,GUN,'y',10,1)
        for y in (55,74,81):
            d(x,y,-14,5.6,3,PLATE,'y',10,.5)
        d(x,83,-14,3.9,1,BLACK)
        d(x,83.6,-14,2.4,.5,RED)
        b(x,64,-19,4,10,2,GOLD,.4)
        b(x,65,-20,1.7,6,1,FIRE)
    # Floating waist, bolted belt and articulated abdominal armour.
    b(0,36,0,34,11,21,GUN,2,3)
    b(0,36,10,15,10,6,BLACK,1.1,1.5)
    b(0,37,13.5,10,5,1.8,PLATE,.6)
    b(0,37,14.6,5,1.6,.6,FIRE)
    d(0,46,0,13,13,BLACK,'y',12)
    for y in (42,46,50):
        b(0,y,0,28,3.2,22,PLATE,1,4)
        b(0,y,11,18,2.4,2,GUN,.4)
    b(0,61,0,44,27,28,GUN,3.5,6)
    b(0,68,0,49,12,26,PLATE,2.6,5)
    for s in (-1,1):
        for i in range(3):
            b(s*20,52+4*i,9,5,2,6,BLACK,.5,1)
        with m.turn((s*15,64,12),s*16,'z'):
            b(s*15,66,12,18,14,10,PLATE,2,3)
            b(s*16,70,17,13,2.4,1.4,SILVER,.4)
            b(s*18,64,17.3,8,3.8,1.5,JOINT)
            b(s*18,64,18.2,6,1.7,.7,FIRE)
        b(s*14,37,11,5.5,8,5,JOINT,1,1)
        b(s*14,38,14,3,4,1,GOLD,.3)
    core(m,60,16,10.7)
    # Recessed helmet, brow and face grille.
    d(0,75,0,10,9,BLACK)
    b(0,82,1,22,18,20,JOINT,2.5,4)
    b(0,88,0,24,11,21,PLATE,2.8,4)
    b(0,91,-1,9,6,22,GUN,1.2,1.5)
    b(0,92,1,3.3,4.8,20,GOLD,.7,1)
    b(0,83,10,21,7,5,BLACK,1.1,2)
    for s in (-1,1):
        with m.turn((s*5,83,13),s*12,'z'):
            b(s*5,86,12,11,3.4,4,EDGE,.6)
            b(s*5,83,13,9.7,2.6,1,RED)
            b(s*5,83.3,13.6,8.4,1.6,.6,FIRE)
        d(s*11,82,0,6,5,GUN,'x',10,.8)
        d(s*14,82,0,3,1,GOLD,'x')
        b(s*8.6,78,10,4,7,6,PLATE,1)
    b(0,78,12,11,7.5,6,GUN,1.4,2)
    for x in (-3,0,3): b(x,78,15,1.5,4.6,1.2,BLACK)
    b(0,83,14,3,2.8,2,LIGHT,.4)


def leg(m,s):
    b, d = m.box, m.disc
    x = 12*s
    b(x,27,0,13,15,14,JOINT,1,2)
    d(x,21,0,7,17,BLACK,'x')
    d(x+s*9,21,0,4.5,2,EDGE,'x')
    b(x,14,0,17,17,19,GUN,1.8,4)
    b(x,18,9,14,13,6,PLATE,1.5,2)
    b(x,20,12,11,3,2,GOLD,.5)
    for y in [12,15]: b(x,y,12,7,1,1,JOINT)
    b(x,5,4,19,10,27,BLACK,1,3)
    b(x,7,8,18,8,21,PLATE,1.5,3)
    b(x,5,18,11,4,2,JOINT,.4)
    for j in (-1,1): b(x+j*6,5,18,2,2,1,FIRE)
    for z in [-5,1,7,13]: b(x,1,z,20,2,3,GUN,.3)
    b(x,12,-10,8,12,4,JOINT,1)
    b(x,12,-12,4,9,1,RED)


def shoulder(m,s):
    b,d = m.box,m.disc
    x = 34*s
    d(s*27,65,0,9,17,JOINT,'x')
    b(x,65,0,22,23,27,JOINT,2,4)
    b(x,70,0,24,19,30,PLATE,3,5)
    b(x,76,1,24.7,7,29,EDGE,1.5,4)
    b(x,76,2,16,8,27,GUN,1,3)
    b(x,70,15,16,10,2,BLACK,.6,1)
    # Repeated hazard marks set into the shoulder plate.
    for i in (-5,0,5):
        with m.turn((x+i,70,16), -s*26, 'z'):
            b(x+i,70,16,3.2,7,1.5,FIRE,.3)
    d(s*46,68,0,7,2,BLACK,'x',12,.6)
    d(s*47,68,0,5,2,GOLD,'x',10,.4)
    d(s*48,68,0,3,2,GUN,'x')
    for j in (-1,1):
        d(x+j*7,62,13,1.5,2,SILVER,'z',8)
        b(x,70,-15,12,3,2,JOINT)
    for z in (-6,-2,2,6):
        b(x,80,z,10,1,2,BLACK)
    b(x,63,-14,11,4,2,RED,.5)


def piston(m,s):
    for i in [-1,1]:
        m.disc(36*s,52,i*4,3.2,22,SILVER,'y',8)
        m.disc(36*s,56,i*4,4.2,6,BLACK,'y',8)
    m.disc(36*s,48,0,7,16,JOINT,'x',10)
    m.disc(45*s,48,0,4.6,2,EDGE,'x',10)


def claw(m,s,pinch=0):
    b,d = m.box,m.disc
    x=37*s
    b(x,40,3,17,17,19,BLACK,1.8,4)
    b(x,41,3,19,14,21,GUN,1.8,3)
    b(x,44,3,20,6,22,PLATE,1.2,3)
    b(x,38,13,13,8,3,JOINT,1,1)
    d(x,39,14,4.3,2,EDGE,'z',10)
    d(x,39,15,3.1,2,BLACK,'z',10)
    d(x,39,16,2,1,FIRE,'z',10)
    d(x,32,5,8,5,GOLD,'y',10,.6)
    d(x,30,5,6,5,BLACK,'y',10)
    for j in [-1,1]:
        with m.turn((x+j*6,29,6),-j*pinch,'z'):
            d(x+j*6,29,6,3.6,9,JOINT,'z',10)
            d(x+j*6,29,11,2,2,SILVER,'z',8)
            with m.turn((x+j*6,28,6),j*17,'z'):
                b(x+j*6,23,6,5,12,9,GOLD,1,1)
                b(x+j*6,23,11,2.4,7,1,FIRE)
            with m.turn((x+j*9,18,6),-j*32,'z'):
                b(x+j*9,14,6,4.5,10,7,EDGE,1)
                b(x+j*9,11,6,3,4,6,SILVER,.6)


def chassis(m):
    torso(m)
    for s in (-1,1):
        leg(m,s)
        shoulder(m,s)
        piston(m,s)
        claw(m,s)


if __name__ == '__main__':
    mesh = Model()
    chassis(mesh)
    mesh.save('patrol-iron')

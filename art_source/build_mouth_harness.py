"""Build the three harness exhibits on the existing mouth pieces, keeping Core_* removable."""
from collections import defaultdict
from pathlib import Path
import numpy as np
import trimesh as tm

GEAR = Path(__file__).resolve().parents[1] / "items/models/gear"


def build(source, name, anchor, back):
    scene = tm.load(GEAR / source, force="scene")
    parts = defaultdict(list)

    def stud(point, normal):
        p = np.array(point)
        for material, radius, offset in [("Trim", .035, .019), ("Nickel", .026, .032)]:
            parts[material].append(tm.creation.icosphere(2, radius).apply_translation(p + normal * offset))

    def eye(point, radius, wire):
        loop = tm.creation.torus(radius, wire, major_sections=48, minor_sections=12)
        parts["Nickel"].append(loop.apply_translation(point))

    def strap(path, axis, width, rivets):
        path = np.array(path)
        tangent = np.gradient(path, axis=0)
        tangent /= np.linalg.norm(tangent, axis=1)[:, None]
        lateral = np.cross(tangent, axis) if axis else np.tile([1.,0.,0.], (len(path),1))
        lateral /= np.linalg.norm(lateral, axis=1)[:, None]
        normal = np.cross(lateral, tangent)
        for material, center, w, h in [("Hide", 0, width, .022), ("Trim", -width+.007, .008, .024), ("Trim", width-.007, .008, .024)]:
            a = np.linspace(0, 2*np.pi, 16, endpoint=False)
            c, s = np.cos(a), np.sin(a)
            u = center + w*np.sign(c)*abs(c)**.36
            v = h*np.sign(s)*abs(s)**.36
            vertices = path[:, None] + lateral[:, None]*u[:, None] + normal[:, None]*v[:, None]
            faces = []
            for i in range(0, (len(path)-1)*16, 16):
                for j in range(16):
                    p, q = i+j, i+(j+1)%16
                    faces.extend([(p,q,q+16), (p,q+16,p+16)])
            for j in range(1,15):
                last = (len(path)-1)*16
                faces.extend([(0,j+1,j), (last,last+j,last+j+1)])
            mesh = tm.Trimesh(vertices.reshape(-1,3), faces, process=False)
            if mesh.volume < 0:
                mesh.invert()
            parts[material].append(mesh)
        for index in rivets:
            stud(path[index], normal[index])

    # The cheek straps meet the center ring above the upper edge of each piece.
    x, y, z = anchor
    by, bz = back
    cy = .65 if name == "plug" else .55
    eye((0, cy, .76), .109, .022)
    for sign in (-1, 1):
        start = np.array((sign*x, y, z))
        end = np.array((sign*.078, cy-.07, .76))
        strap([start*(1-t)+end*t+[0,0,.065*np.sin(t*np.pi)] for t in np.linspace(0,1,33)],
              [0,0,1], .064, [2,9,27])
    # Wrap the crown around to the existing rear band.
    top = 1.43
    path = [(0, cy+.106, .76), (0, cy+.16, .76)]
    path += [(0, cy+.23+(top-cy-.23)*np.sin(t), (.76+bz)/2+(.76-bz)/2*np.cos(t))
             for t in np.linspace(0,np.pi,65)]
    path += [(0, v, bz) for v in np.linspace(cy+.16, by, 19)]
    strap(path, None, .079, [1,6,11,16,60,80,84])
    for material, color, metal, rough in [("Hide", [9,7,10,255], .08,.42),
                                          ("Trim", [3,2,4,255], .12,.31),
                                          ("Nickel", [169,172,185,255], .82,.23)]:
        mesh = tm.util.concatenate(parts[material])
        mesh.visual = tm.visual.TextureVisuals(material=tm.visual.material.PBRMaterial(
            name=material, baseColorFactor=color, metallicFactor=metal, roughnessFactor=rough))
        scene.add_geometry(mesh, node_name="Harness_"+material, geom_name="Harness_"+material)
    scene.export(GEAR / ("harness_"+name+".glb"))


if __name__ == "__main__":
    build("../bit_gag.glb", "bit", (.583, .098, .69), (.22, -.92))
    build("mouth_plug.glb", "plug", (.453, .133, .57), (.11, -.69))
    build("opener.glb", "opener", (.32, .075, .57), (0, -.78))

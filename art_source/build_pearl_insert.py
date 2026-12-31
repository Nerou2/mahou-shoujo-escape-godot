"""Blender 4.5: blender -b --disable-autoexec Pearl_3V_v3.blend -P build_pearl_insert.py
Run insert_standing.gd afterwards for both costumes. Never save over the source.
"""
from math import radians, sin, cos
from mathutils.bvhtree import BVHTree
from pathlib import Path

import bpy
from mathutils import Matrix, Vector

ART = Path(__file__).resolve().parent
scene = bpy.context.scene
parts = [obj for obj in scene.objects if obj.type == 'MESH' and obj.name[:2] in ('01', '02', '03')]
lid = next(obj for obj in parts if obj.name.startswith('01.1'))
emblem = next(obj for obj in parts if obj.name.startswith('01.3')).active_material
assert len(parts) == 13, 'Expected the 13 v3 assembly parts'

# Open the original bend and bring its foot closer to the middle of the cradle.
# Preserve the mating surfaces by applying the same offset to the inner controls.
def smooth(t):
    t = max(0., min(1., t))
    return t*t*(3.-2.*t)

for obj in parts:
    if obj.data.shape_keys:
        obj.data.shape_keys.key_blocks[2].value = .92
        mixed = obj.shape_key_add(name='Exhibit', from_mix=True)
        positions = [p.co.copy() for p in mixed.data]
        obj.shape_key_clear()
        for v, position in zip(obj.data.vertices, positions):
            v.co = position
    # Some control origins are local to their sockets, not the assembly origin.
    obj.data.transform(obj.matrix_world)
    obj.matrix_world = Matrix.Identity(4)
    for v in obj.data.vertices:
        _, y, z = v.co
        arm = smooth((y - 39.) / 20.)
        base = smooth((y - 21.5) / 14.) * smooth((z + 49.) / 24.) * smooth((34. - z) / 53.)
        v.co.z += 16. * (arm + (1.-arm)*base)
    obj.data.update()
bpy.context.view_layer.update()

# Keep the controls seated while giving the plate a soft waist and fuller shoulders.
for obj in parts:
    for v in obj.data.vertices:
        x, y, z = v.co
        waist = 1. - smooth(abs(z + 4.) / 34.)
        shell = 1. - smooth((y - 18.) / 15.)
        v.co.x *= 1. + shell * (.035 - .15 * waist)
    obj.data.update()


def finish(material, name, color, metal, rough):
    material.name = name
    material.diffuse_color = (*color, 1.)
    material.metallic = metal
    material.roughness = rough
    inputs = next(n for n in material.node_tree.nodes if n.type == 'BSDF_PRINCIPLED').inputs
    inputs['Base Color'].default_value = material.diffuse_color
    inputs['Metallic'].default_value = metal
    inputs['Roughness'].default_value = rough


rim = next(o for o in parts if o.name.startswith('01.2'))
finish(rim.data.materials[0], 'Rose champagne', (.92, .54, .37), .84, .24)
ramp = next(n.color_ramp for n in lid.active_material.node_tree.nodes if n.type == 'VALTORGB')
for stop, rgb in zip(ramp.elements, [(.83,.54,.69), (.59,.35,.62), (.39,.31,.61),
                                    (.40,.46,.76), (.24,.49,.72), (.47,.67,.82), (.84,.77,.89)]):
    stop.color = (*rgb, 1.)


# Form a single satin ribbon with an open centre. Both edges sit on the lens;
# the rounded section rolls the highlight across the stroke as the model turns.
badge = next(o for o in parts if o.name.startswith('01.3'))
badge.name = '01.3 Heart'
badge.modifiers.clear()
finish(emblem, 'Pearl ribbon', (.97, .91, .96), .32, .28)
cover = BVHTree.FromPolygons([v.co for v in lid.data.vertices],
                            [p.vertices[:] for p in lid.data.polygons])


def heart_inlay(half_width, half_height):
    outer = [(0, .46), (.36, 1.2), (1, .92), (1, .34),
             (1, -.18), (.32, -.64), (0, -1)]
    inner = [(0, .18), (.29, .72), (.65, .59), (.65, .26),
             (.65, -.07), (.24, -.40), (0, -.74)]

    def bezier(path, segment, t):
        a, b, c, d = (Vector(p) for p in path[3*segment:3*segment+4])
        s = 1 - t
        return a*s**3 + b*(3*s*s*t) + c*(3*s*t*t) + d*t**3

    # Mirror the two arcs at the cleft and the tip without duplicating vertices.
    arcs = [(bezier(outer, seg, i/24), bezier(inner, seg, i/24))
            for seg in range(2) for i in range(24)]
    arcs.append((Vector(outer[-1]), Vector(inner[-1])))
    arcs += [(Vector((-a.x,a.y)), Vector((-b.x,b.y))) for a,b in arcs[-2:0:-1]]
    points, faces = [], []
    section = [(0., .065), (.055, .130), (.17, .177), (.44, .212),
               (.76, .194), (.94, .139), (1., .065)]
    for i, (outside, inside) in enumerate(arcs):
        for j, (u, relief) in enumerate(section):
            p = outside.lerp(inside, u)
            x, z = half_width*p.x, 21.3 + half_height*p.y
            pos, _, _, _ = cover.ray_cast((x, -5., z), (0., 1., 0.))
            points.append((x, pos.y - relief, z))
            if j:
                a = i*len(section) + j
                b = ((i+1) % len(arcs))*len(section) + j
                faces.append((a-1, a, b, b-1))

    mesh = bpy.data.meshes.new('Heart ribbon')
    mesh.from_pydata(points, [], faces)
    mesh.materials.append(emblem)
    for polygon in mesh.polygons:
        polygon.use_smooth = True
    mesh.update()
    badge.data = mesh


# Compensate for the steep foreshortening of the portrait camera only.
heart_inlay(4.9, 8.6)

# The portrait looks along the raised front of the base.
cam = next(obj for obj in scene.objects if obj.type == 'CAMERA' and obj.name.startswith('01 '))
scene.camera = cam
# Set the long axis nearly horizontal. The positive end curves upwards naturally.
lift = radians(12)
tilt = radians(90) - lift
direction = Vector((0, -cos(tilt), sin(tilt)))
cam.location = Vector((0, 19, 0)) + 420 * direction
cam.rotation_mode = 'QUATERNION'
cam.rotation_quaternion = (-direction).to_track_quat('-Z', 'Y')
cam.data.ortho_scale = 62
for obj in parts:
    obj.hide_render = not obj.name.startswith(('01.', '02.', '03.1 ', '03.2 '))
scene.render.resolution_x = scene.render.resolution_y = 512
scene.render.resolution_percentage = 100
scene.render.film_transparent = True
scene.render.image_settings.file_format = 'PNG'
scene.render.image_settings.color_mode = 'RGBA'
scene.render.filepath = str(ART / 'pearl_insert_face.png')
scene.cycles.device = 'CPU'
scene.cycles.samples = 20
scene.view_settings.exposure = -2.15
bpy.ops.render.render(write_still=True)
heart_inlay(5.85, 5.75)

# Convert the spline gradient into a small portable glTF albedo texture.
bounds = [v.co.z for v in lid.data.vertices]
z0, z1 = min(bounds), max(bounds)
gradient = bpy.data.images.new("PearlFinish", width=16, height=256, alpha=False)
# Blender byte image pixels expect display-encoded values, while the ramp is linear.
gradient.pixels[:] = [(channel * .86) ** (1 / 2.2) if k < 3 else 1.0 for i in range(256)
                      for _ in range(16) for k, channel in enumerate(ramp.evaluate(i / 255.))]
gradient.pack()
uv = lid.data.uv_layers.new(name='PearlFinish')
for loop in lid.data.loops:
    z = lid.data.vertices[loop.vertex_index].co.z
    uv.data[loop.index].uv = (0.5, (.5 + 255 * (z - z0) / (z1 - z0)) / 256)
bpy.ops.object.select_all(action='DESELECT')
# The exhibition camera sees the face and the arm together on first open.
# Source axes: X across, Y along the arm, Z toward the front of the base.
side = Matrix(((0,0,1,0), (1,0,0,0), (0,1,0,0), (0,0,0,1)))
pose = Matrix.Rotation(-lift, 4, 'Y') @ side
model = Matrix.Scale(0.0205, 4) @ pose @ Matrix.Translation((0, -48, 0))
for obj in parts:
    obj.hide_render = False
    obj.hide_set(False)
    obj.select_set(True)
    obj.modifiers.clear()
    obj.data.transform(model)
    obj.data.update()
for mat in {m for obj in parts for m in obj.data.materials}:
    # Drop Blender-only procedural nodes. Use the source material swatches in Godot.
    rgb = tuple(mat.diffuse_color)
    metal, rough = mat.metallic, mat.roughness
    mat.node_tree.nodes.clear()
    shader = mat.node_tree.nodes.new('ShaderNodeBsdfPrincipled')
    output = mat.node_tree.nodes.new('ShaderNodeOutputMaterial')
    mat.node_tree.links.new(shader.outputs[0], output.inputs[0])
    if mat == lid.active_material:
        texture = mat.node_tree.nodes.new('ShaderNodeTexImage')
        texture.image = gradient
        texture.extension = 'EXTEND'
        mat.node_tree.links.new(texture.outputs['Color'], shader.inputs['Base Color'])
        # The underside receives little direct light in the inspection booth.
        mat.node_tree.links.new(texture.outputs['Color'], shader.inputs['Emission Color'])
        shader.inputs['Emission Strength'].default_value = .68
    else:
        shader.inputs['Base Color'].default_value = tuple(c * .56 for c in rgb[:3]) + (1,)
    shader.inputs['Metallic'].default_value = metal
    shader.inputs['Roughness'].default_value = max(.18, rough)
    if mat == emblem:
        shader.inputs['Emission Color'].default_value = (.87, .93, 1., 1.)
        shader.inputs['Emission Strength'].default_value = .47
bpy.ops.export_scene.gltf(
    filepath=str(ART.parent / 'items/models/gear/insert_wand.glb'),
    export_format='GLB', use_selection=True, export_yup=True, export_animations=False,
    export_cameras=False, export_lights=False, export_morph=False, export_texcoords=True,
    export_extras=False)

"""Blender 4.5: blender -b --disable-autoexec Pearl_3V_v3.blend -P build_pearl_insert.py
Run insert_standing.gd afterwards for both costumes. Never save over the source.
"""
from math import radians, sin, cos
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

# Convert the original spline gradient into a small portable glTF albedo texture.
ramp = next(n.color_ramp for n in lid.active_material.node_tree.nodes if n.type == 'VALTORGB')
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
        shader.inputs['Emission Color'].default_value = (1,1,1,1)
        shader.inputs['Emission Strength'].default_value = .48
bpy.ops.export_scene.gltf(
    filepath=str(ART.parent / 'items/models/gear/insert_wand.glb'),
    export_format='GLB', use_selection=True, export_yup=True, export_animations=False,
    export_cameras=False, export_lights=False, export_morph=False, export_texcoords=True,
    export_extras=False)

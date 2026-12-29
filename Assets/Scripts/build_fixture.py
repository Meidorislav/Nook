"""Generate Nook's meter gauge. Run via Blender in background mode."""

from math import cos, pi, sin
from pathlib import Path

import bpy

ASSETS = Path(__file__).resolve().parents[1]
SOURCE = ASSETS / "Blender"
OUTPUT = ASSETS / "Fixtures"
for directory in (SOURCE, OUTPUT):
    directory.mkdir(exist_ok=True)

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.context.preferences.filepaths.save_version = 0
bpy.context.scene.unit_settings.system = "METRIC"


def material(name, color, metallic, roughness):
    result = bpy.data.materials.new(name)
    inputs = result.node_tree.nodes["Principled BSDF"].inputs
    inputs["Base Color"].default_value = (*color, 1)
    inputs["Metallic"].default_value = metallic
    inputs["Roughness"].default_value = roughness
    return result


def oak_material():
    """Generate elongated growth rings in a narrow, vertically mapped swatch."""
    width, height = 64, 256
    image_path = SOURCE / "Oak.png"
    image = bpy.data.images.new("Oak", width=width, height=height, alpha=False)
    pixels = []
    for row in range(height):
        v = row / height
        for column in range(width):
            u = column / width
            phase = 2 * pi * (7 * u + 0.27 * sin(2 * pi * v + 3 * u) + 0.06 * sin(6 * pi * v))
            grain = 0.93 + 0.045 * cos(phase) - 0.10 * (0.5 + 0.5 * sin(phase)) ** 6
            pixels.extend((0.93 * grain, 0.66 * grain, 0.40 * grain, 1.0))
    image.pixels[:] = pixels
    image.filepath_raw = str(image_path)
    image.file_format = "PNG"
    image.save()

    oak = material("Oak", (1, 1, 1), 0, 0.64)
    graph = oak.node_tree
    texture = graph.nodes.new("ShaderNodeTexImage")
    texture.image = image
    texture.location = (-600, 300)
    graph.links.new(texture.outputs["Color"], graph.nodes["Principled BSDF"].inputs["Base Color"])
    return oak


def bevel(obj, width):
    modifier = obj.modifiers.new("Edge", "BEVEL")
    modifier.width = width
    modifier.segments = 1
    bpy.ops.object.modifier_apply(modifier=modifier.name)


def ruler():
    bpy.ops.mesh.primitive_cube_add(size=1, location=(0, 0, 0.5))
    obj = bpy.context.object
    obj.name = "Meter"
    obj.dimensions = (0.13, 0.08, 1.0)
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    bevel(obj, 0.004)
    mesh = obj.data
    uv = mesh.uv_layers.active
    uv.name = "st"
    for polygon in mesh.polygons:
        for index in polygon.loop_indices:
            x, y, z = mesh.vertices[mesh.loops[index].vertex_index].co
            u = (x / 0.13 if abs(polygon.normal.y) > 0.5 else y / 0.08) + 0.5
            v = y / 0.08 + 0.5 if abs(polygon.normal.z) > 0.9 else z + 0.5
            uv.data[index].uv = (u, v)
    mesh.materials.append(oak_material())


def hinge():
    brass = material("Brass", (0.88, 0.46, 0.12), 1.0, 0.26)
    bpy.ops.mesh.primitive_cylinder_add(
        vertices=16, radius=0.012, depth=0.050, location=(0, -0.065, 0.65), rotation=(pi / 2, 0, 0)
    )
    pin = bpy.context.object
    pin.name = "Axle"
    pin.data.materials.append(brass)
    bevel(pin, 0.0015)

    # The lever rotates around its local -Y axis. Leave a 1 mm clearance at the axle.
    bpy.ops.object.empty_add(type="PLAIN_AXES", location=(0, -0.065, 0.65))
    pivot = bpy.context.object
    pivot.name = "Hinge"
    pivot.empty_display_size = 0.05
    vertices, faces = [], []
    count = 16
    for y in (-0.012, 0.012):
        for radius in (0.013, 0.036):
            for i in range(count):
                angle = 2 * pi * i / count
                x, z = radius * cos(angle), radius * sin(angle)
                if radius == 0.036 and i in (0, 1, count - 1):
                    x = 0.35 if i == 0 else 0.33
                vertices.append((x, y, z))

    for i in range(count):
        j = (i + 1) % count
        a, b, c = count, 2 * count, 3 * count
        faces.extend([
            (i, a+i, a+j, j),
            (b+i, b+j, c+j, c+i),
            (a+i, c+i, c+j, a+j),
            (i, j, b+j, b+i),
        ])

    mesh = bpy.data.meshes.new("Pointer")
    mesh.from_pydata(vertices, [], faces)
    assert not mesh.validate(), "Invalid pointer mesh"
    mesh.materials.append(brass)
    arm = bpy.data.objects.new("Pointer", mesh)
    bpy.context.collection.objects.link(arm)
    arm.parent = pivot


ruler()
hinge()
bpy.ops.wm.save_as_mainfile(filepath=str(SOURCE / "Gauge.blend"), compress=True, relative_remap=True)
bpy.ops.wm.usd_export(
    filepath=str(OUTPUT / "Gauge.usdz"),
    root_prim_path="/Gauge",
    convert_orientation=True,
    export_global_forward_selection="NEGATIVE_Z",
    export_global_up_selection="Y",
    convert_world_material=False,
    export_lights=False,
    export_cameras=False,
    triangulate_meshes=True,
    export_textures_mode="NEW",
    relative_paths=True,
)

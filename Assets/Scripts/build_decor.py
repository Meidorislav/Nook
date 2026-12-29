"""Generate three independently placeable desk accessories in Blender 5.3."""

from math import cos, pi, sin, tau
from pathlib import Path
from struct import pack
from zlib import compress, crc32

import bpy
from mathutils import Vector


ASSETS = Path(__file__).resolve().parents[1]
SOURCE = ASSETS / "Blender"
OUTPUT = ASSETS.parent / "Nook" / "Resources" / "Models"
OUTPUT.mkdir(exist_ok=True, parents=True)
SOURCE.mkdir(exist_ok=True)

# Left to right, each swatch goes from the cool shaded side to the highlight.
# Use the same names for trim colors to keep a common palette across assets.
PAINT = {
    "ink": (0x151329, 0x484775),
    "rubber": (0x0C0918, 0x36374A),
    "foam": (0x17142C, 0x515475),
    "indigo": (0x181648, 0x454393),
    "lapis": (0x171965, 0x4284F4),
    "sky": (0x3169AF, 0x7ACEFF),
    "gold": (0x9E3A0D, 0xFFCA3E),
    "copper": (0x712120, 0xFF8F27),
    "cream": (0x9F5836, 0xFFF3BC),
    "paper": (0xA96946, 0xFFE0A3),
    "chili": (0x771721, 0xFF5433),
    "clay": (0x772222, 0xFF5518),
    "soil": (0x24101F, 0x6E3132),
    "lime": (0x38731C, 0xD4EE11),
    "green": (0x0E5025, 0x91CE0A),
    "pine": (0x123134, 0x389531),
}


def paint_atlas(size):
    """Write deterministic sRGB texels with half a row of padding at each edge."""
    path = SOURCE / "Decor.png"

    def chunk(tag, data):
        return pack(">I", len(data)) + tag + data + pack(">I", crc32(tag + data))

    data = bytearray()
    for lo, hi in reversed(list(PAINT.values())):
        for _ in range(size // len(PAINT)):
            data.append(0)
            for column in range(size):
                t = column / (size - 1)
                for shift in (16, 8, 0):
                    dark, light = (lo >> shift) & 255, (hi >> shift) & 255
                    data.append(round(dark + (light - dark) * t))
    header = pack(">IIBBBBB", size, size, 8, 2, 0, 0, 0)
    path.write_bytes(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", header)
                     + chunk(b"IDAT", compress(data, 9)) + chunk(b"IEND", b""))
    return path


class Part:
    """Faces share vertices, with separate UV coordinates for hard edges."""

    def __init__(self, name):
        self.name = name
        self.vertices = {}
        self.faces = []
        self.swatches = []

    def face(self, points, paint, bias=0):
        self.faces.append([self.vertices.setdefault(p, len(self.vertices)) for p in points])
        self.swatches.append((paint, bias))

    def loft(self, loops, paint, caps=True):
        if caps:
            self.face(list(reversed(loops[0])), paint)
            self.face(loops[-1], paint)
        for a, b in zip(loops, loops[1:]):
            for i in range(len(a)):
                self.face([a[i-1], a[i], b[i], b[i-1]], paint)

    def box(self, center, size, paint, trim=0):
        x, y, z = center
        w, d, h = [n / 2 for n in size]
        if trim:
            outline = [(-w+trim, -d), (w-trim, -d), (w, -d+trim), (w, d-trim),
                       (w-trim, d), (-w+trim, d), (-w, d-trim), (-w, -d+trim)]
        else:
            outline = [(-w, -d), (w, -d), (w, d), (-w, d)]
        self.loft([[(x+i, y+j, z+t) for i, j in outline] for t in (-h, h)], paint)

    def wheel(self, x, y, z, sections, paint, count=12, axis="z", caps=True):
        loops = []
        for offset, radius in sections:
            loop = []
            for k in range(count):
                angle = tau * (k + 0.5) / count
                u, v = radius * cos(angle), radius * sin(angle)
                point = (x+u, y+v, z+offset) if axis == "z" else (x+offset, y+u, z+v)
                loop.append(point)
            loops.append(loop)
        self.loft(loops, paint, caps)

    def finish(self):
        mesh = bpy.data.meshes.new(self.name)
        mesh.from_pydata(list(self.vertices), [], self.faces)
        assert not mesh.validate(), self.name
        mesh.update()
        assert min(f.area for f in mesh.polygons) > 1e-10
        obj = bpy.data.objects.new(self.name, mesh)
        bpy.context.collection.objects.link(obj)
        mesh.materials.append(bpy.data.materials["Enamel"])
        uv = mesh.uv_layers.new(name="st")
        direction = Vector((-0.41, -0.47, 0.77)).normalized()
        for polygon, (paint, bias) in zip(mesh.polygons, self.swatches):
            level = 0.41 + 0.46 * polygon.normal.dot(direction) + bias
            row = (list(PAINT).index(paint) + 0.5) / len(PAINT)
            for i in polygon.loop_indices:
                p = mesh.vertices[mesh.loops[i].vertex_index].co
                value = level + 0.83 * p.z - 0.55 * p.x - 0.27 * p.y
                uv.data[i].uv = (max(0.03, min(0.97, value)), row)


def hardcover():
    # Spine faces the reader. A folded cloth marker emerges from the page block.
    cover = Part("Binding")
    for h in (0.002, 0.042):
        cover.box((0, 0, h), (0.300, 0.188, 0.004), "lapis", 0.004)
    cover.box((0, -0.088, 0.022), (0.300, 0.014, 0.036), "indigo", 0.003)
    for x in (-0.124, -0.117, 0.117, 0.124):
        cover.box((x, -0.0955, 0.022), (0.004, 0.001, 0.032), "gold")
    for x, w in [(-0.068, 0.046), (-0.009, 0.055), (0.046, 0.036)]:
        cover.box((x, -0.09575, 0.022), (w, 0.0015, 0.008), "cream")
    cover.finish()

    pages = Part("Signatures")
    for index in range(6):
        width = 0.290 + (index % 2) * 0.002
        pages.box((0, 0.004, 0.007 + 0.006 * index), (width, 0.170, 0.006),
                  "cream" if index % 2 else "paper", 0.001)
    pages.loft([[(x, y, h) for x, y in [(0.064, 0.087), (0.083, 0.087), (0.086, 0.113),
                                       (0.076, 0.109), (0.068, 0.113)]]
                for h in (0.022, 0.023)], "chili")
    pages.finish()

    printwork = Part("AlpineSunrise")
    printwork.box((0, -0.075, 0.0445), (0.286, 0.002, 0.001), "gold")
    printwork.box((0, -0.05, 0.0445), (0.103, 0.003, 0.001), "gold")
    printwork.box((0, -0.057, 0.0445), (0.069, 0.002, 0.001), "cream")
    printwork.wheel(0.073, 0.05, 0, [(0.044, 0.027), (0.0447, 0.027)], "gold", count=16)
    for x, y, w, h, z, color in [(-0.041, -0.034, 0.082, 0.095, 0.0448, "sky"),
                                  (0.046, -0.034, 0.069, 0.067, 0.0449, "indigo")]:
        printwork.face([(x-w, y, z), (x+w, y, z), (x, y+h, z)], color)
        printwork.face([(x-w, y, z + 0.00005), (x-w*0.13, y, z + 0.00005),
                        (x, y+h, z + 0.00005)], "indigo" if color == "sky" else "ink")
        printwork.face([(x-w*0.34, y+h*0.66, 0.045), (x+w*0.34, y+h*0.66, 0.045),
                        (x, y+h, 0.045)], "cream")
    printwork.finish()


def headphones():
    stand = Part("Dock")
    stand.wheel(0, 0, 0, [(0, 0.083), (0.008, 0.088), (0.016, 0.088),
                          (0.022, 0.078)], "ink", count=10)
    stand.wheel(0, 0, 0, [(0.007, 0.089), (0.011, 0.089)], "copper", count=10)
    stand.wheel(0, 0, 0, [(0.022, 0.029), (0.034, 0.022), (0.038, 0.014)], "lapis")
    stand.wheel(0, 0, 0, [(0.038, 0.013), (0.255, 0.013)], "ink", count=8)
    stand.box((0, 0, 0.258), (0.067, 0.068, 0.018), "rubber", 0.008)
    stand.finish()

    arch = Part("Suspension")

    def band(radius, depth, width, arc, paint):
        sections = []
        for i in range(17):
            theta = pi / 2 + arc * (i / 8 - 1)
            sections.append([(r*cos(theta), y, 0.177 + r*sin(theta)) for r, y in (
                (radius-depth, -width), (radius, -width), (radius, width), (radius-depth, width)
            )])
        arch.loft(sections, paint)

    band(0.113, 0.011, 0.021, pi/2, "lapis")
    band(0.102, 0.012, 0.026, pi/3, "foam")
    band(0.114, 0.002, 0.006, pi/2, "sky")
    for side in (-1, 1):
        arch.box((side * 0.106, 0, 0.172), (0.019, 0.054, 0.039), "copper", 0.004)
        arch.box((side * 0.112, 0, 0.183), (0.008, 0.041, 0.008), "gold")
    arch.finish()

    for side in (-1, 1):
        ear = Part("LeftEar" if side < 0 else "RightEar")

        def cup(profile, paint, closed=False):
            values = [(side * x, r) for x, r in profile]
            ear.wheel(0, 0, 0.125, values if side > 0 else values[::-1], paint,
                      axis="x", count=14, caps=not closed)

        cup([(0.063, 0.047), (0.074, 0.054), (0.091, 0.053), (0.104, 0.042)], "lapis")
        cup([(0.064, 0.047), (0.058, 0.052), (0.043, 0.052), (0.036, 0.046),
             (0.036, 0.031), (0.041, 0.026), (0.060, 0.026), (0.064, 0.034),
             (0.064, 0.047)][::-1], "foam", closed=True)
        cup([(0.099, 0.036), (0.106, 0.041), (0.110, 0.038)], "ink")
        cup([(0.110, 0.036), (0.114, 0.033)], "copper")
        cup([(0.114, 0.023), (0.117, 0.021)], "indigo")
        for i, size in enumerate([0.010, 0.026, 0.018]):
            ear.box((0.1175 * side, 0.008 * (i - 1), 0.125), (0.001, 0.004, size), "cream")
        ear.finish()


def succulent():
    clay = Part("Planter")
    clay.wheel(0, 0, 0, [(0, 0.055), (0.010, 0.063), (0.097, 0.078)], "clay", count=10)
    clay.wheel(0, 0, 0, [(0.088, 0.081), (0.108, 0.081), (0.112, 0.077),
                         (0.112, 0.066), (0.101, 0.066)], "copper", count=10, caps=False)
    clay.wheel(0, 0, 0, [(0.097, 0.066), (0.101, 0.066)], "soil", count=10)
    clay.wheel(0, 0, 0, [(0.054, 0.0715), (0.059, 0.0725)], "gold", count=10)
    clay.wheel(0, 0, 0, [(0.012, 0.064), (0.020, 0.0655)], "chili", count=10)
    for k in range(10):
        theta = tau * k / 10
        points = []
        for w, h in [(0, 0.024), (0.013, 0.037), (0, 0.050), (-0.013, 0.037)]:
            distance = (0.063 + 0.015 * (h - 0.010) / 0.087) * cos(pi / 10) + 0.0007
            points.append((distance*cos(theta) - w*sin(theta), distance*sin(theta) + w*cos(theta), h))
        clay.face(points, "cream", 0.14)
    for index in range(7):
        a = tau * index / 7
        r = 0.007 if index % 2 == 0 else 0.004
        clay.wheel(0.055 * cos(a), 0.055 * sin(a), 0.101,
                   [(0, r), (r * 0.68, r * 0.43)], "paper" if index % 2 else "clay", count=5)
    clay.finish()

    # Each leaf has a central ridge, folded shoulders and a tapered underside.
    for layer, (count, reach, height, width, paint) in enumerate([
        (8, 0.100, 0.062, 0.027, "pine"),
        (7, 0.074, 0.094, 0.025, "green"),
        (5, 0.043, 0.127, 0.019, "lime"),
        (3, 0.018, 0.144, 0.013, "green"),
    ]):
        rosette = Part(f"Rosette{layer}")
        for k in range(count):
            angle = tau * k / count + layer * 0.47

            def point(r, w, h):
                return (r*cos(angle) - w*sin(angle), r*sin(angle) + w*cos(angle), h + 0.101)

            dist = reach * (1 - 0.06 * (k % 3))
            rise = height * (1 - 0.07 * (k % 2))
            base = point(0, 0, -0.003)
            tip = point(dist, 0.007, rise)
            ridge = point(dist * 0.57, 0, rise * 0.79)
            left = point(dist * 0.56, width, rise * 0.56)
            right = point(dist * 0.56, -width, rise * 0.56)
            keel = point(dist * 0.69, 0, rise * 0.42)
            shoulder = [right, ridge, left, keel]
            for i, vertex in enumerate(shoulder):
                other = shoulder[i-1]
                for face, bias in [([base, other, vertex], -0.14), ([vertex, other, tip], 0.05)]:
                    rosette.face(face, paint, bias)
        rosette.finish()


def build(name, dimensions, design, image_path):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.context.preferences.filepaths.save_version = 0
    bpy.context.scene.unit_settings.system = "METRIC"
    paint = bpy.data.materials.new("Enamel")
    graph = paint.node_tree
    texture = graph.nodes.new("ShaderNodeTexImage")
    texture.image = bpy.data.images.load(str(image_path))
    texture.location = (-600, 300)
    graph.links.new(texture.outputs["Color"], graph.nodes["Principled BSDF"].inputs["Base Color"])
    design()

    # Normalize all parts together, leaving individual meshes editable in Blender.
    objects = list(bpy.context.scene.objects)
    span = list(zip(*(v.co for obj in objects for v in obj.data.vertices)))
    low = Vector([min(axis) for axis in span])
    high = Vector([max(axis) for axis in span])
    origin = (high + low) / 2
    origin.z = low.z
    for obj in objects:
        for v in obj.data.vertices:
            for i in range(3):
                v.co[i] = (v.co[i] - origin[i]) * dimensions[i] / (high[i] - low[i])
        obj.data.update()
        obj.select_set(True)
    bpy.context.view_layer.objects.active = objects[0]
    bpy.ops.wm.save_as_mainfile(filepath=str(SOURCE / f"{name}.blend"), compress=True, relative_remap=True)
    bpy.ops.object.join()
    model = bpy.context.object
    model.name = f"{name}Mesh"
    model.data.name = model.name
    model.data.calc_loop_triangles()
    assert min(t.area for t in model.data.loop_triangles) > 1e-10
    print(name, "triangles", len(model.data.loop_triangles))
    bpy.ops.wm.usd_export(
        filepath=str(OUTPUT / f"{name}.usdz"),
        root_prim_path=f"/{name}",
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


atlas = paint_atlas(128)
build("Books", (0.30, 0.21, 0.045), hardcover, atlas)
build("Headphones", (0.234, 0.18, 0.30), headphones, atlas)
build("Succulent", (0.20, 0.20, 0.245), succulent, atlas)

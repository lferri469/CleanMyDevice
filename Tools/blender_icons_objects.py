import bpy
import bmesh
import math
import os
import sys
from mathutils import Vector

OUT = "/tmp/cleanmydevice_icons/objects"

# ---------------------------------------------------------------------------
# Scene / materials
# ---------------------------------------------------------------------------

def reset_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.render.engine = 'BLENDER_EEVEE'
    scene.render.resolution_x = 512
    scene.render.resolution_y = 512
    scene.render.resolution_percentage = 100
    scene.render.film_transparent = True
    scene.render.image_settings.file_format = 'PNG'
    scene.render.image_settings.color_mode = 'RGBA'
    scene.render.image_settings.compression = 25
    scene.view_settings.view_transform = 'AgX'
    scene.view_settings.exposure = -0.9
    scene.world = bpy.data.worlds.new('World')
    scene.world.use_nodes = True
    bg = scene.world.node_tree.nodes.get('Background')
    bg.inputs[0].default_value = (0.05, 0.04, 0.08, 1)
    bg.inputs[1].default_value = 0.38
    add_lights()
    add_camera()

def material(name, color, rough=0.26, metal=0.05, coat=0.45):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes.get('Principled BSDF')
    b.inputs['Base Color'].default_value = (*color, 1)
    b.inputs['Roughness'].default_value = rough
    b.inputs['Metallic'].default_value = metal
    if 'Coat Weight' in b.inputs:
        b.inputs['Coat Weight'].default_value = coat
        b.inputs['Coat Roughness'].default_value = 0.08
    return m

MAT = {}
def mats():
    MAT['violet'] = material('Violet', (0.40, 0.20, 0.96))
    MAT['violet_light'] = material('VioletLight', (0.62, 0.44, 1.0))
    MAT['pink'] = material('Pink', (1.0, 0.24, 0.54))
    MAT['pink_light'] = material('PinkLight', (1.0, 0.48, 0.70))
    MAT['cyan'] = material('Cyan', (0.12, 0.68, 0.95))
    MAT['cyan_light'] = material('CyanLight', (0.35, 0.84, 1.0))
    MAT['mint'] = material('Mint', (0.10, 0.76, 0.55))
    MAT['mint_light'] = material('MintLight', (0.35, 0.90, 0.70))
    MAT['blue'] = material('Blue', (0.20, 0.42, 0.98))
    MAT['amber'] = material('Amber', (1.0, 0.56, 0.15))
    MAT['red'] = material('Red', (0.98, 0.20, 0.24))
    MAT['red_light'] = material('RedLight', (1.0, 0.47, 0.42))
    MAT['dark'] = material('Dark', (0.09, 0.06, 0.14), rough=0.32, metal=0.0)
    MAT['white'] = material('White', (0.92, 0.92, 0.96), rough=0.22, metal=0.0)

def add_lights():
    def area(name, loc, energy, size, color=(1,1,1)):
        data = bpy.data.lights.new(name, 'AREA')
        data.energy = energy
        data.shape = 'DISK'
        data.size = size
        data.color = color
        obj = bpy.data.objects.new(name, data)
        bpy.context.collection.objects.link(obj)
        obj.location = loc
        obj.rotation_euler = (Vector((0,0,0)) - obj.location).to_track_quat('-Z','Y').to_euler()
    area('Key', (-4.5, -5.5, 6.0), 620, 5.0, (1.0,0.96,0.90))
    area('Fill', (5.0, -3.0, 2.0), 220, 4.0, (0.70,0.82,1.0))
    area('Rim', (0.0, 4.5, 4.0), 480, 4.0, (0.82,0.62,1.0))
    area('Top', (0.0, -1.0, 7.0), 280, 3.0, (1,1,1))

def add_camera():
    bpy.ops.object.camera_add(location=(4.2, -6.4, 3.4))
    cam = bpy.context.object
    cam.data.type = 'ORTHO'
    cam.data.ortho_scale = 4.0
    cam.rotation_euler = (Vector((0,0,0.15)) - cam.location).to_track_quat('-Z','Y').to_euler()
    bpy.context.scene.camera = cam

# ---------------------------------------------------------------------------
# Geometry helpers
# ---------------------------------------------------------------------------

def smooth(obj):
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.shade_smooth()

def apply_scale(obj):
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)

def add_bevel(obj, width=0.06, segments=4):
    bpy.context.view_layer.objects.active = obj
    mod = obj.modifiers.new('Bevel', 'BEVEL')
    mod.width = width
    mod.segments = segments
    mod.limit_method = 'ANGLE'
    smooth(obj)

def box(name, sx, sy, sz, loc, mat, bevel=0.08, rot=(0,0,0)):
    bpy.ops.mesh.primitive_cube_add(size=1, location=loc)
    obj = bpy.context.object
    obj.name = name
    obj.scale = (sx, sy, sz)
    apply_scale(obj)
    obj.rotation_euler = rot
    obj.data.materials.append(MAT[mat])
    add_bevel(obj, bevel, 4)
    return obj

def cylinder(name, radius, depth, loc, mat, rot=(0,0,0), vertices=64, bevel=0.03):
    bpy.ops.mesh.primitive_cylinder_add(vertices=vertices, radius=radius, depth=depth, location=loc, rotation=rot)
    obj = bpy.context.object
    obj.name = name
    obj.data.materials.append(MAT[mat])
    add_bevel(obj, bevel, 3)
    return obj

def sphere(name, radius, loc, mat, seg=32):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=seg, ring_count=16, radius=radius, location=loc)
    obj = bpy.context.object
    obj.name = name
    obj.data.materials.append(MAT[mat])
    smooth(obj)
    return obj

def torus(name, major, minor, loc, mat, rot=(0,0,0), major_seg=64, minor_seg=20):
    bpy.ops.mesh.primitive_torus_add(major_radius=major, minor_radius=minor, major_segments=major_seg, minor_segments=minor_seg, location=loc, rotation=rot)
    obj = bpy.context.object
    obj.name = name
    obj.data.materials.append(MAT[mat])
    smooth(obj)
    return obj

def prism(name, points, thickness, mat, bevel=0.045):
    """Extrude a polygon defined in the XZ plane along Y."""
    n = len(points)
    front = [(x, -thickness/2, z) for (x, z) in points]
    back = [(x, thickness/2, z) for (x, z) in points]
    verts = front + back
    faces = []
    faces.append(tuple(range(n-1, -1, -1)))
    faces.append(tuple(range(n, 2*n)))
    for i in range(n):
        j = (i + 1) % n
        faces.append((i, j, n+j, n+i))
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(verts, [], faces)
    mesh.validate()
    mesh.update()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    obj.data.materials.append(MAT[mat])
    add_bevel(obj, bevel, 4)
    return obj

# ---------------------------------------------------------------------------
# Builders
# ---------------------------------------------------------------------------

def build_smart():
    outer = 1.28
    inner = 0.42
    pts = []
    for i in range(8):
        angle = math.pi/2 + i * math.pi/4
        r = outer if i % 2 == 0 else inner
        pts.append((math.cos(angle)*r, math.sin(angle)*r))
    prism('Star', pts, 0.34, 'violet', 0.055)
    # small satellite star
    pts2 = []
    for i in range(8):
        angle = math.pi/2 + i * math.pi/4
        r = 0.40 if i % 2 == 0 else 0.13
        pts2.append((1.1 + math.cos(angle)*r, 1.0 + math.sin(angle)*r))
    prism('StarSmall', pts2, 0.22, 'pink', 0.025)

def build_junk():
    cylinder('Body', 1.02, 1.85, (0,0,0), 'violet', bevel=0.06)
    cylinder('Lid', 1.18, 0.16, (0,0,1.0), 'pink', bevel=0.035)
    torus('Handle', 0.38, 0.075, (0,0,1.20), 'pink', rot=(math.radians(90),0,0))
    for x in (-0.55, 0.0, 0.55):
        cylinder('Groove', 0.032, 1.52, (x,-1.0,-0.02), 'dark', vertices=24, bevel=0.008)

def build_largeFiles():
    # single glossy external drive with a visible front slot and LED
    box('DriveFront', 2.55, 0.62, 1.55, (0.0, 0.0, 0.0), 'blue', 0.16)
    box('Slot', 1.2, 0.06, 0.13, (-0.18, -0.34, 0.02), 'dark', 0.02)
    sphere('LED', 0.075, (0.90, -0.35, 0.02), 'cyan_light')
    box('Label', 1.05, 0.035, 0.30, (-0.18, -0.34, 0.58), 'white', 0.03)
    box('Base', 2.35, 0.36, 0.22, (0.0, 0.0, -0.82), 'cyan', 0.08)

def build_duplicates():
    box('CardBack', 2.0, 0.10, 2.45, (0.16,0.28,0.10), 'cyan', 0.07, rot=(0, math.radians(-6), 0))
    box('CardMid', 2.0, 0.10, 2.45, (-0.18,0.06,-0.12), 'blue', 0.07, rot=(0, math.radians(5), 0))
    box('CardFront', 1.85, 0.10, 2.30, (0.10,-0.18,-0.30), 'cyan_light', 0.07, rot=(0, math.radians(-3), 0))
    sphere('Dot', 0.10, (0.10,-0.26,0.55), 'white')

def build_applications():
    positions = [(-0.56,0,-0.56), (0.56,0,-0.56), (-0.56,0,0.56), (0.56,0,0.56)]
    colors = ['blue','violet_light','cyan','mint']
    for i, ((x, y, z), c) in enumerate(zip(positions, colors)):
        box(f'Tile{i}', 0.86, 0.45, 0.86, (x, y, z), c, 0.14, rot=(0, 0, math.radians(-4 if i % 2 == 0 else 4)))

def build_privacy():
    box('LockBody', 2.1, 0.62, 1.45, (0,0,-0.34), 'mint', 0.16)
    torus('Shackle', 0.62, 0.13, (0,0,0.52), 'mint_light', rot=(math.radians(90),0,0), major_seg=48, minor_seg=16)
    cylinder('Keyhole', 0.13, 0.05, (0,-0.34,-0.32), 'dark', rot=(math.radians(90),0,0), vertices=32, bevel=0.01)
    box('KeySlot', 0.10, 0.05, 0.30, (0,-0.35,-0.50), 'dark', 0.02)

def build_malware():
    pts = [(-1.12,1.18), (1.12,1.18), (1.02,0.08), (0,-1.42), (-1.02,0.08)]
    prism('Shield', pts, 0.42, 'red', 0.07)
    box('Excl', 0.18, 0.06, 0.62, (0,-0.28,0.05), 'white', 0.04)
    sphere('ExclDot', 0.10, (0,-0.30,-0.55), 'white')

def build_diskHealth():
    pts = []
    for i in range(72):
        t = i / 72 * 2 * math.pi
        x = 16 * math.sin(t)**3
        z = 13*math.cos(t) - 5*math.cos(2*t) - 2*math.cos(3*t) - math.cos(4*t)
        pts.append((x*0.075, z*0.075))
    prism('Heart', pts, 0.38, 'pink', 0.06)
    # small highlight sphere
    sphere('HeartHighlight', 0.12, (-0.38,-0.23,0.38), 'white')

def build_phone():
    box('PhoneBody', 1.55, 0.40, 2.95, (0,0,0), 'violet', 0.20)
    box('Screen', 1.28, 0.04, 2.48, (0,-0.225,0.02), 'dark', 0.08)
    sphere('Camera', 0.055, (0.42,-0.24,1.18), 'cyan_light')
    box('HomeBar', 0.42, 0.04, 0.055, (0,-0.25,-1.22), 'white', 0.02)

def build_recovery():
    # curved arrow: polyline arc in XZ plane
    curve = bpy.data.curves.new('RecoveryArc', 'CURVE')
    curve.dimensions = '3D'
    curve.bevel_depth = 0.16
    curve.bevel_resolution = 4
    curve.resolution_u = 12
    spline = curve.splines.new('POLY')
    angles = [math.radians(a) for a in range(-55, 241, 5)]
    spline.points.add(len(angles) - 1)
    radius = 0.92
    for i, a in enumerate(angles):
        spline.points[i].co = (radius*math.cos(a), 0, radius*math.sin(a), 1)
    obj = bpy.data.objects.new('RecoveryArc', curve)
    bpy.context.collection.objects.link(obj)
    obj.data.materials.append(MAT['violet'])
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.convert(target='MESH')
    obj = bpy.context.view_layer.objects.active
    smooth(obj)
    # arrowhead at the end
    end_angle = angles[-1]
    end = Vector((radius*math.cos(end_angle), 0, radius*math.sin(end_angle)))
    bpy.ops.mesh.primitive_cone_add(vertices=32, radius1=0.30, radius2=0.0, depth=0.42, location=end)
    cone = bpy.context.object
    cone.data.materials.append(MAT['pink'])
    # point tangent (counter-clockwise)
    tangent = Vector((-math.sin(end_angle), 0, math.cos(end_angle)))
    cone.rotation_euler = tangent.to_track_quat('Z','Y').to_euler()
    smooth(cone)

def build_settings():
    cylinder('GearBody', 0.92, 0.35, (0,0,0), 'blue', rot=(math.radians(90),0,0), vertices=64, bevel=0.03)
    for i in range(8):
        a = i * math.pi/4
        box(f'Tooth{i}', 0.28, 0.32, 0.42, (math.cos(a)*1.0, 0, math.sin(a)*1.0), 'blue', 0.05, rot=(0, -a, 0))
    cylinder('GearHole', 0.32, 0.06, (0,-0.20,0), 'dark', rot=(math.radians(90),0,0), vertices=48, bevel=0.02)

ICONS = {
    'smart': build_smart,
    'junk': build_junk,
    'largeFiles': build_largeFiles,
    'duplicates': build_duplicates,
    'applications': build_applications,
    'privacy': build_privacy,
    'malware': build_malware,
    'diskHealth': build_diskHealth,
    'phone': build_phone,
    'recovery': build_recovery,
    'settings': build_settings,
}

def main():
    args = sys.argv[sys.argv.index('--')+1:] if '--' in sys.argv else []
    only = None
    for i, a in enumerate(args):
        if a == '--only' and i+1 < len(args):
            only = args[i+1]
    os.makedirs(OUT, exist_ok=True)
    names = [only] if only else list(ICONS.keys())
    for name in names:
        reset_scene()
        mats()
        ICONS[name]()
        path = os.path.join(OUT, name + '.png')
        bpy.context.scene.render.filepath = path
        bpy.ops.render.render(write_still=True)
        print('RENDERED', path)

if __name__ == '__main__':
    main()

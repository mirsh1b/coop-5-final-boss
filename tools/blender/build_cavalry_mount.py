#!/usr/bin/env blender
"""Original hand-shaped rigid cavalry mount. Rebuild with blender -b -P this_file.

Five untextured, single-surface pieces use vertex color. Limb origins are the
animated pivots in enemy_visual.gd. Coordinates below are Godot X/up Y/forward Z.
"""
from math import cos, sin, tau
from pathlib import Path
import bpy
from mathutils import Vector

bpy.ops.wm.read_factory_settings(use_empty=True)
output = Path(__file__).resolve().parents[2] / 'assets/models/enemies/details/cavalry_mount.glb'
output.parent.mkdir(parents=True, exist_ok=True)


def linear(rgb):
    def chan(x):
        x = int(x, 16) / 255
        return x / 12.92 if x <= .04045 else ((x + .055) / 1.055) ** 2.4
    return tuple(chan(rgb[i:i+2]) for i in (0, 2, 4)) + (1.,)


# Bay hair, saddle leather, dull brass, blue-black boot and iron hoof.
BAY, SUN, SEAL, MANE = '965e45', 'b67c5c', '734637', '44323a'
TACK, BRASS, CLOTH, TRIM = '523b37', 'e4b26b', '365265', '8aabba'
BOOT, SOLE, HOOF, EYE = '494653', '292e38', '37313a', '211b29'

def gl(v):
    x, y, z = v
    return x, -z, y


mat = bpy.data.materials.new('Cavalry / hand-painted facets')
mat.use_nodes = True
shader = mat.node_tree.nodes.get('Principled BSDF')
shader.inputs['Roughness'].default_value = .86
attribute = mat.node_tree.nodes.new('ShaderNodeVertexColor')
attribute.layer_name = 'TackDye'
mat.node_tree.links.new(attribute.outputs['Color'], shader.inputs['Base Color'])


class Part:
    def __init__(self):
        self.verts, self.faces, self.dyes = [], [], []

    def ring_body(self, sections, palette, count=7, roll=.1):
        """Sweep ellipses keeping local x across the horse, not along its spine."""
        centers = [Vector(s[:3]) for s in sections]
        start = len(self.verts)
        for k, s in enumerate(sections):
            d = (centers[min(k + 1, len(centers)-1)] - centers[max(0, k-1)]).normalized()
            axis = Vector((1, 0, 0))
            if abs(axis.dot(d)) > .90:
                axis = Vector((0, 1, 0))
            axis = (axis - d * axis.dot(d)).normalized()
            side = d.cross(axis).normalized()
            for i in range(count):
                angle = tau * i / count + roll
                self.verts.append(gl(centers[k] + axis * (cos(angle) * s[3]) + side * (sin(angle) * s[4])))
        def face(ids, dye):
            self.faces.append(tuple(ids)); self.dyes.append(dye)
        face(reversed(range(start, start + count)), palette[0])
        for k in range(len(centers)-1):
            a = start + k * count
            for i in range(count):
                j = (i + 1) % count
                face((a+i, a+j, a+count+j, a+count+i), palette[(i + (k//2)) % len(palette)])
        face(range(start + (len(centers)-1)*count, start + len(centers)*count), palette[-1])

    def joint(self, name, origin=(0, 0, 0)):
        obj_data = bpy.data.meshes.new(name)
        obj_data.from_pydata(self.verts, [], self.faces)
        obj_data.materials.append(mat)
        obj_data.update()
        layer = obj_data.color_attributes.new(name='TackDye', type='BYTE_COLOR', domain='CORNER')
        obj_data.color_attributes.active_color = layer
        for poly, dye in zip(obj_data.polygons, self.dyes, strict=True):
            for loop in poly.loop_indices:
                layer.data[loop].color = linear(dye)
        obj = bpy.data.objects.new(name, obj_data)
        bpy.context.collection.objects.link(obj)
        obj.location = gl(origin)
        return obj


h = Part()
# Sloped chest and haunches, arched neck, long muzzle and small pricked ears.
h.ring_body([(0,.71,-.72,.13,.18),(0,.73,-.52,.32,.30),(0,.72,-.15,.36,.33),
             (0,.74,.24,.34,.31),(0,.79,.43,.22,.26)], [BAY, SUN, BAY, BAY, SEAL, SEAL, BAY], 8)
h.ring_body([(0,.77,.30,.23,.21),(0,1.02,.45,.21,.23),
             (0,1.25,.58,.15,.19),(0,1.39,.69,.12,.13)], [BAY, SUN, BAY, SEAL, BAY], 7)
h.ring_body([(0,1.34,.59,.12,.12),(0,1.36,.74,.17,.16),(0,1.25,.91,.14,.12),
             (0,1.20,1.07,.105,.094)], [BAY, SUN, SUN, BAY, SEAL, BAY], 7)
h.ring_body([(0,.86,-.57,.14,.13),(0,.69,-.83,.13,.12),
             (0,.43,-.93,.105,.085),(0,.27,-1.03,.024,.024)], [MANE, SEAL, MANE, MANE], 5)
h.ring_body([(0,.97,.18,.12,.08),(0,1.20,.38,.115,.08),
             (0,1.44,.58,.075,.07),(0,1.46,.75,.03,.04)], [MANE, SEAL, MANE], 5)
for sign in [-1, 1]:
    s = sign
    h.ring_body([(.094*s,1.43,.67,.06,.062),(.113*s,1.53,.66,.054,.047),
                 (.133*s,1.65,.61,.006,.007)], [BAY, MANE, SUN, SEAL], 4)
    h.ring_body([(.133*s,1.365,.77,.016,.026),(.157*s,1.365,.77,.031,.034)], [EYE], 6)
    # Bridle cheekpieces and noseband: bridle silhouette points in travel direction.
    h.ring_body([(.142*s,1.39,.71,.019,.018),(.153*s,1.31,.84,.019,.017),
                 (.10*s,1.20,1.015,.016,.017)], [TACK], 4)
    h.ring_body([(.117*s,1.24,.98,.020,.013),(.125*s,1.18,.99,.019,.013)], [BRASS], 4)
    # Saddle blanket panels connect body to the rider's seated thighs and boots.
    h.ring_body([(.21*s,1.025,-.18,.095,.235),(.325*s,.91,-.16,.050,.25),
                 (.343*s,.79,-.12,.025,.21)], [CLOTH, CLOTH, TRIM, CLOTH], 6)
    h.ring_body([(.145*s,1.31,-.07,.116,.13),(.263*s,1.16,.03,.11,.13),
                 (.336*s,.99,.14,.084,.093)], [BOOT, BOOT, TACK], 6)
    h.ring_body([(.347*s,1.025,.14,.093,.092),(.353*s,.87,.10,.079,.087),
                 (.356*s,.70,.075,.071,.071)], [BOOT, BOOT, SOLE], 5)
    h.ring_body([(.356*s,.70,.04,.075,.064),(.356*s,.68,.14,.076,.057),
                 (.356*s,.69,.23,.053,.041)], [SOLE, BOOT, BOOT], 6)
    h.ring_body([(.405*s,.69,.08,.019,.054),(.405*s,.69,.16,.019,.053)], [BRASS], 5)
# Saddle proper; upper surface meets the rider's existing hip y≈1.30.
h.ring_body([(0,1.045,-.38,.20,.09),(0,1.078,-.24,.265,.12),
             (0,1.10,-.01,.24,.13),(0,1.08,.17,.20,.11)], [TACK, TACK, SEAL], 7)
h.joint('HorseShell')

# Four separate rigid, tapered hoof pivots; bodies and hooves share one surface per leg.
for side, s in [('L',-1),('R',1)]:
    for fore, z in [('Fore',.38),('Hind',-.41)]:
        leg = Part()
        knee = .03 if fore == 'Fore' else -.10
        leg.ring_body([(0,.04,0,.108,.13),(0,-.17,knee*.4,.089,.10),
                       (0,-.31,knee,.070,.075),(0,-.46,.015,.048,.052),
                       (0,-.57,.032,.048,.055)], [BAY, SEAL, BAY, SUN], 6)
        leg.ring_body([(0,-.535,.030,.049,.051),(0,-.61,.043,.066,.075),
                       (0,-.657,.059,.074,.095)], [HOOF, HOOF, MANE], 6)
        leg.joint(f'{fore}{side}', (.226*s,.663,z))

opts = dict(filepath=str(output), export_format='GLB', export_yup=True, export_materials='EXPORT',
            export_texcoords=False, export_normals=True, export_tangents=False, export_animations=False,
            export_skins=False, export_cameras=False, export_lights=False, export_vertex_color='MATERIAL')
valid = {p.identifier for p in bpy.ops.export_scene.gltf.get_rna_type().properties}
assert 'FINISHED' in bpy.ops.export_scene.gltf(**{k:v for k,v in opts.items() if k in valid})
print('CAVALRY-MOUNT:', output.name, output.stat().st_size, 'bytes;', len(bpy.context.scene.objects), 'rigid meshes')

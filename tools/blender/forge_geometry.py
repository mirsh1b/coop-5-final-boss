"""Lightweight bespoke low-poly geometry for the Boss Brothers Blender sources.

All coordinates use Blender Z-up, character looks toward local -Y. No imported
meshes/textures. Faces are tagged by palette and vertices by deform-joint name.
"""
from math import cos, sin, pi
import bpy
import bmesh
from mathutils import Vector


def rgb(hex_color):
    """sRGB artist swatch -> linear shader color."""
    srgb=[int(hex_color[i:i+2],16)/255 for i in (0,2,4)]
    return tuple(v/12.92 if v<.04045 else ((v+.055)/1.055)**2.4 for v in srgb)+(1.0,)


def mix(a,b,k):
    return Vector(a).lerp(Vector(b),k)


def add(*points):
    return sum((Vector(p) for p in points),Vector((0,0,0)))


def weight(a,b=None,k=0):
    return a if b is None else {a:1-k,b:k}


def mat(name, color, metal=0.0, rough=.65, glow=0.0):
    m=bpy.data.materials.new(name);m.use_nodes=True
    c=rgb(color);m.diffuse_color=c;m.use_backface_culling=False
    shader=m.node_tree.nodes.get('Principled BSDF')
    shader.inputs['Base Color'].default_value=c
    shader.inputs['Metallic'].default_value=metal
    shader.inputs['Roughness'].default_value=rough
    if glow:
        shader.inputs['Emission Color'].default_value=c
        shader.inputs['Emission Strength'].default_value=glow
    return m


class Forge:
    def __init__(self, materials):
        self.mats=materials
        self.points=[];self.faces=[];self.slots=[];self.weights=[]
        self.indices={m.name:i for i,m in enumerate(materials)}

    def vert(self, xyz, weights):
        i=len(self.points)
        self.points.append(tuple(xyz))
        ws={weights:1.0} if isinstance(weights,str) else weights
        if not ws or any(w<0 for w in ws.values()):raise ValueError((xyz,weights))
        total=sum(ws.values())
        self.weights.append({j:w/total for j,w in ws.items() if w>1e-6})
        return i

    def face(self, indices, slot):
        if len(set(indices))!=len(indices):raise ValueError(indices)
        self.faces.append(tuple(indices));self.slots.append(self.indices[slot])

    def poly(self, points, slot, weights):
        if isinstance(weights,list):
            ids=[self.vert(p,w) for p,w in zip(points,weights,strict=True)]
        else:
            ids=[self.vert(p,weights) for p in points]
        self.face(ids,slot)
        return ids

    def palette(self, slot, i, j=0):
        """A controlled facet rhythm rather than random hue noise."""
        if isinstance(slot,str):return slot
        return slot[(i*3+j*2+(i+j)//3)%len(slot)]

    def rings(self, rings, slot, cap=None, triangulate=False):
        """Connect regular equal-count rings of (position,weight) vertices."""
        ids=[[self.vert(p,w) for p,w in ring] for ring in rings]
        n=len(ids[0])
        if cap:
            self.face(tuple(reversed(ids[0])),self.palette(cap,0))
            self.face(ids[-1],self.palette(cap,1))
        for k,(a,b) in enumerate(zip(ids,ids[1:])):
            for i in range(n):
                j=(i+1)%n
                if triangulate and (k+i)%3==0:
                    self.face((a[i],a[j],b[j]),self.palette(slot,i,k))
                    self.face((a[i],b[j],b[i]),self.palette(slot,j,k+1))
                else:
                    self.face((a[i],a[j],b[j],b[i]),self.palette(slot,i,k))
        return ids

    def torso(self, sections, n, slot, bone, angle=0.0, cap=None, tri=False):
        """Horizontal elliptical rings (z, cx, cy, rx, ry[, j or weights])."""
        rings=[]
        for z,x,y,rx,ry,*joint in sections:
            w=joint[0] if joint else bone
            rings.append([((x+cos(i*2*pi/n+angle)*rx,y+sin(i*2*pi/n+angle)*ry,z),w) for i in range(n)])
        return self.rings(rings,slot,cap or self.palette(slot,0),tri)

    def tube(self, sections, n, slot, bone, angle=0.0, cap=None, tri=False):
        """Swept faceted elliptical tube (xyz, radial-a, radial-b[, weights])."""
        pts=[Vector(s[0]) for s in sections]
        rings=[]
        old_axis=None
        for k,s in enumerate(sections):
            _,ra,rb,*joint=s; p=pts[k];w=joint[0] if joint else bone
            d=(pts[min(len(pts)-1,k+1)]-pts[max(0,k-1)]).normalized()
            if not d.length:raise ValueError(('zero sweep',s))
            ref=old_axis if old_axis is not None else Vector((0,1,0))
            a=ref-d*ref.dot(d)
            if a.length<.03:
                ref=Vector((1,0,0));a=ref-d*ref.dot(d)
            a.normalize();b=d.cross(a).normalized();old_axis=a
            rings.append([(p+a*(cos(i*2*pi/n+angle)*ra)+b*(sin(i*2*pi/n+angle)*rb),w) for i in range(n)])
        return self.rings(rings,slot,cap or self.palette(slot,0),tri)

    def limb(self, start, end, r1, r2, slot, bone, n=8, thick=.8, tri=False):
        return self.tube([(start,r1,thick*r1),(mix(start,end,.18),r1*1.05,thick*r1*1.05),
                          (mix(start,end,.82),r2*1.08,thick*r2*1.08),(end,r2,thick*r2)],n,slot,bone,tri=tri)

    def orb(self, c, scale, n, slot, bone, yspin=0, segments=4):
        x,y,z=c;rx,ry,rz=scale
        profile=[(-1.0,.045)]
        profile += [(sin(-pi/2+pi*j/segments),cos(-pi/2+pi*j/segments)) for j in range(1,segments)]
        profile += [(1.0,.045)]
        return self.torso([(z+dz*rz,x,y,max(.008,s*rx),max(.008,s*ry)) for dz,s in profile],n,slot,bone,yspin,tri=True)

    def plate(self, outline, y, thickness, slot, bone, bevel=.11, ridge=.08, trim=None, outward=-1):
        """Ridged/thick convex-ish fantasy plate in X/Z, beveled by a smaller inset.

        Outline entries can give an explicit curved offset in depth as (x,z,dy).
        """
        n=len(outline);cx=sum(p[0] for p in outline)/n;cz=sum(p[1] for p in outline)/n
        outer=[];back=[];inset=[]
        for x,z,*dy in outline:
            d=dy[0] if dy else 0
            outer.append(self.vert((x,y+d,z),bone))
            back.append(self.vert((x,y+d-outward*thickness,z),bone))
            inset.append(self.vert((cx+(x-cx)*(1-bevel),y+d+outward*min(.09,thickness*.68),cz+(z-cz)*(1-bevel)),bone))
        keel=self.vert((cx,y+outward*(min(.09,thickness*.68)+ridge),cz),bone)
        self.face(tuple(reversed(back)),self.palette(slot,0))
        for i in range(n):
            j=(i+1)%n
            self.face((outer[i],back[i],back[j],outer[j]),trim or self.palette(slot,i,3))
            self.face((outer[i],outer[j],inset[j],inset[i]),trim or self.palette(slot,i,2))
            self.face((inset[i],inset[j],keel),self.palette(slot,i,0))

    def streak(self, points, radii, slot, bone, n=5):
        rr=radii if isinstance(radii,(list,tuple)) else [radii]*len(points)
        return self.tube([(p,r,r) for p,r in zip(points,rr,strict=True)],n,slot,bone)

    def wedgegem(self, c, size, depth, slot, edge, bone):
        x,y,z=c;rx,rz=size
        self.plate([(x-rx,z),(x,z+rz),(x+rx,z),(x,z-rz)],y,depth,slot,bone,.08,depth*.72,edge)

    def mesh(self,name,armature):
        m=bpy.data.meshes.new(name+' sculpt');m.from_pydata(self.points,[],self.faces)
        for matl in self.mats:m.materials.append(matl)
        for face,slot in zip(m.polygons,self.slots,strict=True):face.material_index=slot
        bm=bmesh.new();bm.from_mesh(m);bmesh.ops.recalc_face_normals(bm,faces=list(bm.faces));bm.to_mesh(m);bm.free();m.update()
        ob=bpy.data.objects.new(name,m);bpy.context.collection.objects.link(ob)
        ob.parent=armature
        groups={b.name:ob.vertex_groups.new(name=b.name) for b in armature.data.bones}
        for vid,influences in enumerate(self.weights):
            for bone,influence in influences.items():groups[bone].add([vid],influence,'REPLACE')
        mod=ob.modifiers.new('Boss Forge / weighted skin','ARMATURE');mod.object=armature
        ob['style']='Original faceted Blender character; one palette-and-skin mesh'
        return ob

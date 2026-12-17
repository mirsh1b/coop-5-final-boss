"""Shared two-surface static art pipeline; no textures, armatures or physics."""
from __future__ import annotations

from math import cos, sin, pi
from types import SimpleNamespace

import bmesh
import bpy

from forge_geometry import Forge, rgb


def shader(name: str, glow: bool, emission: str = 'b6e9f0'):
    material=bpy.data.materials.new(name)
    material.use_nodes=True
    material.use_backface_culling=False
    nodes=material.node_tree.nodes
    principal=nodes.get('Principled BSDF')
    principal.inputs['Base Color'].default_value=(1,1,1,1)
    principal.inputs['Roughness'].default_value=.77 if not glow else .48
    principal.inputs['Metallic'].default_value=.08 if not glow else .14
    tint=nodes.new('ShaderNodeVertexColor')
    tint.layer_name='Finish'
    material.node_tree.links.new(tint.outputs['Color'],principal.inputs['Base Color'])
    if glow:
        principal.inputs['Emission Color'].default_value=rgb(emission)
        principal.inputs['Emission Strength'].default_value=.28
    return material


class PropForge(Forge):
    def __init__(self,palette):
        self.palette_data=palette
        super().__init__([SimpleNamespace(name=key) for key in palette])

    def asset_mesh(self,key,families=('cold masonry','frosted glass'),emission='b6e9f0'):
        geometry=bpy.data.meshes.new(key+' / hand-faceted mesh')
        geometry.from_pydata(self.points,[],self.faces)
        color=geometry.color_attributes.new(name='Finish',type='FLOAT_COLOR',domain='CORNER')
        geometry.color_attributes.active_color=color
        materials=[shader(key+' / '+families[0],False)]
        has_glow=any(self.palette_data[list(self.palette_data)[slot]][1] for slot in self.slots)
        if has_glow:
            materials.append(shader(key+' / '+families[1],True,emission))
        for m in materials:
            geometry.materials.append(m)
        for face,slot in zip(geometry.polygons,self.slots,strict=True):
            shade,glow=self.palette_data[list(self.palette_data)[slot]]
            face.material_index=int(glow)
            linear=rgb(shade)
            for i in face.loop_indices:
                color.data[i].color=linear
        bm=bmesh.new()
        bm.from_mesh(geometry)
        bmesh.ops.recalc_face_normals(bm,faces=list(bm.faces))
        bm.to_mesh(geometry)
        bm.free()
        geometry.update()
        geometry.color_attributes.active_color=geometry.color_attributes['Finish']
        mesh=bpy.data.objects.new(key,geometry)
        bpy.context.scene.collection.objects.link(mesh)
        return mesh

    def prism(self,xy,z0,z1,key,cap=None,bevel=0.09):
        cx=sum(x for x,_ in xy)/len(xy);cy=sum(y for _,y in xy)/len(xy)
        dz=abs(z1-z0)*min(.31,bevel*1.5)
        cuts=[(z0,1-bevel),(z0+dz,1),(z1-dz,1),(z1,1-bevel)]
        rings=[[((cx+(x-cx)*fac,cy+(y-cy)*fac,z),'Stone') for x,y in xy] for z,fac in cuts]
        return self.rings(rings,key,cap or self.palette(key,0),True)

    def disc(self,x,y,z0,z1,rx,ry,key,n=8,bevel=.08,rot=0.0):
        xy=[(x+cos(2*pi*i/n+rot)*rx,y+sin(2*pi*i/n+rot)*ry) for i in range(n)]
        return self.prism(xy,z0,z1,key,bevel=bevel)

    def slab(self,x,y,z,sx,sy,sz,key,bevel=.10):
        dx=sx/2;dy=sy/2
        xy=[(x-dx,y-dy),(x+dx,y-dy),(x+dx,y+dy),(x-dx,y+dy)]
        return self.prism(xy,z,z+sz,key,bevel=bevel)

    def curve(self,points,thickness,key,n=5):
        if isinstance(thickness,(list,tuple)):
            radii=thickness
        else:
            radii=[thickness for _ in points]
        return self.streak(points,radii,key,'Stone',n)

    def relief(self,outline,y,depth,key,trim=None,face=1):
        yy=y*face
        return self.plate(outline,yy,depth,key,'Stone',.11,depth*.34,trim,outward=-face)

    def gem(self,center,span,key,n=5,phase=0.0):
        x,y,z=center
        dx,dy,az=span
        points=[(x+cos(i*2*pi/n+phase)*dx,y+sin(i*2*pi/n+phase)*dy,z) for i in range(n)]
        for i in range(n):
            j=(i+1)%n
            self.poly([points[i],points[j],(x-dx*.065,y,z+az)],self.palette(key,i),'Stone')
            self.poly([points[j],points[i],(x+dx*.12,y+.031,z-az*.71)],self.palette(key,1,i),'Stone')

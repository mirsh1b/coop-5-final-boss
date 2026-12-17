"""Deforming humanoid skeleton and planted-foot analytic IK helpers.

Actions are baked to actual joints. No constraints/add-ons required at runtime.
Coordinate system: Blender Z-up, local -Y forward, origin is the sole midpoint.
"""
from math import sqrt, radians
from mathutils import Vector, Euler, Matrix, Quaternion
import bpy

V=Vector
I=Matrix.Identity(4)


class Humanoid:
    def __init__(self,key):
        self.key=key
        self.b={}
        self.hips={'vulkan':.50,'mortis':.42,'gromm':.58,'zevron':.37}.get(key,.46)
        self.shoulder={'vulkan':1.14,'mortis':.82,'gromm':1.30,'zevron':.76}.get(key,.92)
        self.forearm={'vulkan':.69,'mortis':.74,'gromm':.75,'zevron':.71}.get(key,.72)
        self.thigh={'vulkan':.96,'mortis':1.00,'gromm':.99,'zevron':1.04}.get(key,1)
        self.upper={'vulkan':.78,'mortis':.82,'gromm':.82,'zevron':.80}.get(key,.78)
        self.sole=.21
        self.add('Root',(0,0,0),(0,0,.52))
        self.add('Pelvis',(0,0,2.20),(0,0,2.66),'Root')
        self.add('Spine',(0,0,2.63),(0,-.025,3.18),'Pelvis')
        self.add('Chest',(0,-.025,3.11),(0,-.03,3.88),'Spine')
        self.add('Neck',(0,-.025,3.82),(0,-.075,4.16),'Chest')
        self.add('Head',(0,-.075,4.07),(0,-.135,4.77),'Neck')
        self.add('Crown',(0,-.045,4.65),(0,-.045,5.20),'Head')
        for side,sign in (('L',1),('R',-1)):
            label=lambda stem:stem+'.'+side
            shoulder=V((sign*self.shoulder,.035,3.59))
            elbow=shoulder+V((sign*self.upper,.0,-.24))
            wrist=elbow+V((sign*self.forearm,-.13,-.23))
            hand=wrist+V((sign*.31,-.045,-.10))
            self.add(label('Clavicle'),(sign*.34,-.005,3.58),shoulder,'Chest')
            self.add(label('UpperArm'),shoulder,elbow,label('Clavicle'))
            self.add(label('Forearm'),elbow,wrist,label('UpperArm'))
            self.add(label('Hand'),wrist,hand,label('Forearm'))
            hip=(sign*self.hips,.035,2.20)
            knee=(sign*(self.hips+.105),-.095,2.20-self.thigh)
            ankle=(sign*(self.hips+.145),.055,self.sole+.035)
            toe=(sign*(self.hips+.145),-.55,self.sole-.019)
            self.add(label('Thigh'),hip,knee,'Pelvis')
            self.add(label('Shin'),knee,ankle,label('Thigh'))
            self.add(label('Foot'),ankle,toe,label('Shin'))
            self.add(label('Toe'),toe,(toe[0],-.76,.16),label('Foot'))
            self.add(label('Cloth'),(sign*.31,.45,3.05),(sign*.57,.78,1.8),'Chest')
            self.add(label('ClothTip'),(sign*.57,.78,1.8),(sign*.66,1.08,.61),label('Cloth'))
            self.add(label('Flap'),(sign*.38,-.31,2.43),(sign*.57,-.37,1.61),'Pelvis')
            self.add(label('Wing'),(sign*.55,.41,3.56),(sign*1.80,.62,4.42),'Chest')
            self.add(label('WingTip'),(sign*1.80,.62,4.42),(sign*3.10,.94,5.34),label('Wing'))
            extra=V((sign*.68,.105,2.97));e1=extra+V((sign*.57,.24,-.30));e2=e1+V((sign*.59,-.27,-.17))
            self.add(label('SpectralArm'),extra,e1,'Spine')
            self.add(label('SpectralForearm'),e1,e2,label('SpectralArm'))
            self.add(label('SpectralHand'),e2,e2+V((sign*.23,-.07,-.10)),label('SpectralForearm'))
        self.rig=None

    def add(self,name,head,tail,parent=None):self.b[name]=(V(head),V(tail),parent)
    def head(self,name):return self.b[name][0].copy()
    def tail(self,name):return self.b[name][1].copy()

    def build(self,name):
        d=bpy.data.armatures.new(name+' / original skeleton')
        rig=bpy.data.objects.new(name+'_Rig',d);bpy.context.collection.objects.link(rig)
        bpy.context.view_layer.objects.active=rig;rig.select_set(True);rig.show_in_front=True
        rig['facing']='Blender -Y / glTF +Z';rig['root_motion']='none, game controls body displacement'
        d.display_type='OCTAHEDRAL'
        bpy.ops.object.mode_set(mode='EDIT')
        for key,(h,t,parent) in self.b.items():
            e=d.edit_bones.new(key);e.head=h;e.tail=t;e.use_deform=True
            if parent:e.parent=d.edit_bones[parent]
        bpy.ops.object.mode_set(mode='OBJECT')
        self.rig=rig
        return rig

    def anchors(self):
        rig=self.rig
        for marker,bone,offset in [
            ('Hand_R','Hand.R',(0,-.11,.035)),('Hand_L','Hand.L',(0,-.11,.035)),
            ('Cast','Hand.L',(0,-.31,.045)),('Head','Head',(0,-.32,.39)),
            ('FX_Chest','Chest',(0,-.56,.49))]:
            e=bpy.data.objects.new(marker,None);bpy.context.collection.objects.link(e)
            e.empty_display_type='PLAIN_AXES';e.empty_display_size=.23
            e.parent=rig;e.parent_type='BONE';e.parent_bone=bone
            # Anchors authored as points in character rest coordinates. This
            # bind uses Blender bone-parent tail convention but exports as the
            # correct joint child, not a second root-space transform.
            e.matrix_world=Matrix.Translation(self.head(bone)+V(offset))
            e['boss_attachment']=marker


class PoseRig:
    """Small deterministic pose evaluator, then bpy channels get baked keys."""
    def __init__(self,humanoid):
        self.h=humanoid;self.rig=humanoid.rig
        self.order=list(humanoid.b)
        self.rest={b.name:b.matrix_local.copy() for b in self.rig.data.bones}
        self.rest_inv={k:m.inverted() for k,m in self.rest.items()}
        self.links={};self.basis={}
        for name,(_,_,parent) in humanoid.b.items():
            self.links[name]=self.rest_inv[parent]@self.rest[name] if parent else self.rest[name]
        self.reset()

    def reset(self):self.basis={j:I.copy() for j in self.order};self.matrices={}

    def plane(self,name):
        parent=self.h.b[name][2]
        return self.world(parent)@self.links[name] if parent else self.links[name]

    def world(self,name):
        if name not in self.matrices:self.matrices[name]=self.plane(name)@self.basis[name]
        return self.matrices[name]

    def hpoint(self,name):return self.world(name).translation.copy()

    def local(self,name, xyz=(0,0,0), offset=(0,0,0), scale=(1,1,1)):
        """XYZ angles and offset are expressed in neutral character axes."""
        rest_q=self.rest[name].to_quaternion()
        q=rest_q.inverted()@Euler(tuple(radians(v) for v in xyz),'XYZ').to_quaternion()@rest_q
        t=rest_q.inverted()@V(offset)
        self.basis[name]=Matrix.LocRotScale(t,q,V(scale));self.matrices.clear()

    def absolute(self,name,head,orient):
        desired=Matrix.LocRotScale(V(head),orient,V((1,1,1)))
        base=self.plane(name)
        self.basis[name]=base.inverted()@desired;self.matrices.clear()

    def vector_rotation(self,name,direction):
        rest_dir=self.h.tail(name)-self.h.head(name)
        delta=rest_dir.normalized().rotation_difference(direction.normalized())
        return delta@self.rest[name].to_quaternion()

    def angle(self,name,xyz):
        return Euler(tuple(radians(v) for v in xyz),'XYZ').to_quaternion()@self.rest[name].to_quaternion()

    def align(self,name,a,b):
        self.absolute(name,a,self.vector_rotation(name,V(b)-V(a)))

    def pair(self,top,bottom,tip,target,bend,tip_angle=(0,0,0)):
        """Resolve elbow/knee as two-length triangle. No bone stretching."""
        a=self.hpoint(top)
        l1=(self.h.tail(top)-self.h.head(top)).length
        l2=(self.h.tail(bottom)-self.h.head(bottom)).length
        delta=V(target)-a;d=delta.length
        direction=delta.normalized() if d>.01 else V((0,0,-1))
        d=max(abs(l1-l2)+.017,min(l1+l2-.017,d))
        p=V(bend)-direction*V(bend).dot(direction)
        if p.length<.025:
            p=V((0,1,0))-direction*direction.y
        if p.length<.025:p=V((1,0,0))-direction*direction.x
        p.normalize()
        mid=(l1*l1-l2*l2+d*d)/(2*d)
        lift=sqrt(max(0,l1*l1-mid*mid))
        joint=a+direction*mid+p*lift;b=a+direction*d
        self.align(top,a,joint);self.align(bottom,joint,b)
        self.absolute(tip,b,self.angle(tip,tip_angle))
        return b

    def hand(self,side,xyz,angle):
        sign=1 if side=='L' else -1
        return self.pair('UpperArm.'+side,'Forearm.'+side,'Hand.'+side,xyz,(sign,-.05,-.75),angle)

    def foot(self,side,xyz,angle):
        sign=1 if side=='L' else -1
        return self.pair('Thigh.'+side,'Shin.'+side,'Foot.'+side,xyz,(sign*.17,-1,.04),angle)

    def offset_from_bind(self,name,point):return self.world(name)@self.rest_inv[name]@V(point)

    def key(self,frame):
        for name in self.order:
            b=self.rig.pose.bones[name]
            b.rotation_mode='QUATERNION'
            loc,rot,scale=self.basis[name].decompose()
            b.location=loc;b.rotation_quaternion=rot;b.scale=scale
            b.keyframe_insert('location',frame=frame,group=name)
            b.keyframe_insert('rotation_quaternion',frame=frame,group=name)
            b.keyframe_insert('scale',frame=frame,group=name)

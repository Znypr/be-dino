"""Blender -b --factory-startup -P export.py -- <folder with Honeycrest.blend and stegosaurus/>"""
import json, sys, runpy, math, gzip
from pathlib import Path
import bpy
from mathutils import Matrix, Vector, Euler

root = Path(__file__).resolve().parents[2]
source = Path(sys.argv[-1])
out = root / 'assets' / 'astra_comparison'
out.mkdir(parents=True, exist_ok=True)
axes = Matrix(((0,-1,0),(0,0,1),(-1,0,0)))
bird_axes = Matrix(((1,0,0),(0,0,1),(0,-1,0)))
bird = runpy.run_path(str(root/'tools/blender/cockatoo_anim.py'))

def frame(m):
    q = m.to_quaternion().normalized()
    return [round(x,6) for x in (*m.translation,q.x,q.y,q.z,q.w)]

def track(keys,t):
    if not keys:
        return Vector((0,0,0))
    for a,b in zip(keys,keys[1:]):
        if t <= b[0]:
            return Vector(a[1:]).lerp(Vector(b[1:]),(t-a[0])/(b[0]-a[0]))
    return Vector(keys[-1][1:])

def convert(eagle):
    name = 'Astra' if eagle else 'Stego'
    bpy.ops.wm.open_mainfile(filepath=str(source/('Honeycrest.blend' if eagle else 'stegosaurus/build/Stegosaurus.blend')))
    scene = bpy.context.scene
    if eagle:
        pivots = {'Body':(0,0,1.8),'Head':(.94,0,3.54),'Tail':(-1,0,1.56)}
        for side,y in [('R',-1),('L',1)]:
            pivots['Arm'+side]=(.74,y*1.16,3.38)
            pivots['Leg'+side]=(0,y,1.53)
            pivots['Foot'+side]=(.08,y,.55)
        names=list(pivots)
        parents=bird['PARENT']
        bind={n:Matrix.Translation(axes@Vector(p)) for n,p in pivots.items()}
    else:
        arm=bpy.data.objects['Stegosaurus Rig']
        bones=[b for b in arm.data.bones if b.use_deform]
        names=[b.name for b in bones]
        parents={b.name:b.parent.name if b.parent else None for b in bones}
        def world(m):
            return axes.to_4x4()@arm.matrix_world@m
        bind={b.name:world(b.matrix_local) for b in bones}
        image=bpy.data.images['Stegosaurus_Palette.png']
        pixels=list(image.pixels)
    def local(n,pose):
        parent=parents[n]
        return pose[parent].inverted()@pose[n] if parent else pose[n]
    data={'bones':[[n,names.index(parents[n])+1 if parents[n] else 0,frame(bind[n])] for n in names],
          'clips':{},'parts':[]}
    coords=[]
    for o in scene.objects:
        if o.type!='MESH' or o.hide_render or len(o.data.vertices)<10: continue
        me=o.evaluated_get(bpy.context.evaluated_depsgraph_get()).data if eagle else o.data
        me.calc_loop_triangles()
        group=o.users_collection[0].name[:2]
        side='R' if o.matrix_world.translation.y<0 else 'L'
        if eagle:
            joint={'01':'Body','02':'Arm'+side,'03':('Leg' if o.name.startswith(('Trouser','Cuff','Ankle')) else 'Foot')+side,'04':'Tail','05':'Head','06':'Head','07':'Head'}[group]
        shiny=group=='06' and not o.name.startswith('Brow') if eagle else o.name=='Eyes and catchlights'
        part=next((p for p in data['parts'] if p['gloss']==shiny and len(p['f'])+len(me.loop_triangles)<19000),None)
        if part is None:
            part={'v':[],'f':[],'gloss':shiny}
            data['parts'].append(part)
        start=len(part['v'])+1
        for v in me.vertices:
            p=axes@(o.matrix_world@v.co)
            coords.append(p)
            weights=[(names.index(joint)+1,1)] if eagle else [(names.index(o.vertex_groups[g.group].name)+1,g.weight) for g in v.groups if g.weight>0 and o.vertex_groups[g.group].name in names]
            assert weights
            part['v'].append([*[round(x,5) for x in p],[k for k,w in weights],[round(w,6) for k,w in weights]])
        for f in me.loop_triangles:
            if eagle:
                rgb=me.materials[f.material_index].diffuse_color[:3]
                c=[round(255*x**(1/2.2)) for x in rgb]
            else:
                u,v=me.uv_layers.active.data[f.loops[0]].uv
                i=4*(int(v*image.size[1])*image.size[0]+int(u*image.size[0]))
                c=[round(x*255) for x in pixels[i:i+3]]
            part['f'].append([*[i+start for i in f.vertices],c[0]*65536+c[1]*256+c[2],int(f.use_smooth)])
    lo,hi=[Vector([op(p[i] for p in coords) for i in range(3)]) for op in (min,max)]
    size=hi-lo
    data['scale']=(8.12/1.1**4)/(math.prod(size)**(1/3)) if eagle else 7.26/size.y
    data['floor']=lo.y
    print(name,size,lo,hi,data['scale'],[(len(p['v']),len(p['f']),len(set(f[3] for f in p['f']))) for p in data['parts']])
    if eagle:
        for label in ('Idle','Walk','Jump'):
            clip=bird['ANIMS'][label]
            count=round(clip['length']*30)
            frames=[]
            for j in range(count+1):
                pose=[]
                for n in names:
                    keys=clip['tracks'].get(n,{})
                    t=clip['length']*j/count
                    r=Euler([math.radians(x) for x in track(keys.get('rot'),t)]).to_matrix()
                    m=(bird_axes@r@bird_axes.transposed()).to_4x4()
                    m.translation=bird_axes@track(keys.get('pos'),t)
                    if label=='Jump' and n=='Body': m.translation=Vector()
                    pose.append(frame(m))
                frames.append(pose)
            data['clips'][label]=frames
    else:
        for action in bpy.data.actions:
            arm.animation_data.action=action
            frames=[]
            for j in range(1,int(action.frame_range[1])+1):
                scene.frame_set(j)
                pose={n:world(arm.pose.bones[n].matrix) for n in names}
                frames.append([frame(local(n,bind).inverted()@local(n,pose)) for n in names])
            data['clips'][action.name]=frames
    raw = json.dumps(data,separators=(',',':')).encode('ascii')
    (out/(name+'.json.gz')).write_bytes(gzip.compress(raw,mtime=0))
convert(False)
convert(True)

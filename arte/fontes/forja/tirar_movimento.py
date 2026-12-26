# blender -b --python tirar.py -- <pasta|arquivo.glb> <saida.npz>: giro e posição de cada osso, no mundo (Y para cima, frente +Z), por quadro.
import bpy,sys,glob,os,numpy as np
from mathutils import Matrix
src,out=sys.argv[-2:]
C=np.array([[1,0,0],[0,0,1],[0,-1,0]],float)
D={}
def grava(nome,arm,ini,fim):
    s=bpy.context.scene; ps=arm.pose.bones; M=[]
    for f in range(int(ini),int(fim)+1):
        s.frame_set(f); w=arm.matrix_world
        M.append([np.array(w@b.matrix) for b in ps])
    M=np.array(M); R=M[:,:,:3,:3]; R=R/np.linalg.norm(R,axis=2,keepdims=True)
    D[nome+'|R']=np.einsum('ij,tbjk->tbik',C,R); D[nome+'|P']=np.einsum('ij,tbj->tbi',C,M[:,:,:3,3]); D[nome+'|B']=np.array([b.name.split(':')[-1].replace('mixamorig_','') for b in ps])
def repouso(nome,arm):
    w=arm.matrix_world; M=np.array([np.array(w@b.matrix_local) for b in arm.data.bones]); R=M[:,:3,:3]; R=R/np.linalg.norm(R,axis=1,keepdims=True)
    D[nome+'|R0']=np.einsum('ij,bjk->bik',C,R); D[nome+'|P0']=M[:,:3,3]@C.T; D[nome+'|B0']=np.array([b.name.split(':')[-1].replace('mixamorig_','') for b in arm.data.bones])
if src.endswith('.glb'):
    bpy.ops.wm.read_factory_settings(use_empty=True); bpy.ops.import_scene.gltf(filepath=src)
    arm=[o for o in bpy.data.objects if o.type=='ARMATURE'][0]; repouso('_',arm); bpy.context.scene.render.fps=30
    for a in list(bpy.data.actions):
        arm.animation_data_create(); arm.animation_data.action=a
        try: arm.animation_data.action_slot=a.slots[0]
        except Exception: pass
        for t in arm.animation_data.nla_tracks: t.mute=True
        grava(a.name,arm,*a.frame_range); print('OK',a.name,a.frame_range[1]-a.frame_range[0])
else:
    for f in sorted(glob.glob(src+'/*.fbx')):
        bpy.ops.wm.read_factory_settings(use_empty=True); bpy.ops.import_scene.fbx(filepath=f)
        arm=[o for o in bpy.data.objects if o.type=='ARMATURE'][0]; n=os.path.basename(f)[:-4].replace('sword and shield ','')
        if n=='X Bot': repouso('_',arm)
        else: grava(n,arm,*arm.animation_data.action.frame_range)
np.savez_compressed(out,**D)

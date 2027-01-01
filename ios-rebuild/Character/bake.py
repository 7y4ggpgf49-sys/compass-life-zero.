"""Offline authoring. Requires numpy, scipy and Pillow. Only CC0 data is imported."""
import os,sys,hashlib,subprocess,struct,io
from pathlib import Path
from PIL import Image
from scipy.sparse import coo_matrix
from scipy.interpolate import CubicSpline
root=Path(__file__).resolve().parent
cache=Path(sys.argv[1]).resolve()
cache.mkdir(exist_ok=True)
os.chdir(cache)
base='https://raw.githubusercontent.com/makehumancommunity/'
mpfb=base+'mpfb2/894957c40086d0751655c05fd75554014d186503/src/mpfb/data/'
mh=base+'makehuman/a8bc2d54ff0ac92e78ff71431b1023eda42bf482/makehuman/data/eyes/high-poly/'
sources={'base.obj':mpfb+'3dobjs/base.obj','eyes.obj':mh+'high-poly.obj','high-poly.mhclo':mh+'high-poly.mhclo'}
for k in ['rig','weights']:
 name=k+'.default.json'
 sources[name]=mpfb+'rigs/standard/'+name
for k in ['caucasian','asian','african']:
 name=k+'-female-young.target.gz'
 sources[name]=mpfb+'targets/macrodetails/'+name
for k in ['eye-left-closure','eye-right-closure','eyebrows-left-up','eyebrows-right-up','eyebrows-left-down','eyebrows-right-down','mouth-open','mouth-corner-puller','mouth-pursing']:
 name=k+'.target.gz'
 sources[name]=mpfb+'targets/expression/units/caucasian/'+name
for name,url in sources.items():
 if not Path(name).exists():subprocess.run(['curl','-fsSL',url,'-o',name],check=True)
digest=''.join(hashlib.sha256(Path(n).read_bytes()).hexdigest()+'  '+n+'  '+url+'\n' for n,url in sources.items())
if (root/'inputs.sha256').exists():assert digest==(root/'inputs.sha256').read_text()
else:(root/'inputs.sha256').write_text(digest)
import numpy as np, collections,json,gzip
from pathlib import Path
def obj(path):
 pts=[];groups=collections.defaultdict(list);g=''
 for line in open(path):
  if line.startswith('g '):g=line.split()[1]
  if line.startswith('v '):pts.append([float(i) for i in line.split()[1:]])
  if line.startswith('f '):groups[g].append([int(i.split('/')[0])-1 for i in line.split()[1:]])
 return np.array(pts),groups
v,g=obj('base.obj')
def delta(name):
 d=np.zeros_like(v)
 with gzip.open(name+'.target.gz') as f:
  for l in f:
   if l.startswith(b'#') or not l.strip():continue
   i,*xyz=l.split(); d[int(i)]=xyz
 return d
v+=sum(w*delta(k+'-female-young') for k,w in [('caucasian',.68),('asian',.19),('african',.13)])
def joint(n):return v[np.unique(g[n])].mean(0)
r=json.load(open('rig.default.json'))
def pivot(h):
 if 'cube_name' in h:return joint(h['cube_name'])
 if 'vertex_index' in h:return v[h['vertex_index']]
 return v[h['vertex_indices']].mean(0)
j={k:pivot(a['head']) for k,a in r.items()}
rng=np.random.default_rng(1443)
# Pack the original humanoid hierarchy. Facial and toe weights fold into
# their ancestors. Face motion is supplied by anatomical expression targets.
keep=[k for k in r if k.startswith(('root','spine','pelvis','neck','head','clavicle','shoulder','upper','lower','foot','wrist','finger','eye.'))]
bones=[]
def ancestor(k):
 while k and k not in keep:k=r[k]['parent']
 return k
def emit(k):
 if not k or k in bones:return
 emit(ancestor(r[k]['parent']))
 bones.append(k)
for k in keep: emit(k)
parents=[bones.index(ancestor(r[k]['parent'])) if k!='root' else -1 for k in bones]
for i in range(6):
 n='stream'+str(i)
 j[n]=np.array([0,7.06,.26])
 parents.append(bones.index('head'));bones.append(n)
W=np.zeros((len(v),len(bones)))
for key,entries in json.load(open('weights.default.json'))['weights'].items():
 if key in r:
  for idx,weight in entries:W[idx,bones.index(ancestor(key))]+=weight
def normalize(a):
 return a/np.maximum(1e-9,np.linalg.norm(a,axis=1,keepdims=True))
def tri(f):
 return np.vstack([f[:,[0,1,2]],f[:,[2,3,0]]])
def norms(p,f):
 t=tri(f);a,b,c=p[t].transpose(1,0,2)
 n=np.zeros_like(p)
 d=np.cross(b-a,c-a)
 for idx in t.T:np.add.at(n,idx,d)
 return normalize(n)
def subdivide(f,n):
 # Catmull-Clark subdivision matrix, applied identically to skin, rig and expressions.
 edges,inverse=np.unique(np.sort(np.stack([f,np.roll(f,-1,axis=1)],2).reshape(-1,2),axis=1),axis=0,return_inverse=True)
 ids=inverse.reshape(f.shape)
 def avg(a,n):
  ri=np.arange(len(a)).repeat(a.shape[1])
  return coo_matrix((np.full(a.size,1/a.shape[1]),(ri,a.ravel())),shape=(len(a),n)).tocsr()
 import scipy.sparse as sp
 F=avg(f,n);E=avg(edges,n);adj=avg(ids,len(edges)).T.tocsr()*4
 assert np.all(adj.sum(axis=1)==2)
 deg=np.asarray(F.sum(axis=0)).ravel()*4
 d=sp.diags(1/deg)
 V=d@d@(F.T@F*4+E.T@E*4)+sp.eye(n)-d*3
 S=sp.vstack((V,E*.5+adj@F*.25,F)).tocsr()
 q=np.stack([f,ids+n,np.repeat((np.arange(len(f))+n+len(edges))[:,None],4,1),np.roll(ids,1,axis=1)+n],2)
 return S,q.reshape(-1,4)
def rgb(a):
 return np.broadcast_to(np.array(a)/255,(1,1,3))
def texture(kind):
 N=1024 if kind=='skin' else 512
 y,x=np.mgrid[0:N,0:N]/N
 x=(x-.5)*2
 y=1-2*y
 def mix(c,t,alpha):
  return c+(rgb(t)-c)*np.clip(alpha,0,1)[:,:,None]
 if kind=='skin':
  y=y*1.35+6.64
  x=abs(x)
  def blur(u,w,z,h):return np.exp(-((x-u)/w)**2-((y-z)/h)**2)
  c=mix(rgb([199,139,108]),[238,182,139],blur(0,.6,6.68,1.1))
  c=mix(c,[171,69,62],.28*blur(.42,.17,6.42,.125))
  c=mix(c,[71,37,36],.53*blur(.31,.19,6.76,.064)+.31*blur(.145,.052,6.7,.15))
  c=mix(c,[100,53,45],.22*blur(.3,.16,6.585,.044))
  c=mix(c,[56,24,18],.8*blur(.087,.04,6.296,.021))
  # Fine tapered brow, eyeliner and vermilion.
  width=np.clip(1-(x-.13)/.42,.04,1)
  brow=6.874+.052*np.sin((x-.135)*8.6)-.09*(x-.25)
  c=mix(c,[42,23,22],np.exp(-((y-brow)/(.03*width+.006))**2)*np.clip((x-.1)*27,0,1)*np.clip((.52-x)*42,0,1)*(.91+.09*np.sin(500*x-50*y)))
  lid=6.68+.048*np.maximum(0,1-((x-.302)/.154)**2)+.057*(x-.32)
  c=mix(c,[39,18,20],np.exp(-((y-lid)/.014)**2)*np.exp(-((x-.324)/.149)**6))
  mouth=6.073+.003*np.cos(28*x)
  thick=np.where(y>mouth,.064+.021*np.sin(19*x),.089-.012*np.exp(-x*x/.002))*(1-(x/.246)**2)
  c=mix(c,[144,55,57],np.clip((thick-abs(y-mouth))*55+.55,0,1)*.89)
  c=mix(c,[55,17,26],.9*blur(0,.205,6.074,.013))
  c=mix(c,[227,128,116],.33*blur(.045,.092,6.027,.012))
  c=mix(c,[130,63,40],.22*blur(.133,.056,6.43,.176))
  # Layered pigment, lashes and subtle pores in face coordinates.
  c=mix(c,[125,66,54],.21*blur(.31,.21,6.57,.042))
  c=mix(c,[90,36,26],.26*blur(.26,.15,6.8,.035))
  c=mix(c,[34,19,13],np.exp(-((y-lid-.014)/.013)**2)*np.exp(-((x-.338)/.181)**6))
  c=mix(c,[215,109,102],.29*blur(.435,.17,6.43,.13))
  c=mix(c,[91,47,27],np.clip(rng.normal(-2.25,1,(N,N)),0,.6)*blur(.32,.28,6.45,.083))
  c+=rng.normal(0,.017,(N,N,1))
 elif kind=='eyes':
  rad=np.hypot(x,y);theta=np.arctan2(y,x)
  c=mix(rgb([221,211,196]),[98,68,57],np.clip((rad-.46)*1.6,0,.9))
  c=mix(c,[43,33,26],np.clip((.49-rad)*200,0,1))
  streak=.56+.14*np.sin(87*theta+rad*15)+.12*np.sin(137*theta)+.15*np.cos(theta*33-rad*28)
  c=mix(c,[196,133,46],np.clip((.426-rad)*21,0,1)*streak)
  c=mix(c,[15,10,11],np.clip((.245-rad)*160,0,1))
  c=mix(c,[255,255,245],np.exp(-((x+.135)**2+(y-.163)**2)/.0017))
 else:
  c=np.broadcast_to(rgb([24,25,32]),(N,N,3)).copy()
  c+=((np.sin(x*480)*np.cos(y*415))*.011+rng.normal(0,.006,(N,N)))[:,:,None]
 im=Image.fromarray(np.uint8(np.clip(c*255,0,255)))
 data=io.BytesIO();im.save(data,format="PNG")
 return data.getvalue()
textures={k:texture(k) for k in ('skin','eyes','suit')}
def bind(n,k):
 a=np.zeros((n,len(bones)));a[:,bones.index(k)]=1;return a
def parts(detailed):
 f=np.array(g['body'])
 p=v[:13380].copy();w=W[:len(p)].copy()
 # Tailored black one-piece, integrated with original topology. A smooth
 # seam at the collar and wrist replaces the visible surface below it.
 x,y,z=p.T
 cloth=(y<5.32)&~((np.abs(x)>3.2)&(.51*abs(x)-.55*y+.66*z>2.17))
 adjacency=coo_matrix((np.ones(f.size),(f.flatten(),np.roll(f,1,axis=1).flatten())),shape=(len(p),len(p))).tocsr()
 for _ in range(14):
  smooth=(adjacency@p)/np.maximum(1,adjacency.sum(1).A)
  p[cloth]=.61*p[cloth]+.39*smooth[cloth]
 p[cloth]+=norms(p,f)[cloth]*.059
 # Wrap the toe region in a fitted, flat-soled boot.
 toes=(p[:,1]<-7.44)&(p[:,2]>.76)
 p[toes,1]=np.maximum(-8.16,p[toes,1]+.105)
 p[toes,2]+=.11
 for _ in range(24):
  smooth=(adjacency@p)/np.maximum(1,adjacency.sum(1).A)
  p[toes]=.69*p[toes]+.31*smooth[toes]

 shapes=[delta('eye-left-closure')+delta('eye-right-closure'),delta('mouth-open'),delta('mouth-corner-puller'),delta('eyebrows-left-up')+delta('eyebrows-right-up'),delta('eyebrows-left-down')+delta('eyebrows-right-down'),delta('mouth-pursing')]
 ds=[d[:len(p)] for d in shapes]
 if detailed:
  s,f=subdivide(f,len(p))
  p=s@p;w=s@w;ds=[s@d for d in ds]
 centers=p[f].mean(1);x,y,z=centers.T
 cloth=(y<5.33)&~((abs(x)>3.2)&(.51*abs(x)-.55*y+.66*z>2.17))
 # Both sides share identical seam vertices including weights.
 seam=np.intersect1d(f[cloth],f[~cloth])
 p[seam[p[seam,1]>4],1]=5.33
 cuffs=seam[p[seam,1]<=4]
 for sign in [-1,1]:
  ix=cuffs[p[cuffs,0]*sign>0]
  axis=np.array([sign*.51,-.55,.66])
  mid=np.array([sign*4.11,1.63,1.5])
  p[ix]-=((p[ix]-mid)@axis)[:,None]*axis
 n=norms(p,f)
 # Conform the base layer to the head itself. Reserve a clean curved
 # hairline above the brows and round the boundary at the temples.
 x,y,z=centers.T
 near_face=np.clip((z-.42)/.50,0,1)
 line=6.28+near_face*(1.117-.45*x*x+.021*np.sin(7*x))
 scalp=(y>line)&(np.abs(x)<.86)
 cap,cap_faces=np.unique(f[scalp],return_inverse=True)
 cap_faces=cap_faces.reshape(-1,4)
 cp=p[cap]+n[cap]*.028
 # Relax the polygonal cutoff in the surface tangent plane. Include
 # the next ring for an even transition while preserving skull curvature.
 boundary=np.isin(cap,np.intersect1d(f[scalp],f[~scalp]))
 faces=cap_faces
 edges=np.stack([faces.ravel(),np.roll(faces,1,axis=1).ravel()])
 links=coo_matrix((np.ones(edges.shape[1]),edges),shape=(len(cp),len(cp))).tocsr()
 links=links+links.T
 ring=links[boundary,:][:,boundary]
 for _ in range(8):
  diff=(ring@cp[boundary])/np.maximum(1,ring.sum(1).A)-cp[boundary]
  normal=n[cap][boundary]
  cp[boundary]+=.51*(diff-normal*(diff*normal).sum(1)[:,None])
 for name,mask in [('suit',cloth),('skin',~cloth)]:
  idx,local=np.unique(f[mask],return_inverse=True)
  q=p[idx];x,y,z=q.T
  if name=='skin':
   u=np.where((z>.68)&(y>5.52),x,.984)
   uv=np.c_[.5+u*.5,.5-(y-6.64)/2.7].clip(.003,.997)
  else:uv=np.c_[x*.25,y*.25]
  yield name,q,local.reshape(-1,4),uv,w[idx],n[idx],[d[idx] for d in ds] if name=='skin' else []
 m=np.loadtxt('high-poly.mhclo',skiprows=next(i for i,l in enumerate(open('high-poly.mhclo')) if l.startswith('verts'))+1)
 q=(v[m[:,:3].astype(int)]*m[:,3:6,None]).sum(1)+m[:,6:]
 _,groups=obj('eyes.obj');f=np.array(groups[''])
 side=q[:,0]>0
 w=bind(len(q),'eye.R');w[side]=bind(sum(side),'eye.L')
 u=(q[:,0]-np.where(side,1,-1)*j['eye.L'][0])
 uv=np.c_[.5+u/.298,.5-(q[:,1]-6.686)/.298].clip(0,1)
 yield 'eyes',q,f,uv,w,norms(q,f),[]
 # Scalp ribbons follow the skull, then fall to the shoulder in six weighted locks.
 for fine in [False,True]:
  if fine and not detailed:continue
  strandCount=380 if fine else 88
  P=[];F=[];U=[];weights=[]
  rand=np.random.default_rng(316 if fine else 161)
  for i in range(strandCount):
   side=(-1,1)[i%2];u=(i//2+rand.random())/(strandCount/2)
   phase=rand.uniform(0,np.pi*2);a=u*2.28
   b=.05+rand.uniform(0,.1);length=rand.uniform(1.85,3.32)
   rx=.73+b;rz=1+b
   def xyz(r,t,h):return [side*rx*r*np.cos(t),h,.46-rz*r*np.sin(t)]
   key=[[-.088+side*.008,7.374+.46*np.sin(np.pi*u)-.32*u,1.275-1.67*u],
        [side*.236-.072,7.692+.026*side-.024*np.cos(6*u)+b,1.24-1.46*u],
        xyz(.75,a-.69,7.42+b+.028*side),xyz(.93,a-.59,6.96+b),xyz(1.01,a-.52,6.48),
        xyz(1.09,a-.13,5.82),xyz(1.25,a-.04,5.43),xyz(1.41,a,6.5-length)]
   # Front layers frame the cheeks. Back layers fall behind the shoulders.
   key[-1][2]+=1.24 if u<.13 else -.44
   key[-2][2]+=.46 if u<.13 else -.14
   if u<.16:
    key[5][2]+=.46*(1-u/.16)
    key[5][0]-=side*.115
    key[6][0]-=side*.17
    key[7][0]-=side*.18
   count=26 if detailed else 17
   t=np.linspace(0,1,count)
   center=CubicSpline(np.linspace(0,1,len(key)),key)(t)
   center[:,0]+=.05*np.sin(t*13+phase)*t
   center[:,2]+=.068*np.sin(t*16+phase)*t
   width=(.0032 if fine else .088)*rand.uniform(.52,1.22)*(1-t**5+.015)
   vec=np.c_[np.full(count,np.sin(a)),np.full(count,.16),np.full(count,side*np.cos(a))]
   tangent=normalize(np.gradient(center,axis=0))
   vec=normalize(vec-(vec*tangent).sum(1)[:,None]*tangent)
   offset=len(P)
   for h in range(count):
    for sgn in [-1,1]:
     P.append(center[h]+sgn*width[h]*vec[h])
     U.append([float(sgn>0),t[h]])
     st=np.clip((t[h]-.36)*1.7,0,1)
     weights.append((1-st)*bind(1,'head')[0]+st*bind(1,'stream'+str((i%2)*3+int(u*3)))[0])
    if h:
     m=offset+2*h;F.append([m-2,m-1,m+1,m])
  if not fine:
   F.extend(cap_faces+len(P))
   P.extend(cp);U.extend(np.zeros((len(cp),2)));weights.extend(bind(len(cp),'head'))
  q=np.array(P);f=np.array(F)
  yield 'filaments' if fine else 'hair',q,f,np.array(U),np.array(weights),norms(q,f),[]
def bake(detailed):
 data=bytearray()
 def write(a):
  start=len(data);data.extend(a)
  while len(data)%4:data.append(0)
  return [start,len(a)]
 def buf(a):return write(a.astype('<f4').tobytes())
 objlist=[]
 for name,p,f,uv,w,n,targets in parts(detailed):
  assert len(p)<65536 and np.isfinite(p).all()
  ids=np.argsort(-w,axis=1)[:,:4]
  values=np.take_along_axis(w,ids,axis=1)
  assert np.all(values.sum(1)>0),name
  values/=values.sum(1,keepdims=True)
  objlist.append(dict(name=name,count=len(p),positions=buf(p),normals=buf(n),uv=buf(uv),
    indices=write(tri(f).astype('<u2').tobytes()),bones=write(ids.astype('<u2').tobytes()),weights=buf(values),
    targets=[buf(p+d) for d in targets],texture=write(textures.get(name,b''))))
  print(name,len(p),len(f)*2)
 manifest=dict(names=bones,parents=parents,pivots=[j[k].tolist() for k in bones],parts=objlist)
 header=json.dumps(manifest,separators=(',',':')).encode()
 header+=b' '*(-len(header)%4)
 file=root.parent/'Sources'/('FridayStudio.bin' if detailed else 'FridayMobile.bin')
 file.write_bytes(struct.pack('<4sI',b'FRY1',len(header))+header+data)
 print(file.name,len(bones),'bones',file.stat().st_size)
for detailed in [False,True]:bake(detailed)

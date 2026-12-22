"""usda with the ways a USD file says things: shared and unshared points, no normals, authored normals, constants, separate maps, packed maps."""
import math,struct,zlib,subprocess,os
def png(p,f,n=16):
    raw=b''.join(b'\0'+b''.join(bytes(f(x,y)) for x in range(n)) for y in range(n)); c=lambda t,d:struct.pack('>I',len(d))+t+d+struct.pack('>I',zlib.crc32(t+d))
    open(p,'wb').write(b'\x89PNG\r\n\x1a\n'+c(b'IHDR',struct.pack('>IIBBBBB',n,n,8,2,0,0,0))+c(b'IDAT',zlib.compress(raw))+c(b'IEND',b''))
png('base.png',lambda x,y:(200,40,20) if (x//4+y//4)%2 else (230,220,200)); png('rough.png',lambda x,y:(60,)*3); png('metal.png',lambda x,y:(255,)*3 if x<8 else (0,)*3)
png('orm.png',lambda x,y:(255,90,200)); png('normal.png',lambda x,y:(128,128,255)); png('glow.png',lambda x,y:(0,30,90))
def ball(cx,seg=24,rings=12,r=.4,shared=True):
    P=[];F=[];N=[];T=[]
    g=lambda i,j:(r*math.sin(math.pi*i/rings)*math.cos(2*math.pi*j/seg),r*math.cos(math.pi*i/rings),r*math.sin(math.pi*i/rings)*math.sin(2*math.pi*j/seg))
    for i in range(rings):
        for j in range(seg):
            q=[(i,j),(i,j+1),(i+1,j+1),(i+1,j)]
            if i==0: q=[(0,j),(1,j+1),(1,j)]
            if i==rings-1: q=[(i,j),(i,j+1),(rings,j)]
            for a,b in q: N.append(tuple(v/r for v in g(a,b))); T.append((b/seg,1-a/rings)); F.append((a,b%seg) if 0<a<rings else (a,0))
            yield_=len(q); P.append(yield_)
    if shared: k=sorted(set(F)); ix={x:i for i,x in enumerate(k)}; pts=[g(*x) for x in k]; idx=[ix[x] for x in F]
    else: pts=[g(*x) for x in F]; idx=list(range(len(F)))
    return pts,P,idx,N,T
v=lambda L:'['+', '.join('('+', '.join(f'{x:.5f}' for x in t)+')' for t in L)+']'
def mesh(name,x,mat,shared=True,normals=False,scheme='none'):
    p,c,i,n,t=ball(x,shared=shared)
    return f'''def Mesh "{name}" (prepend apiSchemas=["MaterialBindingAPI"]) {{ uniform token subdivisionScheme="{scheme}"
 int[] faceVertexCounts={c}\n int[] faceVertexIndices={i}\n point3f[] points={v(p)}
 texCoord2f[] primvars:st={v(t)} (interpolation="faceVarying")
 {f'normal3f[] normals={v(n)} (interpolation="faceVarying")' if normals else ''}
 rel material:binding=</Root/Mats/{mat}>
 double3 xformOp:translate=({x},0,0)\n uniform token[] xformOpOrder=["xformOp:translate"]\n }}\n'''
def tex(m,f,cs='raw',o=('rgb',)):
    ty={'rgb':'float3'}
    extra=' float4 inputs:scale=(2,2,2,1)\n float4 inputs:bias=(-1,-1,-1,0)\n' if f=='normal' else ''
    return f'''def Shader "{f}" {{ uniform token info:id="UsdUVTexture"\n asset inputs:file=@{f}.png@\n token inputs:sourceColorSpace="{cs}"\n token inputs:wrapS="repeat"\n token inputs:wrapT="repeat"\n float2 inputs:st.connect=</Root/Mats/{m}/st.outputs:result>\n{extra}'''+'\n'.join(f' {ty.get(k,"float")} outputs:{k}' for k in o)+'\n }\n'
def mat(m,inputs,shaders=''):
    st='def Shader "st" { uniform token info:id="UsdPrimvarReader_float2"\n string inputs:varname="st"\n float2 outputs:result\n }\n' if shaders else ''
    return f'''def Material "{m}" {{ token outputs:surface.connect=</Root/Mats/{m}/pbr.outputs:surface>\n def Shader "pbr" {{ uniform token info:id="UsdPreviewSurface"\n{inputs}\n token outputs:surface\n }}\n{st}{shaders}\n }}\n'''
c=lambda m,t,o:f'.connect=</Root/Mats/{m}/{t}.outputs:{o}>'
M=mat('Chrome','color3f inputs:diffuseColor=(0.9,0.6,0.2)\nfloat inputs:metallic=1\nfloat inputs:roughness=0.2')
M+=mat('Maps','\n'.join(['color3f inputs:diffuseColor'+c('Maps','base','rgb'),'float inputs:metallic'+c('Maps','metal','r'),'float inputs:roughness'+c('Maps','rough','r'),'normal3f inputs:normal'+c('Maps','normal','rgb'),'color3f inputs:emissiveColor'+c('Maps','glow','rgb')]),tex('Maps','base','sRGB')+tex('Maps','metal',o=('r',))+tex('Maps','rough',o=('r',))+tex('Maps','normal')+tex('Maps','glow','sRGB'))
M+=mat('Packed','\n'.join(['color3f inputs:diffuseColor'+c('Packed','base','rgb'),'float inputs:metallic'+c('Packed','orm','b'),'float inputs:roughness'+c('Packed','orm','g'),'float inputs:occlusion'+c('Packed','orm','r')]),tex('Packed','base','sRGB')+tex('Packed','orm',o=('r','g','b')))
M+=mat('Glass','color3f inputs:diffuseColor=(0.2,0.5,0.8)\nfloat inputs:opacity=0.4\nfloat inputs:roughness=0.1')
open('spheres.usda','w').write('#usda 1.0\n( defaultPrim="Root"\n upAxis="Y"\n metersPerUnit=1 )\ndef Xform "Root" {\n def Scope "Mats" {\n'+M+'}\n'+mesh('Shared',-2,'Chrome')+mesh('Split',-1,'Chrome',shared=False)+mesh('Authored',0,'Maps',shared=False,normals=True)+mesh('Orm',1,'Packed',scheme='catmullClark')+mesh('See',2,'Glass')+'}\n')
if os.path.exists('spheres.usdz'): os.remove('spheres.usdz')
subprocess.run(['usdzip','spheres.usdz','spheres.usda','base.png','metal.png','rough.png','normal.png','glow.png','orm.png'],check=True)

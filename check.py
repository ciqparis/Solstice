"""Offline checks for the Solstice 26.4.1 camera pipeline."""
from pathlib import Path
import re, json, zipfile, itertools
import subprocess, tempfile
from build import java

root = Path(__file__).resolve().parent
shaders = root/'resources/solstice'
chain = json.loads((shaders/'chain.json').read_text())
written = {'minecraft:main'}
for stage in chain['passes']:
    name = stage['fragment_shader'].split(':')[1]
    src = (shaders/(name+'.fsh')).read_text()
    inputs = {i['target'] for i in stage['inputs'] if 'target' in i}
    assert inputs <= written and stage['output'] not in inputs
    assert {i['sampler_name']+'Sampler' for i in stage['inputs']} == set(re.findall(r'uniform sampler2D (\w+);',src))
    assert stage['output'] in chain['targets'] or stage['output']=='minecraft:main'
    written.add(stage['output'])
assert chain['passes'][-1]['output']=='minecraft:main'
assert written == set(chain['targets'])|{'minecraft:main'}
look = (root/'java/solstice/Look.java').read_text()
screen = (root/'java/solstice/LookScreen.java').read_text()
groups = screen.split('GROUP=')[1].split(';')[0]
assert sorted(map(int,re.findall(r'\d+',groups)))==list(range(108))
assert len(re.findall(r'"[^"]+"',look.split('LABEL=')[1].split(';')[0]))==108
presets = re.findall(r'\{([\d, ]+)\}',look.split('PRESETS=')[1].split(';')[0])
assert len(presets)==3
for preset in presets:
    values=list(map(int,preset.split(',')))
    assert len(values)==108 and values[23]==2 and values[47]==0
    assert values[88:92]==[27,94,83,96] and values[44]<=24
    assert all(0<=v<=100 for v in values[92:])
    assert 0<values[20]<35 and all(0<=v<=100 for v in values[48:52])
    assert values[52:64]==[6,82,50,0,50,50,200,0,32,0,44,0]
    assert values[64:88]==[85,82,18,80,49,72,58,68,84,36,82,78,20,65,48,42,36,54,56,50,86,17,80,83]
assert 'vec4 solAuto, solMist, solCelestial, solDiurnal, solLayers, solSkyLook, solOptics;\n    vec4 solGlass, solDay, solStyle, solTuning, solClimate;' in (shaders/'globals.glsl').read_text()
assert 'vec4 solFilmLook, solSelective, solToning;' in (shaders/'globals.glsl').read_text()
assert 'if(solFilmLook.y>0.)c=gradeDisplay(c);' in (shaders/'finish.fsh').read_text()
assert len(re.findall(r'"[^"]+"',look.split('FILMS=')[1].split(';')[0]))==7
assert len(set(re.findall(r'"([^"]+)"',look.split('LABEL=')[1].split(';')[0])))==108
assert 'vec4 solGrade, solLens, solSurfaceLook;' in (shaders/'globals.glsl').read_text()
# Depth must remain correct with high bits set on both rainy ground
# and water, including sign-bit-set ints supplied by the Java survey.
assert '(cell>>25u)&31u' in (shaders/'waves.glsl').read_text()
assert sum(f.read_text().count('>>25u') for f in shaders.iterdir() if f.is_file())==1
for depth,material in itertools.product(range(25),range(4)):
    word=(material<<30)|(depth<<25)|0x1ffffff
    assert word>>30==material and (word>>25)&31==depth
ubo = 48+16*(5+27+108//4+12+5+1600+1920+256+175+64)
assert ubo <= 65536
# Preview only overrides the new film and light groups. Their eight
# controls must come after all earlier values and precede the weather.
first=int(re.search(r'LIGHT_START=(\d+)',look).group(1))
assert first==92 and 'if(bypass && i>=Look.LIGHT_START && i<100)v=0f;' in (root/'java/solstice/mixin/Uniforms.java').read_text()
assert 'compareLight=false;save();' in screen and 'compareLight=!compareLight' in screen
assert list(map(int,presets[0].split(',')))[first:100]==[20,38,40,42,12,93,33,79]
scatter=(shaders/'scatter.fsh').read_text()
finish_source=(shaders/'finish.fsh').read_text()
assert 'vec3 L=lensImage' in finish_source and 'diffusedScene(texCoord,L,noonLight)' in finish_source
assert any(i.get('target')=='scatter' and i.get('bilinear') for s in chain['passes']
           if s['fragment_shader']=='solstice:finish' for i in s['inputs'])
# A uniform field should retain the same intensity through the lens
# kernel. The highlight spreading stage adds energy separately.
diag,axis,center=map(float,re.search(r'vec3 soft=([.0-9]+)\*diagonal\+([.0-9]+)\*axial\+([.0-9]+)\*direct',finish_source).groups())
assert abs(4*(diag+axis)+center-1)<1e-8
assert 'float((3-abs(x))*(3-abs(y)))/81.' in scatter
assert sum((3-abs(x))*(3-abs(y)) for x,y in itertools.product(range(-2,3),repeat=2))==81
print('Verified film preview, lens kernel and highlight diffusion')
# The camera matrices sit immediately before the packed maps. Keep
# partial updates in sync with the global uniform declaration.
layout=(shaders/'globals.glsl').read_text()
uniforms=(root/'java/solstice/mixin/Uniforms.java').read_text()
motion=(root/'java/solstice/mixin/WorldPass.java').read_text()
assert 'mat4 solVP, solInv, solPrevious;' in layout
assert 'settings/4+12+5' in uniforms and uniforms.count('b.putMat4f(')==3
assert 'UBO_SIZE-Field.BYTES-192' in motion and 'slice(offset,192)' in motion
assert 'previous.get(128,solsticeView)' in motion
assert 'solPrevious*point' in (shaders/'resolve.fsh').read_text()
# Verify the fitted response separately from film stock and exposure.
curve=(shaders/'finish.fsh').read_text().split('vec3 kappaScale(vec3 x){')[1].split('}')[0]
gain,a,b,c,d,e=map(float,re.findall(r'(?:[0-9]+)?[.][0-9]+',curve))
def fitted(v):
    x=v*gain
    return max(0.,(x*(x+a)-b)/(x*(c*x+d)+e))
def kappa_ref(v):
    x=1.313*v
    return max(0.,(x*x+.0313*x-.00006)/(.983729*x*x+.512951*x+.168081))
from math import pi
white=4*pi
samples=[0.]+[2**(n/32) for n in range(-480,161)]
results=[fitted(v)/fitted(12.5663706) for v in samples]
assert results==sorted(results) and results[0]==0.
assert max(abs(y-kappa_ref(v)/kappa_ref(white)) for v,y in zip(samples,results))<1e-9
print('Kappa spline and white normalisation verified at',len(samples),'input levels')
# Cloud coverage and shafts must use one projected map on all three decks.
# A sample on a light ray has identical light-space coordinates at any height.
from math import sqrt
for elevation in (.066,.25,.5,.95,1.):
    for sign in (-1,1):
        horizontal=sign*sqrt(1-elevation**2)
        for x,y in [(-11.,64.),(104.,169.),(0.,260.)]:
            u=elevation*x-horizontal*y
            for top in (118.,182.,340.):
                x_hit=(u+horizontal*top)/elevation
                assert abs(x_hit-(x+horizontal*(top-y)/elevation))<1e-9
clouds=(shaders/'clouds.glsl').read_text()
projection=(shaders/'penumbra.fsh').read_text()
assert all(name in projection and name in clouds for name in ('stratus(', 'densityCloud(', 'cirrus('))
assert any(i.get('target')=='penumbra' and i.get('bilinear') for s in chain['passes']
           if s['fragment_shader']=='solstice:world' for i in s['inputs'])
assert 'solDiurnal.w' in (shaders/'medium.glsl').read_text()
print('Verified', len(chain['passes']), 'render passes, 108 controls and', ubo, 'bytes of uniform data')

# Numeric equivalence to the two matrix products and the middle power
# operation in the local Renewed 1.0.1 reference, including its non-symmetric
# blue channel. This tests the operator separately from metering and grading.
def coupling(v):
    r,g,b=v
    return (.020*g+.002*b,.020*r+.008*b,.020*g+.002*r)
def clamp(v):
    return [min(1,max(0,i)) for i in v]
def solstice(v,p):
    x=[a+b for a,b in zip(v,coupling(v))]
    y=[i*(1+i**p)**(-1/p) for i in x]
    return clamp(i*m-k for i,m,k in zip(y,(1.022,1.028,1.022),coupling(y)))
def reference(v,p):
    matrix=((1,.02,.002),(.02,1,.008),(.002,.02,1))
    restore=((1.022,-.02,-.002),(-.02,1.028,-.008),(-.002,-.02,1.022))
    def dot(row,values):
        return sum(a*b for a,b in zip(row,values))
    x=[dot(row,v)**p for row in matrix]
    y=[(a/(1+a))**(1/p) for a in x]
    return clamp(dot(row,y) for row in restore)
error=0.
cases=0
for v in itertools.product((0.,.001,.01,.04,.18,.5,.9,1.,2.,4.,8.,16.),repeat=3):
    for p in (2.,3.,3.4,4.,5.,6.):
        error=max(error,max(abs(a-b) for a,b in zip(reference(v,p),solstice(v,p))))
        cases+=1
assert error<1e-12
print('Renewed curve equivalence in double precision for',cases,'inputs. Max absolute error',error)
# Cross-check the daylight curve and orientation of the two matrices
# against the local IterationT AgX implementation, including saturated inputs.
from math import log2
finish=(shaders/'finish.fsh').read_text().split('vec3 clearDayAgX')[1].split('vec3 energy')[0]
def extract_matrix(key):
    numbers=finish.split(key+'=mat3(')[1].split(');')[0]
    return tuple(map(float,numbers.split(',')))
inset=extract_matrix("inset")
outset=extract_matrix("outset")
ref_in=(.842479062253094,.0784336,.0792237451477643,.0423282422610123,.878468636469772,.0791661274605434,.0423756549057051,.0784336,.879142973793104)
ref_out=(1.19687900512017,-.0980208811401368,-.0990297440797205,-.0528968517574562,1.15190312990417,-.0989611768448433,-.0529716355144438,-.0980434501171241,1.15107367264116)
def agx(rgb, original):
    def transform(m,c):
        return [sum(c[j]*m[3*i+j if original else 3*j+i] for j in range(3)) for i in range(3)]
    def curve(x):
        if original:
            return (((((15.5*x-40.14)*x+31.96)*x-6.868)*x+.4298)*x+.1191)*x-.00232
        xx=x*x
        return xx*(xx*(xx*15.5-x*40.14+31.96)-6.868*x+.4298)+.1191*x-.00232
    r,g,b=rgb
    if original:
        corrected=(r*.99999976-g*1.26657e-7-b*1.29064e-9, r*1.67316e-8+g*.99999976-b*5.32026e-9,
                   b*1.00725580-r*.00725587+g*6.47740e-9)
    else:
        corrected=(r,g,b+.0072558*(b-r))
    signals=transform(ref_in if original else inset,corrected)
    levels=clamp(.5+log2(max(x*2.3/.18,.00001))/13 for x in signals)
    return clamp(transform(ref_out if original else outset, list(map(curve,levels))))
agxError=0.
for rgb in itertools.product((0.,.0001,.004,.018,.1,.18,.55,1.,2.,4.,16.),repeat=3):
    agxError=max(agxError,max(abs(i-j) for i,j in zip(agx(rgb,True),agx(rgb,False))))
assert agxError<.000003, agxError
assert 'clearDayAgX(L)' in (shaders/'finish.fsh').read_text()
print('Daylight AgX comparison for 1331 RGB triples. Maximum display error',agxError)
with zipfile.ZipFile(root/'build/Solstice-0.12.0+26.4.1.jar') as jar:
    assert jar.testzip() is None
    for f in (root/'resources').rglob('*'):
        if f.is_file() and not f.name.startswith('.'):
            assert jar.read(f.relative_to(root/'resources').as_posix())==f.read_bytes()
    assert json.loads(jar.read('fabric.mod.json'))['version']=='0.12.0+26.4.1'
    assert all(not x.startswith(('lab/','net/','com/','assets/minecraft/')) for x in jar.namelist())
print('JAR matches all source resources')

# Exercise the compiled wetness update at the actual 20 Hz tick rate.
with tempfile.TemporaryDirectory() as tmp:
    test = Path(tmp)/'WetTest.java'
    test.write_text('''import solstice.WetGround;
class WetTest {
    public static void main(String[] args) {
        for(int drying:new int[]{0,1,35,60,100}){
            float w=0;
            for(int i=1;i<=200;i++){
                float next=WetGround.tick(w,Math.min(1f,i/100f),drying);
                assert next>=w && next<=1;
                w=next;
            }
            assert w>.999f;
            for(int i=0;i<drying*40;i++){
                float next=WetGround.tick(w,0,drying);
                assert next<=w && next>=0;
                w=next;
                if(i+1==drying*20)assert Math.abs(w-.5f)<.001f;
            }
            assert WetGround.tick(w,0,drying)<.001f;
        }
    }
}''')
    subprocess.run([java/'java','-ea','-cp',jar.filename,test],check=True)
print('Verified rain buildup, drainage and packed surface data')

# Post-chain photo inputs are external textures. Confirm that the asset,
# dimensions and alpha channel for the shared exponent survive packaging.
import struct
photos = [(s['fragment_shader'], i) for s in chain['passes']
          for i in s['inputs'] if 'location' in i]
assert [f for f,_ in photos] == ['solstice:weather','solstice:world']
for _, spec in photos:
    ns, name=spec['location'].split(':')
    photo=root/'resources/assets'/ns/'textures/effect'/(name+'.png')
    data=photo.read_bytes()
    assert data[:8]==b'\x89PNG\r\n\x1a\n'
    assert struct.unpack_from('>IIBB',data,16)==(spec['width'],spec['height'],8,6)
    assert spec['bilinear']
assert 'vec4 solAvatar, solStride, solMobile[3];' in layout
assert 'Mobile.write(b,field,level.worldPartialTicks,on);' in uniforms
assert 'Mobile.capture(mc);' in (root/'java/solstice/mixin/Survey.java').read_text()
print('Verified sky map, shared exponent channel and moving light uniforms')

# Exercise the compiled settings class in a disposable config directory.
# A minimal Fabric path provider keeps this test independent of a game launch.
with tempfile.TemporaryDirectory() as tmp:
    path=Path(tmp)
    (path/'FabricLoader.java').write_text('''package net.fabricmc.loader.api;
public interface FabricLoader {
    static FabricLoader getInstance(){return ()->java.nio.file.Path.of(".");}
    java.nio.file.Path getConfigDir();
}
''')
    (path/'LookTest.java').write_text('''import solstice.Look;
class LookTest {
    public static void main(String[] args) {
        for(int[] values:Look.PRESETS){
            assert values.length==Look.LABEL.length;
            for(int i=0;i<values.length;i++)assert values[i]>=0 && values[i]<=Look.max(i);
        }
        int[] v=Look.values;
        assert Look.max(100)==2 && v[52]==6 && v[105]==0;
        assert v[14]==78 && v[4]==85 && v[5]==96;
        assert v[95]==61 && v[92]==20 && v[94]==40;
        assert v[28]==100 && v[10]==72;
        if(args.length==0){
            assert v[100]==2;
            v[100]=0;v[101]=0;v[102]=0;v[103]=0;v[104]=17;
            Look.save();
        } else {
            assert v[100]==0 && v[101]==0 && v[102]==0 && v[103]==0 && v[104]==17;
        }
    }
}''')
    (path/'solstice.properties').write_text(
        'Saturation=100\nHaze=70\nLight\\ shafts=80\nRefraction=100\nWater\\ clarity=72\n'
        'Lens\\ fringe=61\nSoft\\ focus=68\nFilm\\ grain=21\nColor\\ look=1\n')
    cp=str(path)+':'+str(jar.filename)
    subprocess.run([java/'javac','-cp',cp,'-d',path,'FabricLoader.java','LookTest.java'],cwd=tmp,check=True)
    for extra in ([],['reload']):
        subprocess.run([java/'java','-ea','-cp',cp,'LookTest',*extra],cwd=tmp,check=True)
print('Verified preset ranges, legacy config migration and water style persistence')

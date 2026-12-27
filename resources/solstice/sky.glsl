float sat(float v){return clamp(v,0.0,1.0);}
// Half a step of an 8-bit target, in a pattern that filtering blends away.
// Dark skies would otherwise break into faint coloured bands.
float dither8(){
    return (fract(52.9829189*fract(dot(gl_FragCoord.xy,vec2(.06711056,.00583715))))-.5)/255.;
}
float solHash(vec2 p){
    vec3 q=fract(p.xyx*vec3(.1031,.103,.0973));
    q+=dot(q,q.yzx+33.33);
    return fract((q.x+q.y)*q.z);
}
float noise2(vec2 p){
    vec2 i=floor(p),u=fract(p);u=u*u*(3.-2.*u);
    return mix(mix(solHash(i),solHash(i+vec2(1,0)),u.x),
        mix(solHash(i+vec2(0,1)),solHash(i+vec2(1)),u.x),u.y);
}
float cloudField(vec2 p,int n){
    float h=0.,a=.53;
    for(int i=0;i<7;i++){
        if(i>=n)break;
        h+=noise2(p)*a;
        p=mat2(1.67,1.23,-1.23,1.67)*p+vec2(9.3,1.4);
        a*=.502;
    }
    return h;
}
vec3 sunDir(){return vec3(solSun.xy,0.);}
float daylight(){return smoothstep(-.23,.19,solSun.y);}
// All passes use the same smooth time and weather responses.
// Noon to late afternoon. Suppress the clear-weather treatment during
// rain and yield to the existing rose dusk and moonlight responses.
float clearSunlight(){
    return smoothstep(.16,.62,solSun.y)*solSun.z*solSun.z;
}
float openDay(){
    return clearSunlight()*smoothstep(.05,.70,solClimate.y)*(1.-solOrigin.z);
}
float storm(){return sat(solClimate.x);}
float rainfall(){return sat(1.-solSun.z);}
float lowSun(){
    return smoothstep(-.215,.025,solSun.y)*(1.-smoothstep(.055,.48,solSun.y));
}
float nightSky(){return 1.-smoothstep(-.285,-.050,solSun.y);}
// The hour of long shadows on both sides of the day. Peaks with the sun
// about fifteen degrees up and hands over to the rose dusk below that.
// The afterglow has to be in place before the last dusk colour is gone.
float skyGlow(){
    // Dawn has no rose phase to lean on, so the night glow stays longer.
    float evening=smoothstep(-.2,.2,-solSun.x);
    return 1.-smoothstep(mix(-.150,-.212,evening),mix(-.005,-.050,evening),solSun.y);
}
float goldenHour(){
    return smoothstep(-.035,.13,solSun.y)*(1.-smoothstep(.29,.60,solSun.y))*solSun.z*solSun.z;
}
// Twilight colour drains faster than it builds, leaving a blue hour.
float dusk(){return exp(-abs(solSun.y+.005)*(solSun.y<-.005?8.:5.2));}
float blueHour(){return smoothstep(-.42,-.15,solSun.y)*(1.-smoothstep(-.10,.03,solSun.y));}
float roseDusk(){
    return solOptics.w*solSun.z*smoothstep(.43,.88,-solSun.x)
        *smoothstep(-.215,-.035,solSun.y)*(1.-smoothstep(.050,.215,solSun.y));
}
vec3 sunsetCloud(vec3 light,float edge){
    float facing=smoothstep(.18,.95,edge);
    // Mauve bases, salmon bodies and an apricot edge on the lit side.
    vec3 dyed=mix(vec3(.485,.305,.290),vec3(.850,.468,.278),facing);
    dyed=mix(dyed,vec3(1.08,.690,.345),smoothstep(.70,1.25,edge));
    return mix(light,dyed*(.92+.135*edge),roseDusk()*.97);
}
vec3 beam(){return mix(vec3(1.,.443,.157),vec3(1.,.955,.84),smoothstep(-.06,.54,solSun.y));}
vec3 sunCloud(){return mix(vec3(1.,.50,.21),mix(vec3(1.,.905,.750),vec3(1.,.965,.905),smoothstep(.36,.66,solSun.y)),smoothstep(-.03,.52,solSun.y));}
vec3 zenithColor(float day,float low,float clear){
    vec3 z=mix(vec3(.031,.035,.045),vec3(.118,.262,.478),day);
    z=mix(z,vec3(.15,.165,.41),.62*low);
    z=mix(z,vec3(.300,.378,.520),roseDusk());
    return mix(vec3(.31,.365,.44)*(.12+.88*day),z,clear);
}
vec3 horizon(vec3 d){
    float face=sat(dot(d,sunDir())*.5+.5);
    face*=face;
    float day=daylight(),low=dusk(),clear=solSun.z;
    vec3 lowDay=mix(vec3(.418,.548,.690),vec3(.655,.725,.780),face*face);
    // Cream air around a low sun, falling back to blue behind the viewer.
    lowDay=mix(lowDay,mix(vec3(.520,.560,.610),vec3(.985,.845,.590),smoothstep(.08,.92,face)),goldenHour()*.84);
    vec3 c=mix(vec3(.081,.088,.10),lowDay,day);
    vec3 dk=mix(vec3(.40,.33,.54),vec3(.72,.39,.45),smoothstep(0.,.45,face));
    dk=mix(dk,vec3(1.,.60,.29),smoothstep(.30,.88,face));
    c=mix(c,dk,low*clear);
    c=mix(c,mix(vec3(.510,.392,.420),vec3(.835,.545,.350),face),roseDusk());
    return mix(vec3(.40,.465,.56)*(.12+.88*day),c,clear);
}
// Clear-air scattering for a sunlit sky, in closed form. Optical depths are
// for 680, 550 and 440 nm. Longer paths near the horizon saturate to white,
// short ones overhead stay deep blue, and a low sun loses its blue first.
vec3 clearAir(vec3 d){
    const vec3 rayleigh=vec3(.046,.108,.262),ozone=vec3(.016,.034,.002);
    float mist=.024+.030*solAir.x*solMist.z;
    float up=max(d.y,0.),sy=max(solSun.y,.0);
    float view=1./(up+.028*exp(-10.*up)),sun=1./(sy+.030*exp(-10.*sy));
    float mu=dot(d,sunDir());
    vec3 depth=rayleigh+mist+ozone;
    vec3 fromSun=exp(-(depth)*sun*.62);
    float g=.76,mie=(1.-g*g)/pow(1.+g*g-2.*g*mu,1.5)*.080;
    vec3 single=(rayleigh*.0597*(1.+mu*mu)+mist*mie)/depth*(1.-exp(-depth*view));
    // Light scattered more than once fills in the side away from the sun.
    vec3 again=rayleigh*(.036+.020*sy)*(1.-exp(-depth*view*.52))/depth;
    vec3 L=(single+again)*fromSun*9.2;
    return sqrt(L/(1.+.42*max(L.r,max(L.g,L.b))));
}
const vec3 NIGHT_A=vec3(0.0100,0.0100,0.2317);
const vec3 NIGHT_B=vec3(0.7769,1.2000,0.9470);
const vec3 NIGHT_C=vec3(0.5717,0.0659,-0.2000);
const float NIGHT_b=3.346;
const float NIGHT_c=8.000;
float clearAirWeight(){return smoothstep(.035,.27,solSun.y)*solSun.z*solSun.z;}
// Stars sit on the sphere itself, one candidate per lattice cell. Their
// footprint follows the output resolution, so they stay round and steady.
vec3 starLayer(vec3 d,float scale,float seed,float density,float gain){
    vec3 p=d*scale,i=floor(p);
    float h=solHash(i.xz*vec2(3.1,1.7)+i.y*17.3+seed);
    if(h>density)return vec3(0.);
    vec3 o=vec3(solHash(i.xy+seed+3.),solHash(i.yz*1.3+seed+7.),solHash(i.zx*1.7+seed+11.));
    vec3 star=normalize(i+.2+.6*o);
    // Discard candidates that fall into a neighbouring cell.
    vec3 inside=abs(star*scale-i-.5);
    if(max(inside.x,max(inside.y,inside.z))>.40)return vec3(0.);
    float rank=h/density;
    float magnitude=mix(.16,1.,pow(1.-rank,5.));
    vec3 off=d-star;
    float size=max(.00082,.98/max(480.,ScreenSize.y))*(.80+.62*magnitude);
    float point=exp(-dot(off,off)/(size*size));
    // Air turbulence is stronger towards the horizon.
    float flicker=1.-(.10+.34*exp(-6.*d.y))*(.5+.5*sin(solClock.x*(2.1+6.4*o.x)+61.*o.y));
    // Ember, cream and blue-white giants.
    vec3 tint=mix(vec3(1.,.66,.42),vec3(1.,.93,.84),smoothstep(.0,.42,o.z));
    tint=mix(tint,vec3(.70,.82,1.),smoothstep(.55,1.,o.z));
    return tint*point*magnitude*flicker*gain;
}
vec3 starField(vec3 d){
    float amount=solSkyLook.y;
    if(amount<.002)return vec3(0.);
    float many=.35+3.8*amount;
    vec3 sum=starLayer(d,38.,0.,.030*many,1.10);
    sum+=starLayer(d,71.,7.,.034*many,.78);
    sum+=starLayer(d,118.,31.,.040*many,.52);
    // The band of the galaxy resolves into many faint points.
    float band=exp(-abs(dot(d,normalize(vec3(.46,.52,-.72))))*5.2);
    sum+=starLayer(d,176.,53.,.150*many*band*band,.34);
    return sum;
}
float starsVisible(vec3 d){
    float moon=1.-.80*smoothstep(.925,.9995,-dot(d,sunDir()));
    return smoothstep(-.02,-.17,solSun.y)*(1.-.92*roseDusk())*smoothstep(.02,.26,d.y)*solSun.z*moon;
}
// A brief meteor every half minute or so, on a new path each time.
vec3 meteor(vec3 d){
    float beat=solClock.x/27.,id=floor(beat),age=fract(beat)*27.;
    if(age>.95 || solHash(vec2(id,4.7))<.45)return vec3(0.);
    float turn=6.2832*solHash(vec2(id,1.3));
    vec3 from=normalize(vec3(cos(turn),.62+.5*solHash(vec2(id,8.1)),sin(turn)));
    vec3 course=normalize(cross(from,vec3(solHash(vec2(id,2.2))-.5,.55,solHash(vec2(id,6.4))-.5)));
    vec3 head=normalize(from+course*age*.42);
    float along=dot(d-head,-course),side=length(d-head+course*along);
    float tail=smoothstep(.0,.004,along)*exp(-along*19.);
    float width=max(.0011,1.2/max(480.,ScreenSize.y));
    return vec3(.86,.94,1.)*tail*exp(-side*side/(width*width))*sin(3.1416*age/.95)*1.3;
}
vec3 solMilkyWay(vec3 d){
    vec3 axis=normalize(vec3(.46,.52,-.72));
    float band=exp(-abs(dot(d,axis))*6.6);
    vec2 bp=d.xz/(abs(d.y)+.46);
    float dust=noise2(bp*vec2(2.9,4.1)+4.7)*noise2(bp*vec2(6.3,7.9)+1.3);
    return vec3(.368,.39,.455)*band*(.14+.43*dust)*(.35+.65*exp(-abs(d.y)*1.3));
}
vec3 solMoon(vec3 d,float night,float clear){
    vec3 md=normalize(-sunDir()+vec3(0.,1e-4,0.));
    float m=max(dot(d,md),0.);
    float vis=night*clear*smoothstep(.0,.06,md.y);
    float disc=smoothstep(.99958,.99971,m);
    vec2 coords=vec2(d.z,dot(d,vec3(-md.y,md.x,0.)))*33.;
    float maria=.59+.29*noise2(coords*3.1)+.12*noise2(coords*13.9);
    maria*=.66+.34*sqrt(smoothstep(.99961,.99998,m));
    float halo=.26*pow(m,140.)+.11*pow(m,18.);
    return (vec3(.93,.985,1.04)*disc*maria*1.15+vec3(.295,.302,.325)*halo)*vis;
}
// CLOUDS
// Colour of a distant cloud from its relief alone (0 shaded, 1 sunlit).
// Uses the same sun, dusk and night palette as the volumetric deck.
vec3 farCloudLight(float relief,float mu){
    float day=daylight(),clear=solSun.z,gold=goldenHour();
    vec3 shade=mix(vec3(.058,.066,.082),vec3(.470,.535,.622),day);
    shade=mix(shade,vec3(.44,.365,.50),dusk()*clear*.60);
    vec3 lit=mix(vec3(.105,.118,.142),sunCloud()*vec3(.930,.945,.965),smoothstep(-.10,.10,solSun.y));
    lit=mix(lit,vec3(1.,.835,.600),.62*gold);
    float rim=pow(sat(mu),18.)*(1.-relief)*.34+.10*pow(sat(mu),5.);
    vec3 c=mix(shade,lit,relief)+sunCloud()*rim*day*clear;
    return sunsetCloud(c,.10+1.02*relief);
}
#ifdef SOL_PHOTO_SKY
// Poly Haven Kloofendal 48d Partly Cloudy (Pure Sky), CC0.
// Greg Zaal and Jarod Guest. 1024 x 256 upper hemisphere, zenith first.
// Linear radiance uses 8 stops per channel plus 15 shared exponent stops.
// Only the clouds are taken from the photograph. Their colour is close to
// neutral while the open sky is strongly blue, which gives a clean matte.
// The matte is lit by the game sun, so it works at every hour.
vec3 photoRadiance(vec2 uv){
    vec4 code=textureLod(SkyHDRSampler,uv,0.);
    return exp2(8.*code.rgb+15.*(1.-code.a)-6.);
}
vec4 photoClouds(vec3 ray,float up){
    float weight=smoothstep(.0,.42,solStyle.w)*smoothstep(.0,.22,solAir.z)*solSun.z*solSun.z;
    // Banks belong to the distance. The volumetric decks own the upper sky.
    weight*=smoothstep(.010,.052,up)*(1.-smoothstep(.17,.43,up));
    if(weight<.002)return vec4(0.);
    float phase=cloudTime()*.00046;
    float u=fract(atan(ray.z,ray.x+1.e-7)*.159154943+.595214844+phase);
    float v=clamp(acos(up)*.636619772,.5/256.,255.5/256.);
    // Bend the coarse texels a little so outlines do not look scaled up.
    vec2 grain=vec2(noise2(vec2(u*1330.,v*410.)),noise2(vec2(u*1330.+31.,v*410.+9.)))-.5;
    vec2 at=vec2(u,v)+grain*vec2(1./1024.,1./256.)*.85;
    vec3 L=photoRadiance(at);
    float neutral=L.r/max(L.b,.001);
    float open=mix(.335,.60,exp(-up*11.));
    float cover=smoothstep(open-.02,open+.34,neutral);
    cover*=.62+.38*smoothstep(.16,.62,L.g);
    // Leave parts of the night horizon open for the afterglow.
    float gapsAt=noise2(vec2(cos(u*6.2832),sin(u*6.2832))*1.9+4.3);
    cover*=1.-.85*nightSky()*(1.-smoothstep(.40,.60,gapsAt));
    float sunHole=smoothstep(.03,.12,length((vec2(u,v)-vec2(.595214844,.466796875))*vec2(4.21,1.571)));
    float relief=smoothstep(.24,1.12,L.g+.035*(grain.x+grain.y));
    relief=mix(.80,relief,sunHole);
    // Distant banks sink into the air in front of them.
    vec3 c=farCloudLight(relief,dot(ray,sunDir()));
    c=mix(c,horizon(ray),.62*exp(-up*13.)*sat(.35+solAir.x));
    return vec4(c,cover*weight);
}
#endif
// Primary and secondary bows opposite the sun, while the air is still wet.
vec3 rainbow(vec3 d){
    float wet=sat(solClock.y*1.4)*smoothstep(.25,.85,solSun.z)*(1.-.55*smoothstep(.97,1.,solSun.z));
    float show=wet*smoothstep(.02,.14,solSun.y)*(1.-smoothstep(.55,.70,solSun.y))*smoothstep(-.02,.10,d.y);
    if(show<.004)return vec3(0.);
    float angle=degrees(acos(clamp(-dot(d,sunDir()),-1.,1.)));
    vec3 a=(angle-vec3(42.2,41.5,40.7))/vec3(.62,.56,.60),b=(angle-vec3(50.4,51.5,52.9))/vec3(.9,.9,1.);
    vec3 bow=exp(-a*a)+.32*exp(-b*b);
    bow+=vec3(.055)*(1.-smoothstep(39.,41.5,angle));
    return bow*beam()*show*.36;
}
float deckOpacity=0.;
vec3 atmosphere(vec3 d,bool detail){
    float up=sat(d.y), mu=dot(d,sunDir()), day=daylight(),low=dusk(),clear=solSun.z;
    vec3 c=mix(zenithColor(day,low,clear),horizon(d),exp(-up*3.5));
    float physical=clearAirWeight();
    if(physical>.001)c=mix(c,clearAir(d),physical);
    float lobe=max(mu,0.);
    float direct=clear*smoothstep(-.16,.025,solSun.y);
    direct*=1.-.59*roseDusk();
    c+=beam()*direct*exp(-up*8.)*(.028+.13*pow(lobe,2.))*(1.-.85*physical);
    c+=beam()*direct*((.10*pow(lobe,5.)+.23*pow(lobe,44.))*(1.-.55*physical)+.45*pow(lobe,600.));
    float twilight=smoothstep(-.26,-.02,solSun.y)*(1.-smoothstep(.06,.32,solSun.y));
    c+=mix(vec3(.125,.13,.142),vec3(.28,.42,.74),day)*pow(max(-mu,0.),22.)*(.25+.75*twilight)*(1.-day+.35)*clear*.55;
    float anti=pow(sat(.5-mu*.5),2.);
    float belt=smoothstep(.015,.11,up)*(1.-smoothstep(.15,.42,up));
    c=mix(c,vec3(.74,.46,.54)*(.82+.18*day),low*clear*.30*anti*belt);
    float night=(1.-day)*clear;
    // A broad band of scattered light above the horizon. Keep it
    // behind the cloud deck so the cloud bases can stay in silhouette.
    float airglow=solTuning.x*skyGlow()*clear;
    // Almost black overhead, slate blue half way down, pale steel and then
    // straw just above the land. Brightest where the sun went down.
    float side=.5+.5*dot(normalize(d.xz+1.e-5),vec2(sign(solSun.x),0.));
    float after=blueHour();
    float lift=mix(.80,.90+.20*side,after);
    vec3 canopy=NIGHT_A+(NIGHT_B*exp(-up*NIGHT_b)+NIGHT_C*exp(-up*NIGHT_c))*lift;
    // Hold back the last few degrees so the rim stays straw, not white.
    canopy*=1.-exp(-up*15.)*mix(.60,.40,after)*vec3(.80,.86,1.12);
    // Land and sea below the line of sight do not glow by themselves.
    canopy*=mix(1.,.34,smoothstep(.0,.30,-d.y));
    c=mix(c,canopy+.28*c,airglow);
    c+=solMoon(d,night,clear);
    // Cloud opacity below already masks stars. Keep clear gaps bright.
    // The world pass adds stars to the visible sky at full resolution.
    // Draw them here only for rays that leave the screen.
    float starVis=starsVisible(d);
    if(starVis>.002){
        c+=solMilkyWay(d)*starVis*(1.-.42*airglow);
        if(!detail)c+=starField(d)*starVis;
    }
    c+=rainbow(d);
#ifdef SOL_PHOTO_SKY
    vec4 bank=photoClouds(d,up);
    c=mix(c,bank.rgb,bank.a);
    deckOpacity=bank.a;
#endif
    float cloudOpacity=0.;
    if(solVolume.y>.001 && solAir.z>.001){
        vec4 mass=layeredClouds(d,detail,2450.);
        cloudOpacity=mass.a;
        deckOpacity=max(deckOpacity,mass.a);
        c=c*(1.-mass.a)+mass.rgb+vec3(.048,.051,.056)*mass.a*airglow;
    }else if(solAir.z>.001 && solLayers.y>.001 && up>.013){
        vec2 p=d.xz/(up+.13)*1.67+(vec2(CameraBlockPos.xz)-CameraOffset.xz)*.0042;
        p+=cloudTime()*vec2(.009,.003);
        int n=detail?3+int(4.*solAir.w):3;
        p+=.16*vec2(noise2(p*1.7),noise2(p*1.6+10.));
        float cloud=cloudField(p,n);
        float fine=0.;
        if(detail && solAir.w>.55){
            fine=cloudField(p*8.6+solClock.x*.017,4)-.46;
            cloud+=fine*.145;
        }
        float edge=.715-.41*solAir.z-.19*(1.-clear)-.34*(solLayers.y-.54);
        float a=smoothstep(edge-.055,edge+.116,cloud)*smoothstep(.015,.205,up);
        float light=detail && solAir.w>.2?cloudField(p+vec2(solSun.x*.073,.018),4):cloud;
        float rim=sat(.58+3.7*(cloud-light)-2.4*(cloud-edge));
        vec3 base=mix(vec3(.057,.083,.15),vec3(.50,.58,.72),day);
        base=mix(base,vec3(.29,.29,.50),.72*low*clear);
        vec3 lit=mix(base,mix(vec3(.20,.27,.46),sunCloud(),smoothstep(-.15,.05,solSun.y)),(.50+.45*day)*clear);
        vec3 tint=mix(base,lit,rim)+sunCloud()*direct*pow(lobe,8.)*(.12+.28*rim);
        c=mix(c,sunsetCloud(tint,rim),a*.94);
        if(detail && solAir.w>.42){
            float wisp=cloudField(p*vec2(1.05,4.6)+18.,5);
            c=mix(c,lit,.24*smoothstep(.50,.74,wisp)*smoothstep(.07,.32,up)*(1.-a));
        }
    }
    // Seen from above the inversion, the distant air grades towards
    // the shaded valley floor instead of repeating the horizon colour.
    float highEye=smoothstep(78.,155.,float(CameraBlockPos.y)-CameraOffset.y);
    float under=highEye*smoothstep(.0,.32,-d.y)*sat(solAir.x*1.7);
    if(under>.001){
        vec3 lowLight=horizon(d)*(.39+.20*day);
        c=mix(c,lowLight,under*.85*(1.-cloudOpacity));
    }
    // Compress only the shoulder, preserving colour around the sun.
    vec3 excess=max(c-.69,vec3(0.));
    float shoulder=.255+.62*(solBounce.w>.015?.86:solSkyLook.x)*clear*clear*smoothstep(.22,.62,solSun.y);
    c=min(c,vec3(.69))+shoulder*excess/(excess+shoulder);
    float disc=1.-smoothstep(.00034,.00055,1.-mu);
    vec3 sunTint=mix(vec3(1.48,.74,.34),vec3(1.42,1.20,.82),smoothstep(-.02,.42,solSun.y));
    c+=direct*(1.-cloudOpacity*.995)*disc*sunTint;
    return c*solRain.z*(1.-.24*storm());
}

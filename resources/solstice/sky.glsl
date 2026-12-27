float sat(float v){return clamp(v,0.0,1.0);}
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
float nightSky(){return 1.-smoothstep(-.32,-.035,solSun.y);}
float dusk(){return exp(-abs(solSun.y+.005)*5.2);}
float roseDusk(){
    return solOptics.w*solSun.z*smoothstep(.43,.88,-solSun.x)
        *smoothstep(-.295,-.105,solSun.y)*(1.-smoothstep(.056,.335,solSun.y));
}
vec3 sunsetCloud(vec3 light,float edge){
    float facing=smoothstep(.18,.95,edge);
    vec3 dyed=mix(vec3(.353,.272,.344),vec3(.669,.444,.382),facing);
    return mix(light,dyed*(.92+.135*edge),roseDusk()*.97);
}
vec3 beam(){return mix(vec3(1.,.443,.157),vec3(1.,.955,.84),smoothstep(-.06,.54,solSun.y));}
vec3 sunCloud(){return mix(vec3(1.,.50,.21),vec3(1.,.93,.82),smoothstep(-.03,.52,solSun.y));}
vec3 zenithColor(float day,float low,float clear){
    vec3 z=mix(vec3(.031,.035,.045),vec3(.133,.306,.552),day);
    z=mix(z,vec3(.15,.165,.41),.62*low);
    z=mix(z,vec3(.246,.323,.467),roseDusk());
    return mix(vec3(.31,.365,.44)*(.12+.88*day),z,clear);
}
vec3 horizon(vec3 d){
    float face=sat(dot(d,sunDir())*.5+.5);
    face*=face;
    float day=daylight(),low=dusk(),clear=solSun.z;
    vec3 lowDay=mix(vec3(.475,.615,.79),vec3(.71,.80,.89),face*face);
    vec3 c=mix(vec3(.081,.088,.10),lowDay,day);
    vec3 dk=mix(vec3(.40,.33,.54),vec3(.72,.39,.45),smoothstep(0.,.45,face));
    dk=mix(dk,vec3(1.,.60,.29),smoothstep(.30,.88,face));
    c=mix(c,dk,low*clear);
    c=mix(c,mix(vec3(.447,.379,.461),vec3(.653,.479,.445),face),roseDusk());
    return mix(vec3(.40,.465,.56)*(.12+.88*day),c,clear);
}
// Star field on a 3-D lattice of the view direction, so density is uniform.
vec3 solStarLayer(vec3 d,float scale,float seed,float cut){
    vec3 p=d*scale,i=floor(p),f=fract(p)-.5;
    float h=solHash(i.xz*vec2(3.1,1.7)+i.y*17.3+seed);
    if(h<cut)return vec3(0.);
    vec3 o=vec3(solHash(i.xy+seed+3.),solHash(i.yz*1.3+seed+7.),solHash(i.zx*1.7+seed+11.))-.5;
    float r=length(f-o*.56);
    float tw=.90+.10*sin(solClock.x*(1.6+5.2*h)+h*61.);
    vec3 tint=mix(vec3(.79,.88,1.),vec3(1.,.72,.47),solHash(i.zy*2.3+seed+5.));
    float power=(h-cut)/max(.001,1.-cut);
    float point=exp(-r*r*mix(58.,34.,power*power));
    return tint*tw*point*(.30+power*power*1.16);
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
#ifdef SOL_PHOTO_SKY
// Poly Haven Kloofendal 48d Partly Cloudy (Pure Sky), CC0.
// Greg Zaal and Jarod Guest. 1024 x 256 upper hemisphere, zenith first.
// Linear radiance uses 8 stops per channel plus 15 shared exponent stops.
vec3 environmentDay(vec3 background,vec3 ray,float up){
    float weight=solStyle.w*clearSunlight()*smoothstep(.013,.18,up);
    if(weight<.001)return background;
    // Both direct and reflected views use the same world direction.
    // The high deck drifts slowly relative to the volumetric foreground.
    float phase=cloudTime()*.00046;
    float u=fract(atan(ray.z,ray.x+1.e-7)*.159154943+.595214844+phase);
    float v=clamp(acos(up)*.636619772,.5/256.,255.5/256.);
    vec4 code=textureLod(SkyHDRSampler,vec2(u,v),0.);
    vec3 radiance=exp2(8.*code.rgb+15.*(1.-code.a)-6.);
    // Remove the photographed sun (pixel 609,119), including its flare.
    // The actual solar disk, shadow map and shafts follow Minecraft time.
    vec2 offset=(vec2(u,v)-vec2(.595214844,.466796875))*vec2(4.21,1.57079633);
    // Replace the narrow solar peak with the surrounding sky level.
    // Fading to the clear-sky background would leave a hole in the cloud.
    radiance=mix(vec3(.78,.76,.72),radiance,smoothstep(.021,.110,length(offset)));
    float peak=max(radiance.r,max(radiance.g,radiance.b));
    vec3 exposed=radiance*vec3(.69,.86,1.)/(1.+.87*peak);
    return sqrt(max(vec3(0.),mix(background*background,exposed,weight)));
}
#endif
float deckOpacity=0.;
vec3 atmosphere(vec3 d,bool detail){
    float up=sat(d.y), mu=dot(d,sunDir()), day=daylight(),low=dusk(),clear=solSun.z;
    vec3 c=mix(zenithColor(day,low,clear),horizon(d),exp(-up*3.5));
#ifdef SOL_PHOTO_SKY
    c=environmentDay(c,d,up);
    // Keep an open blue sky behind sunlit clouds.
    c*=1.-clearSunlight()*smoothstep(.06,.43,up)*vec3(.20,.13,.09);
#endif
    float lobe=max(mu,0.);
    float direct=clear*smoothstep(-.16,.025,solSun.y);
    direct*=1.-.59*roseDusk();
    c+=beam()*direct*exp(-up*8.)*(.028+.13*pow(lobe,2.));
    c+=beam()*direct*(.10*pow(lobe,5.)+.23*pow(lobe,44.)+.45*pow(lobe,600.));
    float twilight=smoothstep(-.26,-.02,solSun.y)*(1.-smoothstep(.06,.32,solSun.y));
    c+=mix(vec3(.125,.13,.142),vec3(.28,.42,.74),day)*pow(max(-mu,0.),22.)*(.25+.75*twilight)*(1.-day+.35)*clear*.55;
    float anti=pow(sat(.5-mu*.5),2.);
    float belt=smoothstep(.015,.11,up)*(1.-smoothstep(.15,.42,up));
    c=mix(c,vec3(.74,.46,.54)*(.82+.18*day),low*clear*.30*anti*belt);
    float night=(1.-day)*clear;
    // A broad band of scattered light above the horizon. Keep it
    // behind the cloud deck so the cloud bases can stay in silhouette.
    float airglow=solTuning.x*nightSky()*clear;
    vec3 canopy=vec3(.188,.222,.326)+vec3(.158,.182,.210)*exp(-up*4.3);
    canopy+=vec3(.330,.315,.165)*exp(-up*18.);
    c=mix(c,canopy+.28*c,airglow);
    c+=solMoon(d,night,clear);
    // Cloud opacity below already masks stars. Keep clear gaps bright.
    float stars=solSkyLook.y;
    float moonWash=1.-.80*smoothstep(.925,.9995,-mu);
    float starVis=(1.-.98*roseDusk())*smoothstep(.012,.205,up)*night*clear*moonWash*smoothstep(.0,.28,stars);
    if(starVis>.002){
        vec3 points=solStarLayer(d,76.,0.,1.-.23*stars)*1.06;
        points+=solStarLayer(d,142.,7.,1.-.46*stars)*.89;
        if(detail)points+=solStarLayer(d,217.,31.,1.-.58*stars)*.63;
        c+=points*(.94+.5*stars)*starVis*(1.-.78*airglow);
        c+=solMilkyWay(d)*(.55+.45*clear)*starVis*(1.-.75*airglow);
    }
    float cloudOpacity=0.;
    if(solVolume.y>.001 && solAir.z>.001){
        vec4 mass=layeredClouds(d,detail,2450.);
        cloudOpacity=mass.a;
        deckOpacity=mass.a;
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

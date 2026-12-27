// Integrate visible gaps toward the light, including the cloud alpha
// stored alongside the procedural sky. Fade at the viewport boundary.
// The upper part of the shared light target.
vec4 shaftAt(vec2 uv){
    vec2 px=clamp(uv*vec2(512.,320.),vec2(.5),vec2(511.5,319.5));
    return textureLod(ShaftSampler,(px+vec2(0.,400.))/vec2(640.,720.),0.);
}
float shaftOpening(vec2 uv,vec3 d,out float streak){
    streak=0.;
    vec3 key=skyKey();
    float power=solSun.y<0.?solCelestial.y:solAir.y;
    if(power<.001 || key.y<.012 || solSun.z<.05 || solVolume.x<.01)return 1.;
    vec4 clip=solVP*vec4(key,0.);
    if(clip.w<.04)return 1.;
    vec2 center=clip.xy/clip.w*.5+.5;
    float edge=min(min(center.x,1.-center.x),min(center.y,1.-center.y));
    float cone=smoothstep(.43,.88,dot(d,key))*smoothstep(-.40,.01,edge);
    if(cone<.001)return 1.;
    vec2 ray=center-uv;
    float light=0.,weight=0.,wings=0.,core=0.;
    vec2 side=vec2(-ray.y,ray.x);
    side*=vec2(ScreenSize.y/ScreenSize.x,ScreenSize.x/ScreenSize.y);
    float jitter=solHash(gl_FragCoord.xy)*.74+.13;
    for(int i=0;i<32;i++){
        float f=(float(i)+jitter)/32.;
        vec2 st=uv+ray*f;
        if(min(min(st.x,1.-st.x),min(st.y,1.-st.y))<0.)break;
        float w=.82+.48*f;
        float aperture=1.-textureLod(WeatherSampler,st,0.).a;
        light+=w*aperture;
        // A radial visibility difference isolates narrow openings. Alternate
        // the two neighbours so broad ambient light stays out of the streak.
        vec2 delta=side*((i%2==0?1.:-1.)*(1.-f)*(.086+.13*fract(float(i)*.314)));
        vec2 off=clamp(st+delta,vec2(.001),vec2(.999));
        wings+=w*(1.-textureLod(WeatherSampler,off,0.).a);
        core+=aperture*smoothstep(.77,1.,f);
        weight+=w;
    }
    float open=light/max(.001,weight);
    float sliver=max(0.,open-wings/max(.001,weight));
    streak=cone*(sliver*.82+open*(1.-open)*.40+core*.029*(1.-open))
        *smoothstep(.0,.105,length(ray));
    return mix(1.,open,cone);
}
// Sample the strongest nearby lights at a point in the mist.
// Use a short falloff to keep the glow near each source.
vec3 lampInAir(vec3 p){
    vec3 local=p-vec3(0.,solMapSun.z-24.,0.);
    ivec3 cell=ivec3(floor(local*.125));
    if(any(lessThan(cell,ivec3(0)))||any(greaterThanEqual(cell,ivec3(10,7,10))))return vec3(0.);
    int index=cell.y*100+cell.z*10+cell.x;
    uint ids=solClusters[index/4][index%4];
    vec3 light=vec3(0.);
    for(int i=0;i<4;i++){
        int id=int(ids&255u)-1;
        if(id<0)break;
        ids>>=8;
        uint a=solLamps[id/2][(id%2)*2];
        vec3 delta=vec3(a&255u,(a>>16u)&255u,(a>>8u)&255u)+.5-local;
        float r2=dot(delta,delta);
        if(r2>=25.)continue;
        uint b=solLamps[id/2][(id%2)*2+1];
        vec3 rgb=vec3((b>>16u)&255u,(b>>8u)&255u,b&255u)/255.;
        light+=rgb*(float(a>>24u)/15.)*(1.-smoothstep(.0,25.,r2))/(1.+r2);
    }
    return min(light,vec3(1.7));
}

float cloudLight(vec3 world){
    if(solVolume.y<.001 || solAir.z<.001)return 1.;
    vec2 uv=(cloudPlane(world)-lightCenter())/cloudWidth;
    float fade=(1.-smoothstep(.41,.499,max(abs(uv.x),abs(uv.y))))*smoothstep(.065,.24,abs(solSun.y));

    if(fade<.001)return 1.;
    vec3 tr=textureLod(CloudMapSampler,.5+uv,0.).rgb;
    vec3 h=(vec3(world.y)-vec3(lowBase(),cloudBase(),iceBase()))/vec3(lowSpan(),cloudSpan(),iceSpan());
    tr=mix(tr,vec3(1.),smoothstep(vec3(.02),vec3(.86),h));
    return mix(1.,tr.r*tr.g*tr.b,fade);
}
// Trace just the cells crossed by the near part of the viewing ray.
// Each mote stays inside its drifting cell. Rays terminate at scene depth,
// so flecks never show through walls or follow the camera when it turns.
float pollen(vec3 camera,vec3 anchor,vec3 ray,float path){
    float intensity=solDay.z*solSun.z*solSun.z*smoothstep(.04,.44,solSun.y)
        *smoothstep(.08,.50,solClimate.y)*smoothstep(.0,.30,solAir.x);
    if(intensity<.001 || path<.66)return 0.;
    const float size=1.36;
    float t=solClock.x;
    vec3 drift=vec3(.101,-.024,.039)*t+.12*sin(vec3(.39,.75,.53)*t);
    vec3 origin=(anchor-drift)/size;
    vec3 cell=floor(origin);
    vec3 dir=mix(vec3(-1.),vec3(1.),step(vec3(0.),ray));
    vec3 stride=size/max(abs(ray),vec3(.00001));
    vec3 travel=(.5+dir*(cell+.5-origin))*stride;
    float sum=0.;
    float limit=min(path,8.7);
    for(int i=0;i<14;i++){
        vec3 h=fract(cell*vec3(.1031,.1030,.0973));
        h+=dot(h,h.yzx+33.33);
        vec3 seed=fract((h.xxy+h.yzz)*h.zyx);
        vec3 delta=(cell-origin+.17+.66*seed)*size;
        float along=dot(delta,ray);
        vec3 separation=delta-along*ray;
        if(along>.58 && along<limit+.14 && dot(separation,separation)<.032){
            // Evaluate individual flutter only in the neighbourhood of
            // this ray. Its offset is bounded by the cell's inset.
            delta+=.063*sin(seed.zxy*16.+t*(.53+.52*seed.yzx));
            along=dot(delta,ray);
            vec3 off=delta-ray*along;
            float radius=.005+.005*seed.y+.005*(1.-smoothstep(.8,2.2,along));
            float r2=dot(off,off)/(radius*radius);
            if(r2<10. && along<limit){
                float exposure=lightSample(camera+delta)*cloudLight(anchor+delta);
                float life=smoothstep(.71,1.98,along)*(1.-smoothstep(4.5,8.7,along));
                life*=smoothstep(.0,.08,path-along)*(.31+.69*seed.x);
                sum+=life*exposure*(exp(-r2*1.52)+.088*exp(-r2*.32));
            }
        }
        float next=min(travel.x,min(travel.y,travel.z));
        if(next>limit)break;
        vec3 take=step(travel,vec3(next));
        cell+=take*dir;
        travel+=take*stride;
    }
    float forward=pow(sat(dot(ray,sunDir())),4.);
    // Motes glint towards the sun. Elsewhere they would pass for stars.
    return intensity*sum*(.16+1.50*forward);
}
// Integral of a triangular vertical profile. Even a steep downward ray
// crossing a whole fog layer in one step sees its correct optical depth.
float fogPrimitive(float x){
    float a=clamp(x+1.,0.,1.);
    float b=clamp(1.-x,0.,1.);
    return x<0.?.5*a*a:1.-.5*b*b;
}
float valleyProfile(float center,float halfSpan){
    if(halfSpan<.01)return max(0.,1.-abs(center));
    return (fogPrimitive(center+halfSpan)-fogPrimitive(center-halfSpan))/(2.*halfSpan);
}
// Emphasise differences in sunlight between nearby columns of air.
// Use the same endpoint for both sides, including at the tree line.
float brokenLight(float path,vec3 d,float facing){
    if(solSkyLook.w<.001 || solSun.y<=.065 || path<12. || solAir.z<=.001 || solVolume.y<.001)return 0.;
    vec4 extent=clamp((path-vec4(12.,55.,126.,220.))/vec4(43.,71.,94.,120.),0.,1.);
    vec4 weight=extent*vec4(.155,.36,.33,.155);
    vec4 center=shaftAt(texCoord);
    vec4 key=solVP*vec4(sunDir(),0.);
    vec2 diff=key.xy-(texCoord*2.-1.)*key.w;
    vec2 side=normalize(vec2(-diff.y,diff.x)+1e-6)*vec2(.625,1.);
    float spread=mix(.13,.027,smoothstep(.5,1.,facing));
    vec4 around=vec4(0.);
    for(int i=0;i<3;i++){
        vec2 shift=side*spread*(.59+float(i)*.83);
        around+=shaftAt(texCoord+shift);
        around+=shaftAt(texCoord-shift);
    }
    float beamLight=dot(weight,center);
    float diffLight=dot(weight,center-around/6.);
    // A high sun lights parallel columns that read as a flat curtain from
    // the side. Keep the effect for views that look up towards the light.
    float toward=smoothstep(.34,.90,facing)*(1.-.80*smoothstep(.50,.93,solSun.y));
    float balance=(max(-.12,diffLight*1.68)+beamLight*.075)*toward;
    return balance*solSkyLook.w*smoothstep(.065,.24,solSun.y)
        *(.29+.94*facing*facing)*smoothstep(-.40,-.03,d.y);
}
// Follow one continuous ray through ground mist, airborne aerosols
// and the upper sky. Only the endpoint depends on what the ray hits.
vec3 airVolume(vec3 base,vec3 d,float path,float opening,float streak){
    if(solAir.x<=.001 || path<=.001)return base;
    vec3 camera=mapPosition(vec3(0.));
    float exposure=mix(.13,1.,smoothstep(.05,.81,solClimate.y));
    float moisture=dampAir();
    float scale=airScale();
    vec3 sigma=airExtinction();
    // Thin the upper column quickly. A dense low bank can coexist
    // with an unobscured patch of sky above the observer.
    sigma*=1.-.56*clearSunlight()*smoothstep(.055,.54,d.y);
    // Evening mist lies on the ground. Lift it off the cloud colour above.
    sigma*=1.-.58*goldenHour()*smoothstep(.045,.40,d.y);
    sigma*=1.-.86*roseDusk()*smoothstep(-.005,.135,d.y);
    vec3 ambient=skyLightInAir(d);
    vec3 solar=directInAir(d);
    vec3 anchor=camera+vec3(solOrigin.x,0.,solOrigin.y);
    vec3 key=skyKey();
    float alignKey=sat(dot(d,key));
    float sunrise=smoothstep(-.16,.045,solSun.y)*(1.-smoothstep(.20,.72,solSun.y))*smoothstep(.0,.56,solSun.x);
    float valleyPower=solCelestial.z*(.56+2.5*roseDusk()+8.9*sunrise+.50*moisture+.23*nightSky());
    float mistLevel=solDay.y*(.52-.34*clearSunlight()+.30*goldenHour())*(1.-.37*moisture);
    float poolLevel=60.+46.*solDiurnal.w;
    float poolWidth=12.+4.*moisture+5.*sunrise;
    float shaftPhase=.065+.53*pow(alignKey,3.)+.31*pow(alignKey,15.);
    shaftPhase*=1.-.51*lowSun()*smoothstep(.82,.99,alignKey);
    // Cloud gaps far from the camera should shade the ground, not hang
    // a bright wall in the air when the sun is overhead.
    shaftPhase*=1.-.72*smoothstep(.48,.90,solSun.y)*(1.-smoothstep(.62,.97,alignKey));
    float rays=solAir.y*(1.-.66*roseDusk())*solSun.z*smoothstep(-.014,.14,solSun.y);
    vec3 shafts=beam()*rays*shaftPhase;
    shafts*=mix(vec3(1.),vec3(1.29,1.102,.841),clearSunlight()*solDay.x);
    shafts+=vec3(.30,.345,.40)*solCelestial.y*nightSky()*solSun.z*shaftPhase;
    shafts*=smoothstep(.0,.16,solVolume.x)*exposure;
    float gaps=smoothstep(.02,.58,opening);
    float contrast=solTuning.z*smoothstep(.025,.25,solSun.y)*solSun.z;
    float quality=solVolume.x;
    float localEnd=min(path,42.);
    int localSteps=quality>.001?6+int(15.*quality):1;
    int distantSteps=path>localEnd?3+int(5.*quality):0;
    float jitter=(solHash(gl_FragCoord.xy+17.)-.5)*.24;
    vec3 trans=vec3(1.),light=vec3(0.),beamEnergy=vec3(0.);
    vec3 wind=vec3(.011,0.,.0045)*solClock.x;
    float lampPower=solMist.w*solDetail.z*(1.-.68*daylight()*solSun.z);
    float last=0.;
    for(int i=0;i<29;i++){
        if(i>=localSteps+distantSteps)break;
        bool nearField=i<localSteps;
        float f=float(i+1-localSteps)/float(max(1,distantSteps));
        float endD=nearField?localEnd*float(i+1)/float(localSteps)
                            :mix(localEnd,path,f*(.52+.48*f));
        float stride=endD-last;
        float t=last+stride*(.5+jitter*(nearField?1.:.41));
        last=endD;
        vec3 p=camera+d*t;
        float height=max(0.,p.y-64.);
        float layer=exp(-height/scale);
        float ground=exp(-height/(14.+9.*moisture));
        float above=mix(.12,1.,smoothstep(24.,62.,p.y));
        float outside=mix(exposure,1.,smoothstep(8.,39.,t)*smoothstep(48.,70.,p.y));
        float broad=0.,fine=0.;
        if(quality>.001 && solVolume.z>.001 && layer>.012){
            vec3 world=p+vec3(solOrigin.x,0.,solOrigin.y);
            broad=noise3(world*vec3(.009,.025,.009)+wind*.42);
            if(nearField)fine=noise3(world*vec3(.047,.105,.047)+wind);
        }
        float mist=solVolume.z*(.62+moisture*.62+lowSun()*.62);
        float haze=layer*(.35+.66*solMist.z+mist*.38*smoothstep(.22,.75,broad));
        haze+=ground*(.23+mist*(.56*broad+.68*fine));
        // A patchy inversion layer catches low sunlight over valleys.
        // Fixed world coordinates let this cross the distant terrain edge.
        float bank=0.;
        if(!nearField && quality>.001 && solVolume.z>.001){
            float altitude=(p.y-84.-(broad-.5)*35.)/(16.+14.*moisture);
            vec3 q=(anchor+d*t)*vec3(.017,.048,.017)+wind*.74;
            bank=exp(-altitude*altitude)*smoothstep(.26,.76,.62*broad+.38*noise3(q));
            bank*=solVolume.z*smoothstep(42.,116.,t)*(.46+.95*lowSun()+.8*moisture);
            haze+=bank*1.68;
        }
        // Cold air pools just above the valley floor at dawn. The thin
        // daytime remnant follows the same world heights as the morning layer.
        float pool=0.;
        if(valleyPower>.001 && abs(p.y-poolLevel)<poolWidth+12.+stride*.5){
            vec2 valley=(anchor+d*t).xz*.021+wind.xz*.19;
            float drift=noise2(valley);
            float level=poolLevel+(drift-.5)*12.+(noise2(valley*3.1)-.5)*4.;
            float center=(camera.y+d.y*(endD-.5*stride)-level)/poolWidth;
            pool=valleyPower*valleyProfile(center,.5*abs(d.y)*stride/poolWidth);
            pool*=(.55+.87*drift)*smoothstep(3.,21.,t);
            haze+=pool;
        }
        // A deeper layer of suspended air sits behind the foreground.
        // Its height profile follows the terrain fog out into the sky,
        // keeping distant slopes, open gaps and reflected air consistent.
        float distanceMist=mistLevel*smoothstep(7.,54.,t);
        float rolling=smoothstep(.24,.78,broad)*solVolume.z;
        haze+=distanceMist*(layer*(.84+.63*rolling)+ground*.61+1.40*bank+.65*pool);
        float column=stride*haze*above*outside;
        float visibility=1.;
        if(nearField && quality>.001){
            visibility=mix(1.,lightSample(p),1.-smoothstep(29.,42.,t));
        }
        float cloud=cloudLight(anchor+d*t);
        float scatter=mix(1.,.88+.20*broad,moisture*.65*solVolume.z);
        vec3 source=ambient*(.69+.31*visibility)*mix(1.,cloud,.28+.28*rainfall())*scatter
                    +solar*visibility*mix(1.,cloud,1.-.55*smoothstep(.48,.90,solSun.y))*(.69+.31*opening);
        // The local atlas resolves foliage. Outside it the cloud shadow
        // map continues the beams through the air up to the cloud base.
        // Emphasise individual lit columns, especially near foliage.
        float shaftVis=visibility*visibility*cloud*(.08+.92*gaps);
        float beamGain=1.+contrast*(1.9*(1.-opening)+.84*(1.-smoothstep(10.,46.,t)));
        shaftVis*=beamGain;
        float nearAir=1.-smoothstep(24.,62.,t);
        float below=1.-smoothstep(cloudBase()-16.,cloudBase()+9.,p.y);
        float rayWeight=(1.51*nearAir+.27*below)*(.46+.54*opening);
        // Keep narrow shafts through small gaps even when the canopy
        // blocks most of the sky at the eye.
        float nearby=1.-smoothstep(4.,24.,t);
        rayWeight+=nearby*2.8*(1.-opening);
        vec3 sunbeam=shafts*shaftVis*rayWeight/(1.+.54*pool);
        if(nearField && quality>.001){
            if(lampPower>.001 && t<31.)
                source+=lampInAir(p)*lampPower*4.8;
        }
        // Warm light catches moving mist banks. A patch in shade
        // receives the diffuse part only, preserving depth between banks.
        source+=distanceMist*rolling*(solar*.30+ambient*.086)*visibility*cloud;
        float bankLight=bank/(.05+haze);
        source+=bankLight*(ambient*.19+solar*.28);
        source+=pool/(.05+haze)*(ambient*.22+solar*.36*cloud);
        vec3 segment=exp(-sigma*column);
        light+=trans*(1.-segment)*source;
        beamEnergy+=trans*(1.-segment)*sunbeam;
        trans*=segment;
        if(max(trans.r,max(trans.g,trans.b))<.003)break;
    }
    // Sub-block leaf gaps are finer than the voxel atlas. Use their
    // resolved silhouettes to add the forward-scattered part of the beam.
    float closeFade=smoothstep(.45,4.5,path);
    float angular=streak*(.64+.88*pow(alignKey,5.));
    angular+=contrast*streak*(1.52+.84*pow(alignKey,4.))/(1.+3.*streak);
    float reach=mix(.88,1.43,1.-smoothstep(6.,34.,path));
    vec3 shaftTint=beam()*rays+vec3(.13,.15,.18)*nightSky()*solCelestial.y*solSun.z;
    beamEnergy+=shaftTint*angular*reach*closeFade*smoothstep(.0,.57,solAir.x)
        *(.42+.58*exposure)*smoothstep(.0,.14,solVolume.x);
    float sunlight=rays*exposure*smoothstep(0.,.50,solAir.x)*smoothstep(.0,.18,quality);
    float columnLight=sunlight*brokenLight(path,d,alignKey);
    columnLight*=1.+contrast*1.57/(1.+3.*abs(columnLight));
    // A soft shoulder on the scattered light retains the tree shapes
    // when several bright shafts coincide with the solar aureole.
    vec3 scene=light+trans*base;
    float headroom=max(.0,1.-.89*dot(scene,vec3(.21,.72,.07)));
    scene+=beamEnergy*(.45+.84*headroom)/(1.+2.65*beamEnergy);
    vec3 sunColor=mix(beam(),vec3(1.,.9,.75),.36);
    scene*=1.+min(0.,columnLight)*.93;
    if(solDay.z>.001)scene+=vec3(1.,.844,.535)*pollen(camera,anchor,d,path);
    return scene+sunColor*max(0.,columnLight)*(.34+.99*headroom);
}
vec3 waterVolume(vec3 raw,vec3 d,float distanceToScene){
    vec3 camera=mapPosition(vec3(0.));
    uint above=solCell(camera.xz);
    float depthAtEye=waterBlocks(above)>0u?max(.01,heightOf(above)-.12-camera.y):4.;
    float clarity=solLiquid.z;
    float lightGain=solTuning.w;
    float dist=min(72.,distanceToScene);
    float time=solClock.x*solWaves.x;
    float sun=smoothstep(.015,.23,solSun.y)*solSun.z;
    vec2 shift=refractedSun();
    vec3 key=normalize(vec3(-shift.x,1.,-shift.y));
    float face=sat(dot(d,key));
    float forward=pow(face,6.);
    // The survey supplies a depth at both ends of a ray. Stop attenuation
    // at a real water exit, even if a translucent pass left the far depth.
    if(d.y>.025 && waterBlocks(above)>0u){
        float toSurface=depthAtEye/d.y;
        vec2 exitCell=camera.xz+d.xz*toSurface;
        uint exitColumn=solCell(exitCell);
        if(waterBlocks(exitColumn)>0u && abs(heightOf(exitColumn)-heightOf(above))<.5){
            // Carry sky detail into the refracted window. Keep submerged
            // obstacles and roofed cave pools in front of this contribution.
            float unobstructed=smoothstep(-.17,.02,distanceToScene-toSurface);
            float openSky=lightSample(vec3(exitCell.x,heightOf(exitColumn)+.15,exitCell.y));
            if(d.y>.52 && unobstructed>.001 && openSky>.01){
                vec2 slope=waves(exitCell+solOrigin.xy,heightOf(exitColumn)-.125,d);
                vec3 outsideRay=refract(d,-waterNormal(slope,d),1.333);
                if(outsideRay.y>.001){
                    vec3 overhead=atmosphere(normalize(outsideRay),false);
                    float window=smoothstep(.00,.32,outsideRay.y)*unobstructed*openSky;
                    raw=mix(raw,overhead,window*.71*smoothstep(.05,.46,solClimate.y));
                }
            }
            dist=min(dist,toSurface);
        }
    }
    // Beer-Lambert transport in three bands. Suppress the violet bias
    // of vanilla fog, preserving warm light from lamps and glowing blocks.
    float blue=max(0.,raw.b-max(raw.r,raw.g));
    vec3 scene=vec3(raw.r,raw.g+.35*blue,raw.b-.32*blue);
    vec3 absorption=usePTGI()?vec3(.25,.04,.01):
        (useRenewed()?vec3(.213,.071,.032):vec3(.193,.055,.036));
    vec3 extinction=(absorption*mix(1.46,.54,clarity)+.018+.046*(1.-clarity))*solOcean.y*1.35;
    vec3 transmission=exp(-extinction*dist);
    float openWater=mix(.18,1.,smoothstep(.0,.48,solClimate.y));
    float day=(.096+.904*daylight())*(.54+.46*solSun.z);
    float avgDepth=max(.0,depthAtEye-.36*dist*d.y);
    vec3 down=exp(-avgDepth*vec3(.152,.046,.026));
    vec3 ocean=usePTGI()?vec3(.066,.298,.412):vec3(.048,.346,.389);
    ocean*=day*openWater*down*mix(.66,1.42,smoothstep(-.44,.63,d.y));
    vec3 result=mix(ocean,scene,transmission);
    // Refracted shafts use the surface entrance for both shadow and cloud
    // visibility. Varying the optical distance through the water gives
    // the shafts a wider, bluer falloff below the sunlit surface.
    float shaft=0.;
    if(solOcean.z>.001 && sun>.001 && lightGain>.001){
        int steps=10+int(20.*solVolume.x);
        float stride=min(dist,28.)/float(steps);
        float jitter=.50+.24*(solHash(gl_FragCoord.xy)-.5);
        for(int i=0;i<30;i++){
            if(i>=steps)break;
            float t=(float(i)+jitter)*stride;
            vec3 p=camera+d*t;
            uint surface=solCell(p.xz);
            float depth=heightOf(surface)-.12-p.y;
            if(waterBlocks(surface)==0u || depth<0.)continue;
            vec2 entry=p.xz-shift*depth;
            uint source=solCell(entry);
            if(waterBlocks(source)==0u || abs(heightOf(surface)-heightOf(source))>.5)continue;
            float vis=lightSample(vec3(entry.x,p.y+depth+.17,entry.y));
            if(vis<.01)continue;
            vec2 x=entry+solOrigin.xy;
            vis*=cloudLight(vec3(x.x,p.y+depth,x.y));
            vec2 folded=x+.36*sin(x.yx*1.76+vec2(.87,-.69)*time);
            float patchLight=noise2(folded*.83+time*vec2(.17,.11));
            float fine=noise2(folded*1.67-time*vec2(.13,.25));
            float ridge=1.-smoothstep(.014,.135+.008*depth,abs(fine-.49));
            float lens=.022+smoothstep(.35,.91,patchLight)*(.174+1.79*ridge);
            shaft+=vis*stride*lens*exp(-.10*t-.16*depth);
        }
    }
    float surfaceGlow=smoothstep(.57,.84,d.y)*pow(face,17.);
    float glitter=shaft*(.061+.165*forward)+.37*surfaceGlow*min(1.,shaft);
    vec3 beamColor=vec3(.49,.815,.98)*mix(beam(),vec3(1.),.56);
    result+=beamColor*glitter*sun*solOcean.z*lightGain*1.73;
    return result;
}

#version 330
#extension GL_ARB_separate_shader_objects : require
#define SOL_PHOTO_SKY
uniform sampler2D SkyHDRSampler;
// SOLSTICE
uniform sampler2D InSampler;
uniform sampler2D WeatherSampler;
uniform sampler2D CloudMapSampler;
uniform sampler2D ShaftSampler;
uniform sampler2D DepthSampler;
layout(location=0) in vec2 texCoord;
layout(location=0) out vec4 fragColor;
vec3 skySample(vec2 uv){
    vec3 encoded=texture(WeatherSampler,uv).rgb;
    return encoded/max(vec3(.25),1.-.38*encoded);
}
float depthAt(vec2 uv){return texture(DepthSampler,uv).r;}
// WATER
// INDIRECT
// Evaluate confidence independently of the surface reflectance. Both
// ground films and deep water can see the same lights and silhouettes.
vec3 reflectedLight(vec3 point,vec3 r,vec3 mapped){
    vec3 sky;
    vec4 projected=solVP*vec4(r,0.);
    if(projected.w>.02){
        vec2 st=projected.xy/projected.w*.5+.5;
        float fade=smoothstep(.0,.08,min(min(st.x,st.y),min(1.-st.x,1.-st.y)));
        if(fade>=.999)sky=skySample(st);
        else sky=mix(atmosphere(r,false),skySample(st),fade);
    }else sky=atmosphere(r,false);
    sky=reflectedAir(sky,r,mapped.y,airLimit());
    vec3 fallback=bankReflection(mapped,r,sky);
    if(r.y<.01 || solLiquid.y<.56)return fallback;
    float prev=.085;
    int steps=solLiquid.y>.93?38:26;
    vec4 initial=solVP*vec4(point,1.),along=solVP*vec4(r,0.);
    for(int i=1;i<=38;i++){
        if(i>steps)break;
        float t=.117*float(i)+float(i*i)*(steps==38?.052:.096);
        vec4 clip=initial+t*along;
        if(clip.w<.04)break;
        vec2 q=clip.xy/clip.w*.5+.5;
        if(min(q.x,q.y)<0. || max(q.x,q.y)>1.)break;
        float z=depthAt(q);
        if(z>clip.z/clip.w){
            float a=prev,b=t;
            for(int j=0;j<6;j++){
                float mid=(a+b)*.5;
                clip=initial+mid*along;
                q=clip.xy/clip.w*.5+.5;
                if(depthAt(q)>clip.z/clip.w)b=mid;else a=mid;
            }
            float err=abs(1.-depthAt(q)*clip.w/max(.000001,clip.z));
            float fade=smoothstep(.0,.07,min(min(q.x,q.y),min(1.-q.x,1.-q.y)))*(1.-smoothstep(.035,.18,err));
            // Reject self-intersections and fade thin depth discontinuities.
            fade*=smoothstep(.06,.31,t)*smoothstep(.0,.11,b*r.y);
            vec3 col=texture(InSampler,q).rgb;
            float horizonFade=smoothstep(.011,.096,r.y);
            fade*=mix(.65,1.,horizonFade);
            return mix(fallback,reflectedAir(col,r,mapped.y,b),fade);
        }
        prev=t;
    }
    return fallback;
}

// Depressions stay fixed as the water level rises. Porous ground
// drains sooner than stone. A fine edge breaks up the waterline.
float poolMask(vec2 p,float porous,float water,float amount){
    vec2 shift=vec2(noise2(p*.61),noise2(p*.53+14.2));
    vec2 q=mat2(.76,.65,-.65,.76)*p+shift*.56;
    float basin=.53*noise2(q*vec2(.52,.79))+.26*noise2(q*1.48+13.);
    basin+=.125*noise2(q*3.86)+.061*noise2(p*8.02)+.024*noise2(p*17.9);
    float level=.095+.27*water+.152*amount-.091*porous;
    return smoothstep(-.023,.016,level-basin)*smoothstep(.0,.54,water)*smoothstep(.0,.48,amount);
}
// Drain along exposed ledges, leaving a continuous pool between
// neighbouring coplanar blocks. Higher walls act as a retaining edge.
float drainage(vec2 area,float top){
    vec2 delta=fract(area)-.5;
    vec2 edgeDistance=.5-abs(delta);
    vec2 off=sign(delta);
    if(edgeDistance.x<.18 && heightOf(solCell(area+vec2(off.x,0.)))<top-.1)
        return smoothstep(.015,.18,edgeDistance.x);
    if(edgeDistance.y<.18 && heightOf(solCell(area+vec2(0.,off.y)))<top-.1)
        return smoothstep(.015,.18,edgeDistance.y);
    return 1.;
}
vec3 wetGround(vec3 base,vec3 point,vec3 d,vec3 n,vec3 mapped){
    float water=solClock.y;
    if(water<=.001 || n.y<.92 || d.y>-.025)return base;
    float local=surveyFade(mapped.xz);
    if(local<=.001)return base;
    uint cell=solCell(mapped.xz);
    uint kind=cell>>30u;
    if(kind==0u || waterBlocks(cell)>0u)return base;
    float top=heightOf(cell)-(kind==3u?.0625:0.);
    if(abs(mapped.y-top)>.029)return base;
    vec2 x=mapped.xz+solOrigin.xy;
    float porous=kind==1u?1.:0.;
    float wet=local*water*solRain.x;
    float pool=local*poolMask(x,porous,water,solSurfaceLook.x);
    if(pool>.001)pool*=drainage(mapped.xz,top);
    vec3 diffuse=base*(1.-wet*(.21+.08*porous)-.18*pool);
    float gloss=pool+wet*.095*(1.-pool);
    if(gloss<.001 || solLiquid.y<.001)return diffuse;
    float dist=length(point);
    vec2 slope=rainSlope(x,dist)*.51;
    slope+=vec2(noise2(x*4.32),noise2(x*5.61+12.) )*.018-.009;
    vec3 normal=waterNormal(slope,d);
    vec3 r=reflect(d,normal);
    vec3 incoming=pool>.001?reflectedLight(point+vec3(0.,.018,0.),r,mapped):horizon(r);
    float f=waterFresnel(sat(dot(normal,-d)));
    float weight=(.13+.84*pow(f,.65))*gloss*solLiquid.y;
    // The thin film overlays the rough base. Sum reflected and
    // transmitted energy in approximate linear light.
    vec3 reflected=incoming*mix(vec3(.81,.87,.934),vec3(.97,.991,1.),pool);
    return sqrt(mix(diffuse*diffuse,reflected*reflected,weight));
}

float waterSignal=0.;
vec3 reflectScene(vec3 base,vec3 point,vec3 dir,vec3 mapped){
    if(dir.y>-.011 || solOrigin.w<.5)return base;
    float interior=surveyFade(mapped.xz);
    if(interior==0.)return base;
    uint cell=solCell(mapped.xz);
    if(waterBlocks(cell)==0u || abs(mapped.y-heightOf(cell)+.12)>.13)return base;
    waterSignal=interior;
    vec2 x=mapped.xz+solOrigin.xy;
    vec3 n=waterNormal(waves(x,mapped.y,dir),dir);
    vec3 r=reflect(dir,n);
    float incidence=sat(dot(-dir,n));
    float F=waterFresnel(incidence);
    vec2 g=n.xz/n.y;
    // Scale refraction with both optical length and perspective. The
    // reconstructed depth test rejects samples across dry banks or objects.
    float column=waterDepth(mapped.xz);
    float lens=(1.-exp(-.73*column))/(1.+.037*length(point));
    float w=.87*solLiquid.z*interior*solOcean.x*(1.-F);
    vec2 shift=solVP[0].xy*g.x+solVP[2].xy*g.y;
    // Project the difference between bent and flat transmission rays.
    // Avoid large near-horizon jumps as the bed goes out of view.
    vec3 flatRay=refract(dir,vec3(0.,1.,0.),.7502);
    vec3 bentRay=refract(dir,n,.7502);
    vec3 delta=bentRay/max(.33,-bentRay.y)-flatRay/max(.33,-flatRay.y);
    vec2 snell=(solVP*vec4(delta,0.)).xy;
    vec2 off=mix(shift*(.048+.110*incidence),snell*(.17+.24*incidence),.83)*solOcean.x*lens*(1.-.50*solOptics.z*solSun.z);
    vec2 rippled=clamp(texCoord+off,vec2(.001),vec2(.999));
    float z=depthAt(rippled);
    vec3 target=mapPosition(positionAt(rippled,z));
    if(w>.001 && abs(target.y-mapped.y)<.105 && waterBlocks(solCell(target.xz))>0u){
        vec3 refr=vec3(texture(InSampler,clamp(texCoord+off*.975,vec2(.001),vec2(.999))).r,
                       texture(InSampler,rippled).g,
                       texture(InSampler,clamp(texCoord+off*1.025,vec2(.001),vec2(.999))).b);
        base=mix(base,refr,w);
    }
    if(solLiquid.y<.56)return base;
    vec3 incoming=reflectedLight(point,r,mapped)*vec3(.934,.987,1.);
    float dark=nightSky()*solSun.z;
    // At night let the small ridges separate dark water and reflected
    // horizon. Retain the warm reflected centre of a lantern.
    float lamp=smoothstep(.04,.40,incoming.r-incoming.b);
    incoming*=mix(vec3(1.),vec3(.95,.97,1.),dark*(1.-lamp));
    float specular=.036+.964*pow(F,useRenewed()?.82:(usePTGI()?.93:.88));
    specular+=dark*(.126+.14*lamp)*(1.-specular);
    float gloss=riverReflection(incidence,column)*specular*solLiquid.y*interior;
    return sqrt(mix(base*base,incoming*incoming,min(.994,gloss)));
}
// MEDIUM
void main(){
    vec2 uv=texCoord;
    vec4 raw=texture(InSampler,uv);
    if(solSun.w<.5){fragColor=vec4(raw.rgb,0.);return;}
    float z=depthAt(uv);
    vec3 point=positionAt(uv,z);
    vec3 d=normalize(point);
    float dist=length(point);
    if(solOrigin.z>.5){
        vec3 sub=solOrigin.w>.5?waterVolume(raw.rgb,d,dist):raw.rgb;
        fragColor=vec4(sub/(1.+.38*sub),0.);
        return;
    }
    float cyl=dist*max(length(d.xz),abs(d.y));
    // High views expose a wide area below the horizon. Start fading
    // the most distant chunks earlier there, using the same sky column.
    float elevated=smoothstep(77.,152.,float(CameraBlockPos.y)-CameraOffset.y);
    float startFog=mix(solClock.z,min(solClock.z,.56*solClock.w),elevated*sat(solAir.x*1.7));
    float edge=smoothstep(startFog,max(startFog+.1,solClock.w),cyl);
    float emissive=0.;
    bool sky=z<.0000001;
    vec3 c=raw.rgb;
    float streak;
    float opening=shaftOpening(uv,d,streak);
    if(!sky){
        vec3 n=sceneNormal(point,uv);
        vec3 mapped=mapPosition(point);
        if(dist<60.)emissive=emissionAt(mapped-n*.024);
        // Darken the exposed portion of the surface before compositing
        // reflected sky and lights. Protect self-lit blocks and covered rooms.
        if(solCelestial.x>.001 && solSun.y>.065 && solSun.z>.01){
            vec3 world=point+vec3(CameraBlockPos)-CameraOffset;
            float cover=1.-cloudLight(world);
            float roof=heightOf(solCell(mapped.xz))-mapped.y;
            float exposure=1.-surveyFade(mapped.xz)*smoothstep(.2,4.2,roof);
            float facing=sat(dot(n,sunDir()));
            float sunlit=mix(lightSample(mapped+n*.20),1.,smoothstep(20.,36.,dist));
            float shade=solCelestial.x*cover*solSun.z*exposure*(1.-sat(emissive))
                *(.10+.48*facing*sunlit)*smoothstep(32.,63.,world.y);
            c*=1.-shade*vec3(1.,.945,.84);
        }
        c=reflectScene(c,point,d,mapped);
        c=diffuseGather(c,point,n,dist);
        if(waterSignal<.001){
            c=wetGround(c,point,d,n,mapped);
        }
        emissive*=smoothstep(.29,.83,max(c.r,max(c.g,c.b)));
    }
    // From a mountaintop the low deck can sit in front of other peaks.
    // Terminate the cloud ray at the first visible surface.
    float eyeY=float(CameraBlockPos.y)-CameraOffset.y;
    if(!sky && solAir.z>.001 && solVolume.y>.001 && max(eyeY,eyeY+point.y)>lowBase()){
        vec4 fogCloud=layeredClouds(d,true,dist);
        c=c*(1.-fogCloud.a)+fogCloud.rgb*solRain.z*(1.-.24*storm());
    }
    if(sky || edge>.001){
        vec3 background=skySample(uv);
        // The procedural moon and stars are already attenuated by cloud depth.
        c=mix(c,background,sky?1.:edge);
    }
    // Continue the atmospheric path as geometry fades into the horizon.
    float limit=airLimit();
    float path=mix(min(dist,limit),limit,sky?1.:edge);
    // The night sky carries its own distant scattering profile. Keep
    // nearby mist and moonbeams without extinguishing the horizon twice.
    vec3 backdrop=c;
    c=airVolume(c,d,path,opening,streak);
    float glow=solTuning.x*nightSky()*solSun.z;
    if(sky || edge>.001)c=mix(c,backdrop,glow*(sky?1.:edge));
    fragColor=vec4(c/(1.+.38*c),waterSignal>.0?.20*waterSignal:(emissive>.0?.31+.69*emissive:0.));
}

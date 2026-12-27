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

// Water above (positive) or below the local ground, in arbitrary units.
// Depressions stay fixed as the level rises. Porous ground drains sooner.
float poolDepth(vec2 p,float porous,float water,float amount){
    vec2 shift=vec2(noise2(p*.61),noise2(p*.53+14.2));
    vec2 q=mat2(.76,.65,-.65,.76)*p+shift*.56;
    float basin=.55*noise2(q*vec2(.40,.62))+.27*noise2(q*1.18+13.);
    basin+=.115*noise2(q*3.1)+.045*noise2(p*8.02)+.018*noise2(p*17.9);
    float level=.090+.27*water+.152*amount-.080*porous;
    return level-basin;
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
// Blocks under a tree top carry no rain flag of their own. Ask the open
// ground around them whether it rains here at all.
float rainNearby(vec2 area){
    float seen=0.;
    for(int i=0;i<8;i++){
        float a=float(i)*.7853982+.3;
        if((solCell(area+vec2(cos(a),sin(a))*(3.5+2.5*float(i&1)))>>30u)!=0u)seen+=.5;
    }
    return min(1.,seen);
}
// Water darkens a porous surface and deepens its colour, because light is
// caught between the grains. Works on energy, not on display values.
vec3 soaked(vec3 c,float wet,float porous){
    vec3 e=c*c;
    float y=dot(e,vec3(.2125,.7154,.0721));
    e=max(vec3(0.),mix(vec3(y),e,1.+.38*wet));
    return sqrt(e*(1.-wet*mix(.34,.52,porous)));
}
// Rain runs down outside walls in changing, narrow streams.
vec3 wetWall(vec3 base,vec3 point,vec3 d,vec3 n,vec3 mapped,float water){
    uint front=solCell((mapped+n*.55).xz);
    if((front>>30u)==0u || heightOf(front)>mapped.y+.02)return base;
    // Leaves shed their water, and a lit lamp outshines any film on it.
    float dull=1.-smoothstep(.70,.86,dot(base,vec3(.2125,.7154,.0721)));
    if(dull<=0. || foliage(solCell((mapped-n*.4).xz)))return base;
    float x=(abs(n.x)>.5?mapped.z+solOrigin.y:mapped.x+solOrigin.x);
    float y=mapped.y;
    // Overhangs keep the top of a wall dry. Splashes soak its foot.
    float foot=1.-smoothstep(.0,.9,y-heightOf(front));
    float lane=noise2(vec2(x*3.1,y*.17));
    float soak=dull*water*surveyFade(mapped.xz)*solRain.x*sat(.42+.75*lane+.5*foot);
    // Each stream keeps one speed, or neighbours would shear apart with time.
    float across=x*5.6+1.7*(noise2(vec2(x*1.7,y*.55))-.5),id=floor(across);
    float h=solHash(vec2(id,17.3)),side=across-id-.5;
    float run=noise2(vec2(id*3.7,y*.62+mod(solClock.x*(.8+.9*h),512.)));
    float film=smoothstep(.44,.66,run)*(1.-smoothstep(.06+.14*h,.24+.24*h,abs(side)))*(.35+.65*lane)*rainfall();
    vec3 c=soaked(base,sat(soak*(.70+.60*film)),.45+.5*film);
    if(solLiquid.y<.001)return c;
    vec3 normal=normalize(n+vec3(.0,.16*(run-.5),.0)+vec3(n.z,0.,n.x)*1.1*side*film);
    float f=waterFresnel(sat(dot(normal,-d)));
    vec3 r=reflect(d,normal);
    vec3 incoming=horizon(vec3(r.x,abs(r.y),r.z))*solRain.z*(1.-.24*storm());
    float weight=(.25+.75*film)*soak*solLiquid.y*(.015+.045*film+.62*f);
    return sqrt(mix(c*c,incoming*incoming,weight));
}
vec3 wetGround(vec3 base,vec3 point,vec3 d,vec3 n,vec3 mapped){
    float water=solClock.y;
    if(water<=.001)return base;
    float local=surveyFade(mapped.xz);
    if(local<=.001)return base;
    if(abs(n.y)<.08 && max(abs(n.x),abs(n.z))>.97)return wetWall(base,point,d,n,mapped,water);
    if(n.y<.92 || d.y>-.012)return base;
    uint cell=solCell(mapped.xz);
    uint kind=cell>>30u;
    if(waterBlocks(cell)>0u)return base;
    if(kind==0u){
        // Drips keep the ground below a tree damp, without any puddles.
        float under=heightOf(cell)-mapped.y;
        if(!foliage(cell) || under<1.5 || under>16.)return base;
        float damp=water*local*solRain.x*rainNearby(mapped.xz);
        return soaked(base,damp*(.45+.45*noise2((mapped.xz+solOrigin.xy)*.9)),.8);
    }
    float top=heightOf(cell)-(kind==3u?.0625:0.);
    if(abs(mapped.y-top)>.029)return base;
    vec2 x=mapped.xz+solOrigin.xy;
    float dist=length(point);
    float porous=kind==1u?1.:0.;
    float amount=solSurfaceLook.x;
    float depth=poolDepth(x,porous,water,amount);
    float present=local*smoothstep(.0,.45,water)*smoothstep(.0,.30,amount);
    // Thin water in front of a dry step runs off before it can gather.
    float ledge=drainage(mapped.xz,top);
    depth-=.16*(1.-ledge);
    float pool=present*smoothstep(-.004,.011+.0004*dist,depth);
    float deep=pool*smoothstep(.0,.13,depth);
    // The shore around a puddle is soaked, and dries last.
    float shore=smoothstep(-.17,-.005,depth);
    float wet=local*solRain.x*sat(water*(.70+.30*shore)+.35*shore*smoothstep(.0,.3,water));
    vec3 diffuse=soaked(base,sat(wet+.35*pool),porous);
    // Look down into the puddle: its bed is darker and a little murky.
    vec3 murk=mix(vec3(.93,.96,.97),vec3(.86,.78,.66),porous);
    diffuse*=mix(vec3(1.),murk*.66,deep);
    if(solLiquid.y<.001 || pool+wet<.002)return diffuse;
    float rain=rainfall();
    // Wind and drops keep open puddles moving a little.
    vec2 rings=rainSlope(x,dist);
    vec2 breeze=vec2(noise2(x*3.3+solClock.x*vec2(.9,.4)),noise2(x*3.9-solClock.x*vec2(.5,.8)+12.))-.5;
    vec2 calm=rings*(.55+.45*deep)+breeze*(.006+.020*rain)*(1.-smoothstep(12.,40.,dist));
    // A film on bare ground follows the grain of the block texture, which
    // breaks lamps and sky into short vertical glints.
    vec2 grit=vec2(solHash(floor(x*16.)+3.),solHash(floor(x*16.)+41.))-.5;
    float fine=1.-smoothstep(10.,34.,dist);
    vec2 rough=grit*mix(.05,.17,fine)+rings*.35;
    vec3 normal=waterNormal(mix(rough,calm,pool),d);
    vec3 r=reflect(d,normal);
    float f=waterFresnel(sat(dot(normal,-d)));
    // Real water mirrors little from above and almost all at a low angle.
    float mirror=pool*(.050+.95*pow(f,.70));
    float sheen=(1.-pool)*wet*(.022+.60*pow(f,.80))*mix(1.,.42,porous);
    float weight=(mirror+sheen)*solLiquid.y;
    vec3 incoming=(pool>.01 || weight>.055)?reflectedLight(point+vec3(0.,.018,0.),r,mapped):horizon(r);
    vec3 reflected=incoming*mix(vec3(.90,.94,.97),vec3(.97,.991,1.),pool);
    reflected*=mix(1.,ringLight(rings,d),.35+.65*pool);
    vec3 e=mix(diffuse*diffuse,reflected*reflected,min(.97,weight));
    // Tiny crowns where drops hit hard ground.
    if(rain>.01 && dist<15.){
        vec2 q=x*5.3,id=floor(q);
        float h=solHash(id+2.9),phase=solClock.x*(2.1+1.3*h)+h*19.,age=fract(phase);
        vec2 seed=id+mod(floor(phase),53.)*vec2(13.,29.);
        if(age<.22 && solHash(seed+1.3)<.55*rain){
            vec2 at=.5+.6*(vec2(solHash(seed),solHash(seed+6.1))-.5);
            float ring=abs(length(q-id-at)-.9*age)/(.045+.0045*dist);
            e+=skyLightInAir(vec3(0.,1.,0.))*(.20*exp(-ring*ring)*(1.-age/.22)*solRain.y*(1.-smoothstep(7.,15.,dist))*(1.-.6*porous));
        }
    }
    return sqrt(max(e,vec3(0.)));
}

// Short shadows from the depth buffer. They ground grass, flowers and
// ledges that are finer than the block shadow map.
float contactShadow(vec3 point,vec3 n,float dist){
    vec3 key=sunDir();
    float reach=min(1.7,.32+.048*dist);
    vec3 from=point+n*(.012+.0016*dist);
    vec4 start=solVP*vec4(from,1.),along=solVP*vec4(key*reach,0.);
    float jitter=fract(52.9829189*fract(dot(gl_FragCoord.xy,vec2(.06711056,.00583715))));
    float hit=0.;
    // Steps stay narrower than one pixel of a block texture, so blades of
    // grass are never skipped and the outline needs very little dither.
    for(int i=0;i<18;i++){
        float t=(float(i)+.30+.55*jitter)/18.;
        vec4 clip=start+along*t*(.30+.70*t);
        if(clip.w<.03)break;
        vec2 st=clip.xy/clip.w*.5+.5;
        if(min(st.x,st.y)<0. || max(st.x,st.y)>1.)break;
        float z=depthAt(st);
        if(z<1.e-7)continue;
        // The last row of the inverse projection gives view distance.
        float solid=1./max(1.e-6,solInv[2][3]*z+solInv[3][3]);
        float behind=clip.w-solid;
        if(behind>.004+.0011*clip.w && behind<.16+.42*reach){hit=1.-.30*t;break;}
    }
    return hit*(1.-smoothstep(22.,38.,dist));
}
// Trees and hills past the local shadow map. Follow the sun across the depth
// buffer in growing steps, then halve back to the outline.
float farShadow(vec3 point,vec3 n,float dist){
    vec3 key=sunDir();
    float reach=clamp(.34*dist,9.,46.);
    vec3 from=point+n*(.05+.0032*dist);
    vec4 start=solVP*vec4(from,1.),along=solVP*vec4(key*reach,0.);
    float jitter=fract(52.9829189*fract(dot(gl_FragCoord.xy,vec2(.06711056,.00583715))));
    float before=0.;
    for(int i=0;i<14;i++){
        float t=(float(i)+.55+.45*jitter)/14.;
        t*=.35+.65*t;
        vec4 clip=start+along*t;
        if(clip.w<.5)break;
        vec2 st=clip.xy/clip.w*.5+.5;
        float rim=min(min(st.x,1.-st.x),min(st.y,1.-st.y));
        if(rim<0.)break;
        float z=depthAt(st);
        if(z>1.e-7){
            float behind=clip.w-1./max(1.e-6,solInv[2][3]*z+solInv[3][3]);
            float thick=1.6+.16*reach+(t-before)*reach;
            if(behind>.02+.0022*clip.w && behind<thick)
                return smoothstep(.0,.06,rim)*(1.-smoothstep(.72,1.,t));
        }
        before=t;
    }
    return 0.;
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
    if(rainfall()>.01 && (cell>>30u)!=0u){
        // Under a rain sky the bed gets less light, and rings focus it.
        float near=1.-smoothstep(9.,26.,length(point));
        float ring=near>0.?ringLight(rainSlope(x,length(point)),dir):1.;
        incoming*=ring;
        base*=mix(vec3(1.),vec3(.74,.69,.72),rainfall()*solRain.x)*mix(1.,sqrt(ring),.8);
    }
    // Crests facing the glow carry a thin blue sheen at night. It lets the
    // shape of each wave read in water that is otherwise almost black.
    float away=dot(g,normalize(dir.xz+1.e-5));
    float ridge=smoothstep(-.10,.20,away)+.30*smoothstep(.02,.24,-away);
    incoming+=vec3(.030,.038,.054)*ridge*dark*(1.-lamp)*(useRenewed()?0.:1.);
    float specular=.036+.964*pow(F,useRenewed()?.82:(usePTGI()?.93:.88));
    specular+=dark*(.100+.17*lamp+(useRenewed()?.026:.045*ridge))*(1.-specular);
    float gloss=riverReflection(incidence,column)*specular*solLiquid.y*interior;
    return sqrt(mix(base*base,incoming*incoming,min(.994,gloss)));
}
// MEDIUM
// Falling rain. All drops fall along parallel lines, so seen along that
// direction each line is one point of a grid. Walk the grid cells that the
// view ray crosses and measure how close it passes to the line in each.
// The drops stand in the world: they pass by when you walk, end at roofs and
// vanish behind walls. Returns light and cover.
vec4 rainLayer(vec3 eye,vec3 d,float dist,float size,float from,float to,int count,float width,float pixel,float share,vec3 fill,float lamps){
    vec2 wind=vec2(.10,.055)*(1.+1.3*storm());
    vec2 ro=(eye.xz+mod(solOrigin.xy,1024.)+wind*eye.y)/size,rd=(d.xz+wind*d.y)/size;
    float speed=length(rd);
    if(speed<.002)return vec4(0.);
    vec2 cell=floor(ro),way=sign(rd),inv=1./max(abs(rd),vec2(1.e-5));
    vec2 next=(way*(cell-ro)+.5+.5*way)*inv;
    // Start at the near end of this layer.
    float skip=from*.9;
    if(skip>0.){
        cell=floor(ro+rd*skip);
        next=(way*(cell-ro)+.5+.5*way)*inv;
    }
    vec4 sum=vec4(0.);
    for(int i=0;i<22;i++){
        if(i>=count)break;
        float h=solHash(cell+7.7),k=solHash(cell+31.4);
        vec2 off=cell+.12+.76*vec2(h,k)-ro;
        float t=dot(off,rd)/(speed*speed);
        if(t>.35 && t<dist && t<to){
            float away=abs(off.x*rd.y-off.y*rd.x)/speed*size;
            float edge=max(width,.62*pixel*t);
            if(away<edge*1.6){
                float len=5.2,y=eye.y+d.y*t;
                float fall=(y+solClock.x*(10.5+3.*k))/len+h*9.;
                float drop=fract(fall),turn=mod(floor(fall),67.);
                float streak=.055+.075*solHash(cell+turn*vec2(3.,7.));
                float soft=max(.012,pixel*t/len);
                float body=smoothstep(.0,soft,drop)*(1.-smoothstep(streak,streak+soft+.02,drop));
                if(body>.01 && solHash(cell+turn*vec2(11.,5.)+2.)<share){
                    vec3 p=eye+d*t;
                    float open=smoothstep(-.02,.10,p.y-heightOf(solCell(p.xz)));
                    float band=smoothstep(from,from*1.5+.2,t)*(1.-smoothstep(to*.7,to,t));
                    float cover=body*open*band*(1.-smoothstep(.55,1.6,away/edge))*min(1.,width*1.5/edge);
                    vec3 light=fill;
                    if(lamps>.001 && t<31. && cover>.002)light+=lampInAir(p)*lamps;
                    cover*=1.-sum.a;
                    sum+=vec4(light*cover,cover);
                }
            }
        }
        float step_=min(next.x,next.y);
        if(step_>min(dist,to))break;
        if(next.x<next.y){cell.x+=way.x;next.x+=inv.x;}
        else{cell.y+=way.y;next.y+=inv.y;}
    }
    return sum;
}
vec3 fallingRain(vec3 c,vec3 d,float dist){
    float rain=rainfall()*solRain.x*(1.-solOrigin.z);
    if(rain<.02)return c;
    vec3 eye=mapPosition(vec3(0.));
    // Deserts and snowfields get no rain. Look at the surveyed ground.
    float here=0.;
    for(int i=0;i<12;i++){
        float a=float(i)*2.399963,r=1.5+2.3*float(i);
        if((solCell(eye.xz+vec2(cos(a),sin(a))*r)>>30u)!=0u)here+=.34;
    }
    rain*=min(1.,here);
    if(rain<.02)return c;
    float pixel=2./(ScreenSize.y*length(vec3(solVP[0][1],solVP[1][1],solVP[2][1])));
    // A drop is a small lens that shows the whole scene, mostly sky.
    vec3 fill=skyLightInAir(vec3(d.x,.35,d.z))*1.22+vec3(.030,.034,.042);
    float lamps=solDetail.z*(16.-13.5*daylight()),share=rain*(.80+.20*storm());
    vec4 near=rainLayer(eye,d,dist,.60,.0,6.5,11,.0032,pixel,share,fill,lamps);
    vec4 mid=rainLayer(eye,d,dist,1.50,5.,22.,13,.0070,pixel,share,fill,lamps);
    vec4 far=rainLayer(eye,d,dist,4.4,17.,60.,11,.0200,pixel,share,fill,0.);
    // Beyond single drops, gusts pass as pale curtains.
    if(dist>14.){
        vec2 flat_=normalize(d.xz+1.e-5);
        float sheet=0.;
        for(int i=0;i<2;i++){
            float reach=i==0?24.:58.;
            if(dist<reach)break;
            vec3 q=eye+vec3(solOrigin.x,0.,solOrigin.y)+d*reach;
            float across=dot(q.xz,vec2(.83,.56)),along=dot(q.xz,vec2(-.56,.83));
            float gust=noise2(vec2(across*.055+solClock.x*.33,along*.055)+float(i)*7.);
            sheet+=smoothstep(.38,.85,gust)*(.55+.45*noise2(vec2(across*.9+q.y*.10,q.y*.05+solClock.x*1.1)));
        }
        c=mix(c,fill,sheet*rain*(.050+.045*storm())*smoothstep(-.35,.0,d.y));
    }
    c=c*(1.-.50*far.a)+far.rgb*.50;
    c=c*(1.-.58*mid.a)+mid.rgb*.58;
    return c*(1.-.46*near.a)+near.rgb*.46;
}
// Indirect light for a full-resolution pixel, from the coarse grid points
// that lie on the same surface.
vec4 indirectAt(vec2 uv,vec3 p,vec3 n,float dist){
    vec2 g=uv*FIELD-.5,b=floor(g),f=g-b;
    vec4 sum=vec4(0.);
    float total=0.,best=0.,width=.05+.0065*dist;
    vec4 nearest=vec4(0.,0.,0.,1.);
    for(int i=0;i<4;i++){
        vec2 o=vec2(i&1,i>>1);
        vec2 c=clamp(b+o,vec2(0.),FIELD-1.);
        vec2 st=onPixel((c+.5)/FIELD);
        float z=depthAt(st);
        if(z<1.e-7)continue;
        float off=abs(dot(positionAt(st,z)-p,n))/width;
        float w=1./(1.+off*off*off*off);
        vec4 s=texelFetch(ShaftSampler,ivec2(c),0);
        s.rgb=readBounce(s.rgb);
        if(w>best){best=w;nearest=s;}
        w*=(o.x>.5?f.x:1.-f.x)*(o.y>.5?f.y:1.-f.y)+.002;
        sum+=s*w;total+=w;
    }
    return total>.02?sum/total:nearest;
}
// Add the indirect light to a surface, by its true colour. The terrain left
// its total energy in the alpha channel. Mobs, chests and other blocks that
// other shaders draw have none, so estimate it from the sun.
vec3 indirectLight(vec3 c,vec4 raw,vec2 uv,vec3 p,vec3 n,vec3 mapped,float dist){
    if(dist>90. || solBounce.y+solLighting.z<.001)return c;
    vec4 light=indirectAt(uv,p,thinPlant(n)?vec3(0.,1.,0.):n,dist);
    vec3 lit,dim;
    groundLight(lit,dim);
    const vec3 weigh=vec3(.2125,.7154,.0721);
    float shade=dot(dim*dim,weigh),e=readEnergy(raw.a);
    float ambient;
    if(e>0.)ambient=sat(1.15*shade/e);
    else{
        float sun=lightSample(mapped+n*.2)*smoothstep(-.05,.3,dot(n,sunDir()))*solSun.z;
        e=mix(max(shade,.05),max(.3,dot(lit*lit,weigh)),sun*smoothstep(.0,.1,solSun.y));
        ambient=1.-sun;
    }
    vec3 matter=min(raw.rgb*raw.rgb/max(e,.0015),vec3(.92));
    vec3 energy=c*c*(1.-ambient*(1.-light.a)*solLighting.z*1.15);
    energy+=matter*light.rgb*solBounce.y*.95;
    return sqrt(max(energy,vec3(0.)));
}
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
    float startFog=mix(solClock.z,min(solClock.z,.78*solClock.w),elevated*sat(solAir.x*1.7));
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
        if(dist<38. && solLighting.y>.01 && solSun.y>.045 && solSun.z>.25){
            float face=smoothstep(-.10,.35,dot(n,sunDir()));
            float lit=lightSample(mapped+n*.20)*solSun.z*smoothstep(.045,.15,solSun.y)*(1.-sat(emissive));
            bool wetBed=waterBlocks(solCell(mapped.xz))>0u && mapped.y<heightOf(solCell(mapped.xz))+.05;
            // Blades of grass cast these shadows but do not receive them.
            bool blade=max(abs(n.x),max(abs(n.y),abs(n.z)))<.90;
            if(face*lit>.02 && !wetBed && !blade){
                float hit=contactShadow(point,n,dist)*face*lit*solLighting.y;
                c*=1.-hit*vec3(.68,.635,.555);
            }
        }
        // The local map ends about forty blocks out. Hand over to the depth
        // buffer there so distant woods and slopes stay modelled by the sun.
        if(dist>24. && solLighting.y>.01 && solSun.y>.06 && solSun.z>.3 && edge<.98){
            float face=smoothstep(-.12,.28,dot(n,sunDir()));
            float outside=max(1.-surveyFade(mapped.xz),smoothstep(17.,28.,abs(mapped.y-solMapSun.z)));
            float power=face*outside*solLighting.y*solSun.z*smoothstep(.06,.16,solSun.y)*(1.-edge);
            if(power>.02)c*=1.-farShadow(point,n,dist)*power*vec3(.62,.575,.50);
        }
        c=reflectScene(c,point,d,mapped);
        if(waterSignal<.001){
            c=indirectLight(c,raw,uv,point,n,mapped,dist);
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
        if(sky){
            float seen=starsVisible(d)*(1.-texture(WeatherSampler,uv).a);
            if(seen>.002)c+=(starField(d)+meteor(d)*sat(solSkyLook.y*6.))*seen;
        }
    }
    // Continue the atmospheric path as geometry fades into the horizon.
    float limit=airLimit();
    float path=mix(min(dist,limit),limit,sky?1.:edge);
    // The night sky carries its own distant scattering profile. Keep
    // nearby mist and moonbeams without extinguishing the horizon twice.
    vec3 backdrop=c;
    c=airVolume(c,d,path,opening,streak);
    float glow=solTuning.x*skyGlow()*solSun.z;
    if(sky || edge>.001)c=mix(c,backdrop,glow*(sky?1.:edge));
    c=fallingRain(c,d,sky?1.e4:dist);
    fragColor=vec4(c/(1.+.38*c)+dither8(),waterSignal>.0?.20*waterSignal:(emissive>.0?.31+.69*emissive:0.));
}

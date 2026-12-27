float heightOf(uint c){return float(c&1023u)-127.;}
uint solCell(vec2 p){
    ivec2 c=ivec2(floor(p));
    if(any(lessThan(c,ivec2(0)))||any(greaterThanEqual(c,ivec2(80))))return 0u;
    int i=c.x+c.y*80;
    return solMap[i/4][i%4];
}
uint waterBlocks(uint cell){return (cell>>25u)&31u;}
float surveyFade(vec2 p){
    return 1.-smoothstep(27.,39.,max(abs(p.x-40.),abs(p.y-40.)));
}
vec3 bankReflection(vec3 p,vec3 r,vec3 sky){
    if(solLiquid.y<.01 || r.y<0.)return sky;
    float reach=solLiquid.y*35.;
    for(int i=1;i<=24;i++){
        float dist=float(i)*(.53+.041*float(i));
        if(dist>reach)break;
        vec3 q=p+r*dist;
        uint top=solCell(q.xz);
        if(top==0u)break;
        if(heightOf(top)>q.y+.12 && (waterBlocks(top))==0u){
            vec3 col=vec3((top>>10u)&31u,(top>>15u)&31u,(top>>20u)&31u)/31.;
            col=(col*.50+vec3(.028,.046,.062))*(.2+.8*daylight());
            col=reflectedAir(col,r,p.y,dist);
            float boundary=smoothstep(29.,40.,max(abs(q.x-40.),abs(q.z-40.)));
            return mix(col,sky,max(boundary,smoothstep(reach*.63,reach,dist)));
        }
    }
    return sky;
}
// Derivative of a quintic value-noise field. Each octave travels along
// separate wind axes, with ridge sharpening on the shorter crests.
vec2 windSlope(vec2 p,vec2 axis,vec2 freq,vec2 velocity,float t,float crest){
    mat2 frame=mat2(axis,vec2(-axis.y,axis.x));
    vec2 k=(p*frame)*freq-velocity*t;
    vec2 i=floor(k),f=fract(k);
    vec2 u=f*f*f*(10.+f*(6.*f-15.));
    vec2 du=30.*f*f*(f-1.)*(f-1.);
    float a=solHash(i),b=solHash(i+vec2(1.,0.)),c=solHash(i+vec2(0.,1.)),e=solHash(i+1.);
    float v=mix(mix(a,b,u.x),mix(c,e,u.x),u.y)-.5;
    vec2 g=du*vec2(mix(b-a,e-c,u.y),mix(c-a,e-b,u.x));
    float fold=mix(1.,v*inversesqrt(v*v+.016),crest);
    return frame*(g*vec2(1.,freq.y/freq.x))*fold;
}

// Rings from single drops. Every cell gets one impact per cycle, each time
// in a new place. The rings run on into the neighbouring cells, so look at
// the four nearest centres. The share sets how many cells are hit at all.
vec2 dropSlope(vec2 p,float tick,float share){
    vec2 base=floor(p-.5),sum=vec2(0.);
    for(int i=0;i<4;i++){
        vec2 id=base+vec2(i&1,i>>1);
        float h=solHash(id+5.23);
        float phase=tick*(.80+.45*h)+h*13.,turn=mod(floor(phase),61.),age=fract(phase);
        vec2 seed=id+turn*vec2(17.,31.);
        float power=solHash(seed+9.1);
        if(power>share)continue;
        vec2 d=p-id-.5-.66*(vec2(solHash(seed),solHash(seed+3.7))-.5);
        float r=length(d);
        // A short train of waves runs outward, widens and dies away.
        float a=(r-.62*age)/(.050+.060*age);
        if(abs(a)>2.6)continue;
        float ring=sin(4.4*a)*exp(-a*a*.85);
        float fade=(1.-age)*(1.-age)*smoothstep(.0,.04,age);
        sum+=d/max(r,.01)*ring*fade*(.55+.75*power/share);
    }
    return sum;
}
vec2 rainSlope(vec2 x,float distanceToEye){
    float rain=(1.-solSun.z)*solRain.y*(1.-smoothstep(9.,26.,distanceToEye));
    if(rain<.001)return vec2(0.);
    float share=.35+.60*(1.-solSun.z);
    mat2 rot=mat2(.8,.6,-.6,.8);
    vec2 a=dropSlope(x*1.55,solClock.x*1.25,share);
    vec2 b=dropSlope(rot*x*2.7+5.8,solClock.x*1.70,share);
    // The small rings are finer than a pixel first.
    return (a+.72*(b*rot)*(1.-smoothstep(6.,15.,distanceToEye)))*(rain*.34);
}
// An overcast sky is almost even, so tilted water would mirror the same grey
// everywhere. In truth the sky is brighter overhead than near the land.
// This gives rings their bright and dark sides back.
float ringLight(vec2 rings,vec3 dir){
    return clamp(1.+7.5*dot(rings,normalize(dir.xz+1.e-5)),.42,2.1);
}
float waterDepth(vec2 p);
// Water references: Sonic Ether (Cody Darr), SEUS Renewed 1.0.1 and
// SEUS PTGI HRR 3, gbuffers_water.fsh. Their six moving shears and two
// folded ridges are evaluated with procedural cubic noise instead of the
// packs' lookup textures. Coordinates below are in 64-texel noise units.
bool useRenewed(){return solStyle.x>.005 && solStyle.x<.015;}
bool usePTGI(){return solStyle.x>=.015;}
float foldedWater(float v){
    float k=abs(2.*v-1.);
    return 1.-(k<.2?.1+2.5*k*k:k);
}
float oceanHeight(vec2 p,float tick,vec2 detail){
    // Combine scale, shear and advection before each noise lookup.
    vec2 a=p+vec2(tick,-tick)/40.;
    vec2 b=a/2.1-tick/vec2(30.,20.);
    vec2 c=b/1.5+vec2(tick/20.,0.);
    vec2 d=c/1.5-vec2(tick/55.,0.);
    vec2 e=d/1.9+vec2(tick/155.,0.);
    vec2 f=.5*e+vec2(tick/155.,0.);
    vec2 shortWeight=usePTGI()?vec2(.5,2.1):vec2(1.,4.1);
    float h=0.;
    if(detail.x>.001)h+=shortWeight.x*detail.x*(noise2(vec2(2.*a.x,1.2*a.y+2.1*a.x))-.5);
    if(detail.y>.001)h+=shortWeight.y*detail.y*(noise2(vec2(2.*b.x,1.4*b.y-2.1*b.x))-.5);
    h+=17.25*(noise2(vec2(c.x,.75*c.y+1.1*c.x))-.5);
    h+=15.25*(noise2(vec2(d.x,.75*d.y-1.7*d.x))-.5);
    h+=29.25*(foldedWater(noise2(vec2(e.x,.8*e.y-1.7*e.x)))-.5);
    h+=15.25*(foldedWater(noise2(vec2(f.x,.8*f.y+1.7*f.x)))-.5);
    return .5+h/(usePTGI()?80.1:82.1);
}
vec2 oceanSlope(vec2 x,float height,vec3 dir,float t,float dist){
    bool fine=usePTGI();
    float span=fine?.04:.13;
    float amplitude=fine?.20:.75;
    float tick=t*(.9*64.);
    vec2 freq=vec2(-1.,1.)*(fine?12.8:3.2);
    vec2 p=freq*(x-height*(fine?.5:1.))+.5;
    float footprint=dist*1.35/(max(360.,ScreenSize.y)*max(.16,abs(dir.y)));
    // Estimate a pixel footprint analytically, including in the divergent
    // reflection pass. Suppress unresolved layers before sampling them.
    vec2 detail=(1.-smoothstep(vec2(.12),vec2(.94),footprint*freq.y*vec2(2.,.92)))*solWaves.y;
    float relief=amplitude*solLiquid.x*(1.-(.49+.17*daylight())*solOptics.z*solSun.z);
    // One bounded parallax correction keeps crests in front of troughs.
    // The full horizon march in the originals is too long for both passes.
    if(footprint<.31 && relief>.001){
        float h=oceanHeight(p,tick,detail);
        p+=freq*dir.xz*(.5-h)*relief*(fine?.6:1.)*(1.-smoothstep(.08,.31,footprint))
             /max(.29,abs(dir.y));
    }
    vec2 stepUV=span*freq;
    p-=.5*stepUV;
    float mid=oceanHeight(p,tick,detail);
    vec2 edge=vec2(oceanHeight(p+vec2(stepUV.x,0.),tick,detail),
                   oceanHeight(p+vec2(0.,stepUV.y),tick,detail));
    float attenuation=1./(1.+footprint*(fine?10.:2.1));
    return (mid-edge)*(.20*relief/span)*attenuation;
}

// Rolling open water. Each train has a narrow crest and a broad trough, and
// drags the shorter trains towards its own crest, so ripples bunch up on the
// ridges as they do in wind. Returns the height in 0..1 and its gradient.
vec3 rollingSea(vec2 p,float t,int trains,float footprint){
    float k=.92,w=1.,sum=0.,h=0.;
    vec2 g=vec2(0.);
    for(int i=0;i<17;i++){
        if(i>=trains)break;
        // Spread the trains about the wind instead of over all directions.
        float turn=.62+1.75*sin(float(i)*2.399+.6);
        vec2 dir=vec2(cos(turn),sin(turn));
        float phase=dot(dir,p)*k-t*1.55*sqrt(k)+float(i)*1.93;
        float crest=exp(sin(phase)-1.);
        float rise=crest*cos(phase);
        float seen=w*(1.-smoothstep(.55,2.2,k*footprint));
        h+=seen*crest+(w-seen)*.466;
        g+=seen*rise*k*dir;
        p-=dir*rise*w*.42;
        sum+=w;
        k*=1.215;
        w*=.80;
    }
    return vec3(h,g)/sum;
}
// Follow the view ray down to the first crest it meets. Near crests then
// cover the troughs behind them and leave a dark edge, without extra geometry.
vec2 rollingSlope(vec2 x,vec3 dir,float t,float dist,float shelter){
    float relief=1.70*solLiquid.x*(1.-.30*solOptics.z*solSun.z)*shelter;
    if(relief<.004)return vec2(0.);
    float footprint=dist*1.35/(max(360.,ScreenSize.y)*max(.10,abs(dir.y)));
    float near=(1.-smoothstep(26.,58.,dist))*smoothstep(.0,.03,-dir.y);
    if(near>.001){
        // Bound the walk at grazing angles so distant water stays stable.
        vec2 span=dir.xz/max(.085,-dir.y)*relief*near*.70;
        float s=.0,before=0.,gap=0.;
        for(int i=1;i<=12;i++){
            s=float(i)/12.;
            gap=rollingSea(x+span*s,t,6,footprint).x-(1.-s);
            if(gap>0.)break;
            before=gap;
        }
        s-=(gap>0.?gap/max(.0001,gap-before):0.)/12.;
        x+=span*s;
    }
    vec2 g=rollingSea(x,t,17,footprint).yz;
    // Keep some roughness far out. It breaks the horizon and lamps into
    // short vertical glints instead of a clean mirror.
    return -g*relief*(1.+.55*smoothstep(18.,70.,dist));
}

vec2 waves(vec2 x,float height,vec3 dir){
    float t=solClock.x*solWaves.x;
    vec2 rel=x-vec2(CameraBlockPos.xz)+CameraOffset.xz;
    float dist=length(rel);
    vec3 swell=solSwell(x,t)*solOcean.w;
    vec2 area=x-solOrigin.xy;
    uint cell=solCell(area);
    float local=surveyFade(area);
    float rain=(cell>>30u)!=0u?1.-solSun.z:0.;
    vec2 drops=rain>0.?rainSlope(x,dist)*local:vec2(0.);
    float shelter=mix(1.,.79+.21*smoothstep(.0,3.8,waterDepth(area)),local);
    // The rolling surface serves the Solstice and PTGI styles. Renewed keeps
    // the earlier, flatter river. Sheltered shallows stay calm and clear.
    if(!useRenewed()){
        float open=mix(1.,.34+.66*smoothstep(.8,5.,waterDepth(area)),local);
        vec2 sea=rollingSlope(x,dir,t,dist,open*(1.+.34*rain));
        return sea+swell.xy*.55*shelter+drops;
    }
    if(solStyle.x>.005){
        vec2 g=oceanSlope(x,floor(height)+.875,dir,t,dist);
        return (swell.xy+g*(1.15+.37*rain+.42*nightSky()))*shelter+drops;
    }
    float chop=solWaves.y*(1.+3.6*swell.z);
    float gust=noise2(x*.153-vec2(.078,.046)*t);
    vec2 p=x+vec2(.36*gust,.29*noise2(x*.34+.085*t))+.88*swell.xy;
    // Gradually remove subpixel ripples at oblique angles.
    float stretch=800./max(360.,ScreenSize.y);
    float farFade=1.-smoothstep(24.,94.,dist*stretch);
    float fine=1.-smoothstep(6.,29.,dist*stretch);
    vec2 g=windSlope(p,vec2(.8,.6),vec2(.81,.37),vec2(.69,.06),t,.08)*.088;
    g+=windSlope(p+7.,vec2(.351,-.936),vec2(1.63,.66),vec2(.84,-.16),t,.19)*.064;
    g+=windSlope(p,vec2(.957,.29),vec2(2.94,1.08),vec2(1.22,.13),t,.78)*(.037+.027*chop);
    if(fine>0. && chop>.001){
        // Bend the shorter crests with the long, travelling wave train.
        p+=.16*g;
        vec2 cap=windSlope(p,vec2(.64,.768),vec2(5.6,2.1),vec2(1.52,-.1),t,.91)*.042;
        cap+=windSlope(p,vec2(.979,-.204),vec2(10.3,4.7),vec2(2.14,.32),t,.62)*.026;
        cap+=windSlope(p,vec2(.48,.877),vec2(17.5,6.6),vec2(2.54,-.54),t,.08)*.014;
        cap+=windSlope(p,vec2(.92,.39),vec2(26.3,15.7),vec2(3.34,.26),t,.3)*.007;
        g+=cap*fine*chop*(1.+1.16*solOptics.z*solSun.z);
    }
    vec2 slope=swell.xy+g*(1.-.76*solOptics.z*solSun.z)*solLiquid.x*(.47+.72*gust+.29*rain*local);
    return slope*(.21+.79*farFade)*shelter+drops;
}

vec3 waterNormal(vec2 slope,vec3 dir){
    // Avoid reflecting the underside of an adjacent crest at grazing incidence.
    vec2 toward=dir.xz/max(length(dir.xz),.001);
    float limit=max(.006,abs(dir.y)*.45);
    float a=dot(toward,slope);
    slope-=toward*max(0.,a-limit*.56)*smoothstep(.4*limit,limit,a);
    return normalize(vec3(slope.x,1.,slope.y));
}
// Reduce the broad sky veil over shallow beds. Keep the grazing mirror.
float riverReflection(float cosine,float depth){
    float bed=1.-smoothstep(2.,11.,depth);
    float cover=usePTGI()?.34:(useRenewed()?.38:.45);
    float reveal=solOptics.y*(cover+.37*bed)*smoothstep(.045,.38,cosine)*solSun.z;
    return 1.-reveal*(1.-.85*nightSky());
}
float waterFresnel(float c){
    // Dielectric average of s and p polarization, index of refraction 1.333.
    float ct=sqrt(max(.0,1.-.5627*(1.-c*c)));
    float a=(c-1.333*ct)/(c+1.333*ct);
    float b=(ct-1.333*c)/(ct+1.333*c);
    return .5*(a*a+b*b);
}
// Advect converging wave fronts down the refracted solar direction.
vec2 refractedSun(){
    vec3 ray=refract(-sunDir(),vec3(0.,1.,0.),.7502);
    return ray.xz/max(.33,-ray.y);
}
// Sunlight focused by the surface falls on the bed as a web of thin, bright
// filaments. The web is the set of points equally far from two drifting
// crests. It is bent by the slower swell so that no cell keeps its shape.
float causticWeb(vec2 p,float t,float width){
    vec2 cell=floor(p),f=p-cell;
    float a=9.,b=9.;
    for(int j=-1;j<=1;j++)for(int i=-1;i<=1;i++){
        vec2 o=vec2(i,j);
        float h=solHash(cell+o),k=solHash(cell+o+vec2(37.2,11.8));
        vec2 r=o+.5+.40*sin(t*(.72+.55*h)+6.2832*vec2(h,k))-f;
        float d=dot(r,r);
        if(d<a){b=a;a=d;}else b=min(b,d);
    }
    float gap=(sqrt(b)-sqrt(a))/width;
    return 1./(1.+gap*gap*(1.+gap));
}
float causticField(vec2 p,float depth){
    float t=solClock.x*solWaves.x;
    vec2 at=p-depth*refractedSun();
    vec2 lens=vec2(noise2(at*.76-vec2(.22,-.13)*t),noise2(at*1.07+t*.19+17.));
    vec2 st=(at+.62*lens)*1.18;
    st+=.13*sin(st.yx*3.1+vec2(.94,-.68)*t+4.*lens);
    // Shallow water is still out of focus. Lines are crispest at about
    // two blocks and spread out again on the way down.
    float blur=sat(solWaves.w*(.10+.55*lens.x)+.045*depth+.20*(1.-smoothstep(.1,1.2,depth)));
    float width=mix(.050,.24,blur);
    float web=causticWeb(st,t,width);
    web*=.42+1.05*causticWeb(mat2(.8,.6,-.6,.8)*st*.63+4.7,t*.81,.34);
    float drift=.36+.64*smoothstep(.22,.78,noise2(at*.31+.09*t)+.18*lens.y);
    return web*drift*mix(1.,.42,blur)*exp(-depth*.135);
}
float waterDepth(vec2 p){
    vec2 k=floor(p-.5)+.5;
    vec2 f=smoothstep(vec2(0.),vec2(1.),fract(p-.5));
    float a=mix(float(waterBlocks(solCell(k))),float(waterBlocks(solCell(k+vec2(1,0)))),f.x);
    float b=mix(float(waterBlocks(solCell(k+vec2(0,1)))),float(waterBlocks(solCell(k+1.))),f.x);
    float dep=mix(a,b,f.y);
    if((waterBlocks(solCell(p)))==0u)dep=3.;
    return mix(dep,5.,smoothstep(27.,39.,max(abs(p.x-40.),abs(p.y-40.))));
}

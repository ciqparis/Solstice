#version 330
#extension GL_ARB_separate_shader_objects : require
// SOLSTICE
// This pass runs twice. The first run gathers indirect light for a coarse
// grid of points and integrates the light shafts above it. The second run
// reads that target back and smooths the light along each surface.
uniform sampler2D CloudMapSampler;
uniform sampler2D InSampler;
uniform sampler2D DepthSampler;
layout(location=0) in vec2 texCoord;
layout(location=0) out vec4 fragColor;
float depthAt(vec2 uv){return texture(DepthSampler,uv).r;}
// WATER
// INDIRECT
// Integrate illuminated aerosol in four distance intervals. The world
// pass truncates the result at scene depth so it can be filtered without
// a discontinuity at the edge of every branch.
vec4 lightShafts(vec2 uv0){
    if(solOrigin.z>.5 || solSun.y<=.065 || solSun.z<.02 ||
       solAir.z<.001 || solVolume.y<.001 || solSkyLook.w*solAir.y*solVolume.x<.0001)return vec4(0.);
    vec3 d=normalize((solInv*vec4(uv0*2.-1.,.000001,1.)).xyz);
    vec3 eye=vec3(CameraBlockPos)-CameraOffset;
    vec2 start=(cloudPlane(eye)-lightCenter())/cloudWidth;
    vec2 stepUV=cloudPlane(d)/cloudWidth;
    float base=cloudBase();
    if(eye.y>base+20. || d.y<-.42)return vec4(0.);
    float jitter=.40+.2*solHash(gl_FragCoord.xy);
    vec4 lit=vec4(0.);
    int n=6+int(10.*solVolume.x);
    float begin=0.;
    const vec4 ends=vec4(55.,126.,220.,340.);
    for(int band=0;band<4;band++){
        float width=ends[band]-begin;
        float sum=0.;
        for(int i=0;i<16;i++){
            if(i>=n)break;
            float t=begin+width*(float(i)+jitter)/float(n);
            float y=eye.y+d.y*t;
            if(y>base+13. || y<36.)break;
            vec2 uv=start+t*stepUV;
            float edge=1.-smoothstep(.415,.497,max(abs(uv.x),abs(uv.y)));
            vec3 tr=textureLod(CloudMapSampler,.5+clamp(uv,vec2(-.49),vec2(.49)),0.).rgb;
            float sun=tr.g*tr.b*mix(tr.r,1.,smoothstep(lowBase(),lowBase()+lowSpan(),y));
            float air=smoothstep(38.,64.,y)*(1.-smoothstep(base-19.,base+13.,y));
            sum+=edge*air*sun;
        }
        lit[band]=sum/float(n);
        begin=ends[band];
    }
    return lit;
}

const float TAU=6.2831853;
const vec3 GREY=vec3(.2125,.7154,.0721);
// Sixteen offsets on a 4x4 tile. The smoothing covers exactly one tile, so
// neighbours complete each other's set of directions.
float orderAt(ivec2 p){
    const float O[16]=float[16](0.,8.,2.,10.,12.,4.,14.,6.,3.,11.,1.,9.,15.,7.,13.,5.);
    return O[(p.x&3)+4*(p.y&3)];
}
// The sun's depth map is a list of all surfaces the sun shines on, also of
// those behind the camera or inside a room. Treat its texels as small lamps
// and add up what they send to this point.
vec3 sunlitGround(vec3 rel,vec3 m,vec3 n,float turn,float shift,vec3 sunE){
    vec2 L=solMapSun.xy;
    vec3 s=lightSpace(m+n*.06),origin=m-rel;
    uint own=solCell((m+n*.3).xz);
    bool roofed=solidTop(own)>m.y+n.y*.3+.6 && !foliage(own);
    vec3 sum=vec3(0.);
    const int COUNT=16;
    const float REACH=11.;
    for(int i=0;i<COUNT;i++){
        // Dense near the point, where most of the light comes from.
        float t=(float(i)+shift)/float(COUNT);
        float a=TAU*fract(turn+.6180340*float(i));
        vec2 uv=s.xy+vec2(cos(a)*3.,sin(a))*REACH*t;
        if(uv.x<1. || uv.x>191. || uv.y<.0 || uv.y>79.99)continue;
        vec2 hit=caster(uv);
        if(hit.x<-62.)continue;
        float u=(floor(uv.x)-95.5)/3.-solMapSun.w;
        vec2 q=vec2(L.y*u+L.x*hit.x,L.y*hit.x-L.x*u),e=abs(q-floor(q+.5));
        vec3 at=vec3(q+vec2(40.,solMapSun.z),uv.y);
        vec3 face=e.y<=e.x?vec3(0.,1.,0.):vec3(L.x<0.?-1.:1.,0.,0.);
        vec3 way=at-m;
        float r2=dot(way,way);
        way*=inversesqrt(max(r2,1.e-4));
        float leaves=dot(n,way),enters=-dot(face,way);
        uint cell=solCell((at-face*.4).xz);
        float under=solidTop(cell)-at.y;
        // Colour from the screen where the patch is in view, else from the map.
        vec3 tint=vec3((cell>>10u)&31u,(cell>>15u)&31u,(cell>>20u)&31u)*(1./31.);
        tint*=tint*.66;
        if(foliage(cell))tint=vec3(.085,.165,.036);
        if(waterBlocks(cell)>0u)tint*=vec3(.12,.34,.38);
        if(under>.6)tint=vec3(.27,.22,.155);
        float seen=0.;
        vec4 clip=solVP*vec4(at+face*.03-origin,1.);
        if(clip.w>.1){
            vec2 st=clip.xy/clip.w*.5+.5;
            float rim=min(min(st.x,1.-st.x),min(st.y,1.-st.y));
            if(rim>0. && abs(viewDepth(depthAt(st))-clip.w)<.22+.02*clip.w){
                vec4 there=texture(InSampler,st);
                float e2=readEnergy(there.a);
                seen=smoothstep(.0,.07,rim);
                if(e2>0.)tint=mix(tint,min(there.rgb*there.rgb/max(e2,.02),vec3(.9)),seen);
            }
        }
        // In a closed room, light from outdoors counts only as far as the
        // ground outside can be seen from here.
        float open=roofed && under<.6?seen*.8:1.;
        float area=TAU*REACH*REACH*t/float(COUNT);
        float form=max(0.,leaves)*max(0.,enters)*area/(3.14159*(r2+.22));
        // Light that has bounced around the room once more.
        float again=roofed && under>.6?area/(12.566*(r2+7.)):0.;
        sum+=tint*(min(form,.30)*open+again);
    }
    return sum*sunE*(roofed?1.:1.25);
}
// Share of the sky above the horizon of the height map, for open ground
// and outer walls. One value stands for the whole dome.
float openSky(vec3 m,vec3 n,float turn,float shift){
    if(n.y<-.3)return 1.;
    vec3 from=m+n*.3;
    uint own=solCell(from.xz);
    if(own==0u || solidTop(own)>from.y+.45)return 1.;
    float sum=0.,whole=0.;
    for(int k=0;k<4;k++){
        float a=TAU*(float(k)+turn)*.25;
        vec2 dir=vec2(cos(a),sin(a));
        float across=dot(n.xz,dir),high=0.;
        float r=.9+.5*shift;
        for(int j=0;j<5;j++){
            uint cell=solCell(from.xz+dir*r);
            if(cell==0u)break;
            float rise=(solidTop(cell)-m.y)/r;
            high=max(high,foliage(cell)?rise*.62:rise);
            r*=1.85;
        }
        float slant=inversesqrt(1.+high*high),angle=1.5707963-atan(high);
        sum+=max(0.,.5*n.y*slant*slant+.5*across*(angle-high*slant*slant));
        whole+=max(0.,.5*n.y+.7853982*across);
    }
    return sat(sum/max(.05,whole));
}
int bitsIn(uint v){
    v-=(v>>1u)&0x55555555u;
    v=(v&0x33333333u)+((v>>2u)&0x33333333u);
    return int((((v+(v>>4u))&0x0f0f0f0fu)*0x01010101u)>>24u);
}
// Nearby surfaces on the screen. Each sample covers a few of 32 directions
// in a slice through the hemisphere. Its light counts once, for directions
// that nothing closer has covered. Returns light, and near cover in alpha.
vec4 nearSurfaces(vec2 uv,vec3 p,vec3 n,float dist,float turn,float shift,vec3 origin,vec3 dimE){
    const float REACH=7.;
    vec3 right=vec3(solVP[0][0],solVP[1][0],solVP[2][0]),up=vec3(solVP[0][1],solVP[1][1],solVP[2][1]);
    float scale=length(up);
    vec3 view=-p/dist;
    float span=min(REACH*FIELD.y*.5*scale/dist,.44*FIELD.y);
    if(span<2.)return vec4(0.);
    right=normalize(right);up/=scale;
    vec3 light=vec3(0.);
    float cover=0.,total=0.;
    bool day=solSun.y>.02;
    for(int k=0;k<2;k++){
        float a=1.5707963*(float(k)+turn);
        vec2 w=vec2(cos(a),sin(a));
        vec3 tangent=right*w.x+up*w.y;
        tangent=normalize(tangent-view*dot(tangent,view));
        vec2 slice=vec2(dot(n,tangent),dot(n,view));
        float share=length(slice);
        slice/=max(1.e-4,share);
        uint seen=0u,close=0u;
        for(int side=-1;side<=1;side+=2)for(int j=0;j<6;j++){
            float t=(float(j)+shift)/6.;
            vec2 st=uv+float(side)*w*(1.1+span*t*t)/FIELD;
            if(min(st.x,st.y)<0. || max(st.x,st.y)>1.)break;
            st=onPixel(st);
            float z=depthAt(st);
            if(z<1.e-7)continue;
            vec3 q=positionAt(st,z),d=q-p;
            float len=length(d);
            if(len>REACH || len<.02)continue;
            vec2 f=vec2(dot(d,tangent),dot(d,view));
            vec2 b=f-vec2(0.,1.);
            f/=max(1.e-4,length(f));b/=max(1.e-4,length(b));
            float s1=f.x*slice.y-f.y*slice.x,c1=dot(f,slice);
            float s2=b.x*slice.y-b.y*slice.x,c2=dot(b,slice);
            float x1=c1>.02?.5+.5*s1:step(0.,s1),x2=c2>.0?.5+.5*s2:step(0.,s2);
            int lo=int(min(x1,x2)*32.+.5),hi=int(max(x1,x2)*32.+.5);
            if(hi<=lo)continue;
            uint mask=(hi-lo>=32?0xffffffffu:((1u<<uint(hi-lo))-1u))<<uint(lo);
            uint fresh=mask&~seen;
            seen|=mask;
            float fade=1.-len/REACH;
            if(len<2.4 && len<.4+.35*dist+2.)close|=mask;
            if(fresh==0u)continue;
            vec4 there=texture(InSampler,st);
            vec3 sent=there.rgb*there.rgb;
            if(day){
                // Sunlit surfaces are counted from the sun's map already.
                vec3 mq=q+origin;
                float lit=lightSample(mq+sunDir()*.22)*surveyFade(mq.xz);
                float e=readEnergy(there.a);
                sent*=mix(1.,min(1.,dot(dimE,GREY)*1.3/max(.02,e>0.?e:1.)),lit);
            }
            light+=sent*(share*float(bitsIn(fresh))*(1./32.)*fade*(2.-fade));
        }
        cover+=share*float(bitsIn(close))*(1./32.);
        total+=share;
    }
    return vec4(light,cover)/max(.05,total);
}
vec4 gatherLight(ivec2 px){
    vec2 uv=onPixel((vec2(px)+.5)/FIELD);
    float z=depthAt(uv);
    if(z<1.e-7)return vec4(0.,0.,0.,1.);
    vec3 p=positionAt(uv,z);
    float dist=length(p);
    if(dist>90. || solBounce.y+solLighting.z<.001)return vec4(0.,0.,0.,1.);
    vec3 n=sceneNormal(p,uv);
    if(thinPlant(n))n=vec3(0.,1.,0.);
    vec3 m=mapPosition(p);
    float order=orderAt(px),turn=(order+solHash(gl_FragCoord.xy+5.3))/16.,shift=(mod(order*7.+3.,16.)+solHash(gl_FragCoord.yx+11.9))/16.;
    vec3 lit,dim;
    groundLight(lit,dim);
    vec4 near=nearSurfaces(uv,p,n,dist,turn,shift,m-p,dim*dim);
    vec3 light=near.rgb;
    float local=surveyFade(m.xz)*(1.-smoothstep(20.,28.,abs(m.y-solMapSun.z)));
    if(solSun.y>.02 && solSun.z>.05 && local>.01)
        light+=sunlitGround(p,m,n,turn,shift,sunEnergy(lit,dim))*local;
    float sky=mix(1.,openSky(m,n,turn,shift),local);
    float fade=1.-smoothstep(60.,90.,dist);
    return vec4(codeBounce(light*fade),mix(1.,(1.-.55*near.a)*sky,fade));
}
// Average along the surface. The tent gives each of the sixteen offsets
// in a tile the same total weight, so their pattern cancels out.
vec4 smoothLight(ivec2 px){
    vec2 uv=onPixel((vec2(px)+.5)/FIELD);
    vec4 centre=texelFetch(CloudMapSampler,px,0);
    float z=depthAt(uv);
    if(z<1.e-7)return centre;
    vec3 p=positionAt(uv,z),n=sceneNormal(p,uv);
    float dist=length(p),width=.035+.0045*dist;
    vec3 light=vec3(0.);
    float open=0.,total=0.;
    for(int y=-3;y<=3;y++)for(int x=-3;x<=3;x++){
        ivec2 q=px+ivec2(x,y);
        if(q.x<0 || q.y<0 || q.x>=int(FIELD.x) || q.y>=int(FIELD.y))continue;
        vec2 st=onPixel((vec2(q)+.5)/FIELD);
        float zq=depthAt(st);
        if(zq<1.e-7)continue;
        float off=abs(dot(positionAt(st,zq)-p,n))/width;
        float w=float((4-abs(x))*(4-abs(y)))*(1./16.)*max(0.,1.-off*off);
        if(w<.001)continue;
        vec4 s=texelFetch(CloudMapSampler,q,0);
        light+=w*readBounce(s.rgb);open+=w*s.a;total+=w;
    }
    if(total<.01)return centre;
    float grain=(solHash(gl_FragCoord.xy)-.5)/255.;
    return vec4(codeBounce(light/total)+grain,open/total+grain);
}
void main(){
    fragColor=vec4(0.);
    if(solSun.w<.5)return;
    ivec2 px=ivec2(gl_FragCoord.xy);
    bool second=textureSize(CloudMapSampler,0).x>500;
    if(px.y>=int(FIELD.y)){
        px.y-=int(FIELD.y);
        if(px.x>=512 || px.y>=320)return;
        fragColor=second?texelFetch(CloudMapSampler,ivec2(gl_FragCoord.xy),0):lightShafts((vec2(px)+.5)/vec2(512.,320.));
        return;
    }
    if(solOrigin.z>.5){fragColor=vec4(0.,0.,0.,1.);return;}
    fragColor=second?smoothLight(px):gatherLight(px);
}

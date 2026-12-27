#version 330
#extension GL_ARB_separate_shader_objects : require
// SOLSTICE
// COLOR
uniform sampler2D InSampler;
uniform sampler2D DepthSampler;
layout(location=0) in vec2 texCoord;
layout(location=0) out vec4 fragColor;

// Stable, symmetric local filter. Water samples never borrow bank pixels.
// Elsewhere, limit high-frequency enhancement at silhouettes and on noise.
vec4 reconstruct(vec2 uv,vec4 center){
    vec2 px=1./ScreenSize;
    vec3 avg=vec3(0.),lo=center.rgb,hi=center.rgb;
    bool water=center.a>.001 && center.a<.24;
    float weight=0.;
    for(int i=0;i<4;i++){
        vec2 off=vec2((i&1)==0?-.75:.75,(i&2)==0?-.75:.75);
        vec4 s=texture(InSampler,uv+off*px);
        float w=water?step(.001,s.a)*(1.-step(.25,s.a)):1.;
        avg+=w*s.rgb;
        weight+=w;
        lo=min(lo,s.rgb);hi=max(hi,s.rgb);
    }
    avg/=max(weight,1.);
    if(water){
        center.rgb=mix(center.rgb,avg,.62*smoothstep(.0,.18,center.a)*step(.5,weight));
    }else{
        float span=luma(hi-lo);
        float clarity=solGrade.w*(1.-.90*solGlass.x*openDay())*smoothstep(.007,.045,span)*(1.-smoothstep(.10,.295,span));
        vec3 detail=clamp(center.rgb-avg,vec3(-.021),vec3(.021));
        center.rgb=clamp(center.rgb+.80*detail*clarity,lo-.005,hi+.005);
        center.rgb=mix(center.rgb,avg,.18*smoothstep(.18,.48,span));
    }
    return center;
}
float inverseRange(vec2 uv){
    float z=texture(DepthSampler,uv).r;
    vec4 pos=solInv*vec4(uv*2.-1.,z,1.);
    return clamp(pos.w/max(.001,length(pos.xyz)),0.,2.);
}
// Reproject the current point, without temporal colour history. Sky uses
// the rotation only. Disocclusions are rejected in reverse-Z depth.
vec2 shutter(vec2 uv) {
    if(solOptics.x<=.001)return vec2(0.);
    float z=texture(DepthSampler,uv).r;
    vec4 point=solInv*vec4(uv*2.-1.,z,1.);
    if(z<1.e-7)point.w=0.;
    vec4 old=solPrevious*point;
    if(old.w<.001)return vec2(0.);
    vec2 delta=(.5+.5*old.xy/old.w-uv)*ScreenSize;
    float speed=length(delta);
    float pixels=min(44.*ScreenSize.y/800.,speed)*solOptics.x;
    return delta*(pixels*smoothstep(.55,1.6,pixels)/max(speed,.01))/ScreenSize;
}
vec4 motion(vec4 center,vec2 span){
    if(dot(span,span)<1.e-12)return center;
    float z=texture(DepthSampler,texCoord).r;
    float weight=1.;
    vec3 sum=toLinear(center);
    for(int i=-5;i<=5;i++){
        if(i==0)continue;
        float t=float(i)*.1;
        vec2 st=texCoord+span*t;
        if(any(lessThan(st,vec2(0.)))||any(greaterThan(st,vec2(1.))))continue;
        float other=texture(DepthSampler,st).r;
        float gate=1.-smoothstep(.06,.32,abs(z-other)/max(1.e-7,max(z,other)));
        float w=gate*(1.-1.4*t*t);
        sum+=w*toLinear(texture(InSampler,st));weight+=w;
    }
    return vec4(packScene(sum/weight),0.);
}
void main(){
    vec4 raw=texture(InSampler,texCoord);
    if(solSun.w<.5){fragColor=raw;return;}
    raw=reconstruct(texCoord,raw);
    vec2 span=shutter(texCoord);
    if(solLens.w<.001){fragColor=motion(raw,span);return;}
    // Optional thin-lens focus. Use a five-sample median to avoid locking
    // onto small gaps in leaves. Circle of confusion uses inverse distance.
    vec2 t=vec2(.007,0.);
    float a=inverseRange(vec2(.5)+t),b=inverseRange(vec2(.5)-t);
    float c=inverseRange(vec2(.5)+t.yx),d=inverseRange(vec2(.5)-t.yx);
    float lower=max(min(a,b),min(c,d)),upper=min(max(a,b),max(c,d));
    float focus=clamp(inverseRange(vec2(.5)),min(lower,upper),max(lower,upper));
    float here=inverseRange(texCoord);
    float radius=solLens.w*min(17.,abs(here-focus)*83.)*ScreenSize.y/800.;
    if(radius<.65){fragColor=motion(raw,span);return;}
    vec3 sum=toLinear(raw);
    float weight=1.;
    vec2 dir=vec2(.944,.33);
    for(int i=0;i<28;i++){
        float r=sqrt((float(i)+.5)/28.);
        vec2 uv=texCoord+radius*dir*r/ScreenSize+span*(fract(.382*float(i))-.5);
        dir=mat2(-.73737,.67549,-.67549,-.73737)*dir;
        float z=inverseRange(uv);
        float gate=1.-smoothstep(.014,.13,abs(z-here)/(1.+here));
        float w=gate*(1.-.29*smoothstep(.75,1.,r));
        sum+=w*toLinear(texture(InSampler,uv));weight+=w;
    }
    vec3 blurred=mix(toLinear(motion(raw,span)),sum/weight,smoothstep(.65,2.1,radius));
    fragColor=vec4(packScene(blurred),0.);
}

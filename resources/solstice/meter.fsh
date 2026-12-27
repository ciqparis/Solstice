#version 330
#extension GL_ARB_separate_shader_objects : require
// SOLSTICE
// COLOR
uniform sampler2D InSampler;
uniform sampler2D WeatherSampler;
layout(location=0) in vec2 texCoord;
layout(location=0) out vec4 fragColor;

// This pass runs once per frame on a single texel. The wide bloom alpha
// stores local mean log luminance. Use soft center weighting for exposure.
float averageLog(){
    float sum=0.,total=0.;
    for(int j=0;j<12;j++)for(int i=0;i<20;i++){
        vec2 st=(vec2(i,j)+.5)/vec2(20.,12.);
        vec2 xy=st*2.-1.;
        vec2 w=1.-xy*xy;
        float weight=.22+w.x*w.x*w.y*w.y;
        sum+=texture(InSampler,st).a*weight;
        total+=weight;
    }
    return sum/total;
}
float sunVisibility(){
    vec4 clip=solVP*vec4(sunDir(),0.);
    if(clip.w<=.001 || solSun.y<-.05 || solOrigin.z>.5 || solLens.y<.001)return 0.;
    vec2 uv=clip.xy/clip.w*.5+.5;
    float border=min(min(uv.x,1.-uv.x),min(uv.y,1.-uv.y));
    if(border<=0.)return 0.;
    vec2 dir=vec2(1.,0.);
    float v=0.;
    for(int i=0;i<24;i++){
        float r=sqrt((float(i)+.5)/24.);
        vec4 s=texture(WeatherSampler,uv+dir*vec2(ScreenSize.y/ScreenSize.x,1.)*.014*r);
        float source=luma(unpackScene(s.rgb))/max(.05,solRain.z);
        v+=(1.-s.a)*smoothstep(.94,1.71,source);
        dir=mat2(-.73737,.67549,-.67549,-.73737)*dir;
    }
    float low=1.-smoothstep(.0,.49,solSun.y);
    float haze=exp(-solAir.x*(.10+.59*low)*solMist.z*(1.+rainfall()));
    return v/24.*haze*smoothstep(.0,.082,border)*solSun.z*smoothstep(-.05,.05,solSun.y);
}
void main(){
    float logY=averageLog()*10.-8.;
    float target=mix(-4.42,-2.62,daylight());
    float ev=clamp((target-logY)*.45,-.66,1.32);
    fragColor=vec4(.25+.5*ev/2.,sunVisibility(),0.,1.);
}

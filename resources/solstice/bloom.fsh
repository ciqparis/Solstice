#version 330
#extension GL_ARB_separate_shader_objects : require
// SOLSTICE
// COLOR
uniform sampler2D InSampler;
layout(location=0) in vec2 texCoord;
layout(location=0) out vec4 fragColor;

vec4 highlight(vec2 uv){
    vec4 s=texture(InSampler,uv);
    vec3 L=toLinear(s);
    float y=luma(L);
    float signal=mix(y,max(max(L.r,L.g),L.b),.25);
    float lamp=smoothstep(.31,.82,s.a);
    float knee=smoothstep(.49,1.31,signal);
    float weight=.066*knee+.22*max(0.,signal-.76)/max(.01,signal);
    weight+=lamp*.52;
    // Meter perceptual brightness separately so torch cores cannot set
    // exposure for the entire view. RGB divides by three for headroom.
    return vec4(min(vec3(1.),L*(weight/3.)),clamp((log2(.0039+y)+8.)*.1,0.,1.));
}
void main(){
    vec2 px=.67/vec2(640.,400.);
    vec2 a=vec2(px.x,px.y),b=vec2(-px.x,px.y);
    vec4 v=highlight(texCoord)*4.;
    v+=highlight(texCoord+a)+highlight(texCoord-a)+highlight(texCoord+b)+highlight(texCoord-b);
    v+=highlight(texCoord+vec2(px.x,0.))+highlight(texCoord-vec2(px.x,0.));
    v+=highlight(texCoord+vec2(0.,px.y))+highlight(texCoord-vec2(0.,px.y));
    v/=12.;
    fragColor=vec4(sqrt(v.rgb),v.a);
}

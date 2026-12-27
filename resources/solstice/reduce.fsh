#version 330
#extension GL_ARB_separate_shader_objects : require
uniform sampler2D InSampler;
layout(location=0) in vec2 texCoord;
layout(location=0) out vec4 fragColor;
vec4 tap(vec2 p){
    vec4 s=texture(InSampler,p);
    return vec4(s.rgb*s.rgb,s.a);
}
void main(){
    vec2 t=1./vec2(textureSize(InSampler,0));
    // Overlapping tents keep a subpixel highlight stable between levels.
    vec4 s=tap(texCoord)*.125;
    for(int i=0;i<4;i++){
        vec2 dir=vec2((i&1)==0?1.:-1.,(i&2)==0?1.:-1.);
        s+=tap(texCoord+dir*t)*.125;
        s+=tap(texCoord+dir*t*2.)*.03125;
        s+=tap(texCoord+dir*t*((i&1)==(i>>1)?vec2(2.,0.):vec2(0.,2.)))*.0625;
    }
    fragColor=vec4(sqrt(s.rgb),s.a);
}

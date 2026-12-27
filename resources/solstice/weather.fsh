#version 330
#extension GL_ARB_separate_shader_objects : require
#define SOL_PHOTO_SKY
uniform sampler2D SkyHDRSampler;
// SOLSTICE
uniform sampler2D DepthSampler;
layout(location=0) in vec2 texCoord;
layout(location=0) out vec4 fragColor;
void main(){
    if(solSun.w<.5 || solOrigin.z>.5){fragColor=vec4(0.);return;}
    vec3 ray=normalize((solInv*vec4(texCoord*2.-1.,.000001,1.)).xyz);
    vec3 c=atmosphere(ray,true);
    fragColor=vec4(c/(1.+.38*c)+dither8(),texture(DepthSampler,texCoord).r>1e-7?1.:deckOpacity*.97);
}

#version 330
#extension GL_ARB_separate_shader_objects : require
// SOLSTICE
// COLOR
uniform sampler2D InSampler;
layout(location=0) in vec2 texCoord;
layout(location=0) out vec4 fragColor;

// Scattered light from a diffusion filter includes bright midtones, well
// below the bloom knee. The output is energy, encoded for an 8-bit target.
void main(){
    if(solSun.w<.5 || solGlass.y<.001){fragColor=vec4(0.);return;}
    vec2 stepUV=vec2(1./640.,1./400.);
    vec3 sum=vec3(0.);
    for(int y=-2;y<=2;y++)for(int x=-2;x<=2;x++){
        vec2 d=vec2(x,y);
        vec3 L=toLinear(texture(InSampler,texCoord+d*stepUV));
        float w=float((3-abs(x))*(3-abs(y)))/81.;
        float source=smoothstep(.038,.54,luma(L));
        sum+=w*source*min(vec3(2.),L);
    }
    fragColor=vec4(sqrt(sum*.5),1.);
}

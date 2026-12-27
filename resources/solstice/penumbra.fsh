#version 330
#extension GL_ARB_separate_shader_objects : require
// SOLSTICE
layout(location=0) in vec2 texCoord;
layout(location=0) out vec4 fragColor;
// Orthographic optical depth in the plane normal to sunlight (or moonlight).
// One texel covers 1.5 blocks. Accumulate from the cloud tops downwards.
void main(){
    vec3 key=skyKey();
    fragColor=vec4(1.);
    if(solSun.w<.5 || solAir.z<=.001 || solVolume.y<=.001 || key.y<.065 || solSun.z<.01)return;
    vec2 at=lightCenter()+(texCoord-.5)*cloudWidth;
    int count=8+int(9.*solAir.w);
    float thickness=cloudSpan();
    float stride=thickness/(float(count)*key.y);
    float mass=0.;
    for(int i=0;i<17;i++){
        if(i>=count || mass>92.)break;
        float h=1.-(float(i)+.5)/float(count);
        float y=cloudBase()+h*thickness;
        vec3 world=vec3((at.x+key.x*y)/key.y,y,at.y);
        mass+=densityCloud(cloudPoint(world),h,true)*stride;
    }
    float low=0.,ice=0.;
    for(int i=0;i<7;i++){
        float h=(float(i)+.5)/7.;
        float y=lowBase()+h*lowSpan();
        low+=stratus(vec3((at.x+key.x*y)/key.y,y,at.y),h);
        y=iceBase()+h*iceSpan();
        ice+=cirrus(vec3((at.x+key.x*y)/key.y,y,at.y),h);
    }
    // Per-layer transmission lets an observer move above each shadow.
    fragColor=vec4(exp(-low*.058*lowSpan()/(7.*key.y)),
                   exp(-mass*(.041+.047*solVolume.y)),
                   exp(-ice*.007*iceSpan()/(7.*key.y)),1.);
}

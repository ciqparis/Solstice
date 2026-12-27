// The world pass stores display-like RGB in a bounded intermediate.
// Decode to scene-linear light before metering and lens integration.
const vec3 solLuma=vec3(.2125,.7154,.0721);
vec3 unpackScene(vec3 c){
    return c/max(vec3(.25),1.-.38*c);
}
vec3 toLinear(vec4 s){
    vec3 c=unpackScene(s.rgb);
    return c*c*(1.+max(0.,s.a-.31)*2.83);
}
vec3 packScene(vec3 hdr){
    vec3 c=sqrt(max(hdr,vec3(0.)));
    return c/(1.+.38*c);
}
float luma(vec3 x){return dot(x,solLuma);}

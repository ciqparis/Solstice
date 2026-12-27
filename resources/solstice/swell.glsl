// Negative height gradient in xy and the actual vertex height in z.
// Long waves share phase between geometry, the water material and SSR.
vec3 solSwell(vec2 x,float t){
    vec2 k0=vec2(.51,.81),k1=vec2(-.84,.32),k2=vec2(1.38,.49);
    vec3 phase=vec3(dot(x,k0),dot(x,k1),dot(x,k2))-t*vec3(1.72,1.51,2.13);
    vec3 amplitude=vec3(.039,.023,.013)*(1.-.62*solOptics.z*solSun.z);
    vec3 g=cos(phase)*amplitude;
    return vec3(-k0*g.x-k1*g.y-k2*g.z,dot(sin(phase),amplitude));
}

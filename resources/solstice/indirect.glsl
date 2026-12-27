// Shared by the light gather and the world pass. Both need depthAt().
vec3 positionAt(vec2 uv,float z){
    vec4 h=solInv*vec4(uv*2.-1.,max(.000001,z),1.);
    return h.xyz/max(1e-6,h.w);
}
// The last row of the inverse projection gives distance along the view axis.
float viewDepth(float z){return 1./max(1.e-6,solInv[2][3]*z+solInv[3][3]);}
vec3 sceneNormal(vec3 pos,vec2 uv){
    vec2 ux=vec2(1./ScreenSize.x,0.),uy=vec2(0.,1./ScreenSize.y);
    vec3 a=positionAt(uv+ux,depthAt(uv+ux))-pos,b=pos-positionAt(uv-ux,depthAt(uv-ux));
    vec3 c=positionAt(uv+uy,depthAt(uv+uy))-pos,d=pos-positionAt(uv-uy,depthAt(uv-uy));
    vec3 n=normalize(cross(dot(a,a)<dot(b,b)?a:b,dot(c,c)<dot(d,d)?c:d)+vec3(1e-12));
    return dot(n,pos)<0.?n:-n;
}
// Blades of grass and flowers are crossed planes. They take light like the
// ground they stand on.
bool thinPlant(vec3 n){vec3 a=abs(n);return max(a.x,max(a.y,a.z))<.90;}
// The light gather runs on a fixed grid in the lower part of its target.
const vec2 FIELD=vec2(640.,400.);
// Screen position of a grid point, moved to the centre of a real pixel.
// Between two pixels, depth and position would not belong together.
vec2 onPixel(vec2 uv){return (floor(uv*ScreenSize+.01)+.5)/ScreenSize;}

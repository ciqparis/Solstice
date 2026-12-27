vec3 positionAt(vec2 uv,float z){
    vec4 h=solInv*vec4(uv*2.-1.,max(.000001,z),1.);
    return h.xyz/max(1e-6,h.w);
}
vec3 sceneNormal(vec3 pos,vec2 uv){
    vec2 ux=vec2(1./ScreenSize.x,0.),uy=vec2(0.,1./ScreenSize.y);
    vec3 a=positionAt(uv+ux,depthAt(uv+ux))-pos,b=pos-positionAt(uv-ux,depthAt(uv-ux));
    vec3 c=positionAt(uv+uy,depthAt(uv+uy))-pos,d=pos-positionAt(uv-uy,depthAt(uv-uy));
    vec3 n=normalize(cross(dot(a,a)<dot(b,b)?a:b,dot(c,c)<dot(d,d)?c:d)+vec3(1e-12));
    return dot(n,pos)<0.?n:-n;
}
// A single diffuse bounce and ambient visibility from the same
// surface samples. Integrate near-field occlusion in world units.
vec3 diffuseGather(vec3 c,vec3 p,vec3 normal,float range){
    if(range>62. || (solLighting.z+solBounce.y)<.001)return c;
    float occ=0.;
    vec3 irradiance=vec3(0.);
    int count=solBounce.y>.65?16:9;
    vec2 disk=vec2(.722,.692);
    float pixels=clamp(ScreenSize.y*.99/max(1.,range),6.,108.);
    for(int i=0;i<16;i++){
        if(i==count)break;
        float stepR=(float(i)+.5)/float(count);
        vec2 uv=texCoord+disk*(1.55+stepR*stepR*pixels)/ScreenSize;
        disk=mat2(-.73737,.67549,-.67549,-.73737)*disk;
        if(any(lessThan(uv,vec2(0.)))||any(greaterThan(uv,vec2(1.))))continue;
        float z=depthAt(uv);
        if(z<=.0000001)continue;
        vec3 v=positionAt(uv,z)-p;
        float len=length(v);
        float cosine=sat((dot(v,normal)-.014)/max(.01,len)-.035);
        occ+=cosine*(1.-smoothstep(.085,1.52,len));
        if(solBounce.y>.0 && cosine>.0 && len<4.){
            vec3 donor=texture(InSampler,uv).rgb;
            float form=cosine*(1.-smoothstep(.15,4.,len));
            irradiance+=donor*donor*form*min(1.,len*3.5);
        }
    }
    float fade=1.-smoothstep(27.,62.,range);
    c*=1.-min(.59,occ*2.15/float(count))*solLighting.z*fade;
    vec3 light=irradiance*(2.85*solBounce.y*fade/float(count));
    return sqrt(max(c*c+light*(c+.038)*(.97-.64*c),vec3(0.)));
}

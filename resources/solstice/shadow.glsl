// Coordinates are relative to the survey origin in XZ, absolute in Y.
vec3 mapPosition(vec3 v){
    return v-CameraOffset+vec3(CameraBlockPos.x-int(solOrigin.x),CameraBlockPos.y,CameraBlockPos.z-int(solOrigin.y));
}
vec3 lightSpace(vec3 p){
    vec2 xy=p.xy-vec2(40.,solMapSun.z);
    return vec3(96.+3.*(dot(xy,vec2(solMapSun.y,-solMapSun.x))+solMapSun.w),p.z,dot(xy,solMapSun.xy));
}
float atlasFade(vec3 s){
    return smoothstep(0.,8.,min(min(s.x/3.,64.-s.x/3.),min(s.y,80.-s.y)));
}
vec2 caster(vec2 uv){
    ivec2 c=ivec2(clamp(uv,vec2(0.),vec2(191.,79.)));
    int index=c.y*192+c.x;
    uint z=solDepth[index/8][(index>>1)&3]>>uint(16*(index&1));
    return vec2(float(z&32767u)*(1./256.)-64.,(z&32768u)!=0u?.69:1.);
}
float lightSample(vec3 p){
    if(solMapSun.y<=.01)return 0.;
    vec3 s=lightSpace(p);
    vec2 b=caster(s.xy);
    return 1.-b.y*atlasFade(s)*smoothstep(.10,.38,b.x-s.z);
}
// PCSS. Search for blockers in light space, then scale PCF by
// their mean separation from the receiver and the angular sun radius.
float shade(vec3 p,vec3 n,float sky){
    if(solLighting.y<=.001 || solMapSun.y<.012 || sky<.08 || solRain.w<.01)return 0.;
    vec3 s=lightSpace(p+n*.025);
    float edge=atlasFade(s)*(1.-smoothstep(20.,30.,abs(p.y-solMapSun.z)));
    if(edge<=0.)return 0.;
    float reach=4.+solRain.w*44.;
    float bias=.047+.12*(1.-abs(dot(n,vec3(solMapSun.xy,0.))));
    float slope=clamp(-dot(n.xy,vec2(solMapSun.y,-solMapSun.x))/max(.15,dot(n.xy,solMapSun.xy)),-3.,3.);
    vec2 stepAround=vec2(1.,0.);
    mat2 turn=mat2(-.73737,.67549,-.67549,-.73737);
    float sum=0.,count=0.;
    for(int i=0;i<8;i++){
        vec2 uv=s.xy+stepAround*vec2(3.,1.)*sqrt(float(i)/7.)*(.19+solBounce.x*1.20);
        float delta=caster(uv).x-s.z-slope*(floor(uv.x)+.5-s.x)/3.;
        if(delta>bias && delta<reach){sum+=delta;count+=1.;}
        stepAround=turn*stepAround;
    }
    if(count==0.)return 0.;
    float radius=clamp(.043+solBounce.x*(.065+.090*sum/count),.043,2.4);
    int taps=radius>.17?16:8;
    float cover=0.;
    for(int i=0;i<16;i++){
        if(i>=taps)break;
        vec2 uv=s.xy+stepAround*vec2(3.,1.)*sqrt((float(i)+.5)/float(taps))*radius;
        vec2 blocker=caster(uv);
        float delta=blocker.x-s.z-slope*(floor(uv.x)+.5-s.x)/3.;
        cover+=blocker.y*smoothstep(bias,bias+.09,delta)*(1.-smoothstep(reach*.74,reach,delta));
        stepAround=turn*stepAround;
    }
    float visibility=cover/float(taps);
    float shaped=mix(smoothstep(.075,.925,visibility),visibility,solBounce.x);
    return shaped*edge*solLighting.y*solSun.z*smoothstep(.01,.085,solMapSun.y);
}
float emissionAt(vec3 p){
    ivec3 cell=ivec3(floor(p-vec3(0.,solMapSun.z-32.,0.)));
    if(any(lessThan(cell,ivec3(0)))||any(greaterThanEqual(cell,ivec3(80,64,80))))return 0.;
    uint key=uint(cell.x|(cell.z<<7)|(cell.y<<14));
    int slot=int((key*0x9e3779b9u)>>22u);
    for(int i=0;i<4;i++){
        int id=(slot+i)&1023;
        uint word=solLights[id/4][id%4];
        if((word&0x00ffffffu)==key)return float(word>>24u)/15.;
        if(word==0u)break;
    }
    return 0.;
}

// A projected box has at most three pairs of parallel edges. Signed
// distances from the ray to these edge strips give a continuous penumbra
// without the coarse texel spacing of the terrain blocker atlas.
float avatarBox(vec3 q,vec3 ray,vec3 halfSize,float blur){
    if(dot(q,ray)>dot(abs(ray),halfSize))return 0.;
    vec3 width=abs(ray.yzx)*halfSize.zxy+abs(ray.zxy)*halfSize.yzx;
    vec3 edge=abs(cross(q,ray))-width;
    vec3 len=sqrt(max(vec3(0.),1.-ray*ray));
    vec3 side=mix(vec3(-1.),edge/max(vec3(.0001),len),step(vec3(.0001),len));
    return 1.-smoothstep(-blur,blur,max(side.x,max(side.y,side.z)));
}
float avatarLimb(vec3 p,vec3 ray,float angle,float radius,float blur){
    float c=cos(angle),s=sin(angle);
    mat2 undo=mat2(c,-s,s,c);
    p.yz=undo*p.yz;
    ray.yz=undo*ray.yz;
    return avatarBox(p+vec3(0.,.357,0.),ray,vec3(radius,.357,radius),blur);
}
float avatarShadow(vec3 p,float sky){
    if(solStyle.z<.001 || solAvatar.w<.01 || solSun.y<.024 || sky<.12)return 0.;
    vec3 q=p-solAvatar.xyz;
    if(abs(q.z)>1.1 || q.y>solAvatar.w+.03 || dot(q,q)>676.)return 0.;
    vec3 ray=sunDir();
    float distanceAlong=dot(vec3(0.,.89,0.)-q,ray);
    if(distanceAlong<-.61 || distanceAlong>25.)return 0.;
    mat2 local=mat2(solStride.x,-solStride.y,solStride.y,solStride.x);
    q.xz=local*q.xz;
    ray.xz=local*ray.xz;
    float blur=.014+(.008+.015*solBounce.x)*max(0.,distanceAlong);
    // Head, torso and limbs share the interpolated feet position and yaw.
    float h=solAvatar.w;
    float crouch=sat((1.8-h)/.3);
    float hit=avatarBox(q-vec3(0.,h-.232,.16*crouch),ray,vec3(.243,.236,.243),blur);
    hit=max(hit,avatarBox(q-vec3(0.,(h+.24)*.5,.07*crouch),ray,
        vec3(.24,max(.21,.5*(h-1.10)),.13+.055*crouch),blur));
    for(int i=0;i<2;i++){
        float signArm=i==0?1.:-1.;
        float held=i==0?mod(solStride.w,2.):floor(solStride.w*.5);
        float walk=solStride.z*signArm;
        hit=max(hit,avatarLimb(q-vec3(.118*signArm,.695,0.),ray,walk*.96,.114,blur));
        hit=max(hit,avatarLimb(q-vec3(.36*signArm,h-.59,.06*crouch),ray,
            -walk*.72-.24*held,.111,blur));
    }
    return hit*solStyle.z*solLighting.y*solSun.z*smoothstep(.024,.121,solSun.y)
        *smoothstep(.12,.72,sky)*(1.-smoothstep(17.,25.,distanceAlong));
}

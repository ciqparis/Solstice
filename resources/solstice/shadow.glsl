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

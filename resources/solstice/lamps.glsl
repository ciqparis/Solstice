// Receiver-side hue transport. Minecraft's block light attenuates
// through walls and prevents light in unlit rooms across a thin wall.
vec3 colorLights(vec3 raw,vec3 p,vec3 n,float fire,float sky){
    if(fire<.041 || solDetail.z<=.001)return raw;
    vec3 local=p-vec3(0.,solMapSun.z-24.,0.);
    ivec3 cell=ivec3(floor(local*.125));
    if(any(lessThan(cell,ivec3(0)))||any(greaterThanEqual(cell,ivec3(10,7,10))))return raw;
    int index=cell.y*100+cell.z*10+cell.x;
    uint ids=solClusters[index/4][index%4];
    if(ids==0u)return raw;
    vec3 total=vec3(0.);
    float amount=0.;
    for(int i=0;i<4;i++){
        int id=int(ids&255u)-1;
        if(id<0)break;
        ids>>=8;
        uint a=solLamps[id/2][(id%2)*2];
        uint b=solLamps[id/2][(id%2)*2+1];
        vec3 delta=vec3(a&255u,(a>>16u)&255u,(a>>8u)&255u)+.5-local;
        float dist=length(delta);
        float flux=float(a>>24u)/15.;
        float radius=(2.4+8.8*solDetail.w)*sqrt(flux);
        float falloff=1.-smoothstep(.15,radius,dist);
        float face=.38+.62*sat(dot(delta,n)/max(.06,dist));
        float w=face*flux*falloff*falloff/(1.+.076*dist*dist);
        total+=w*vec3((b>>16u)&255u,(b>>8u)&255u,b&255u)/255.;
        amount+=w;
    }
    vec3 hue=total/max(amount,.0001);
    float blockWeight=smoothstep(.04,.64,fire)*(1.-.78*daylight()*sky*sky);
    float a=(1.-exp(-3.75*amount))*blockWeight*solDetail.z;
    // Maintain surface detail and neutral highlights on the lamps themselves.
    float src=emissionAt(p-n*.021);
    vec3 light=raw*(.24+1.09*hue)+(.077+.23*raw)*hue;
    return mix(raw,light,a*(1.-.76*src));
}

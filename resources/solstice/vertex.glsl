bool solAtlas(vec2 coord,vec4 rect){
    return rect.z>rect.x && all(greaterThan(coord,rect.xy)) && all(lessThan(coord,rect.zw));
}
void solVertex(vec2 coord,inout vec3 pos){
    solThin=0.;
    if(solSun.w<.5)return;
    if(solOrigin.w>.5 && (solAtlas(coord,solBounds[0]) || solAtlas(coord,solBounds[1]))){
        vec3 p=pos-CameraOffset;
        vec2 x=p.xz+vec2(CameraBlockPos.xz);
        float t=solClock.x*solWaves.x;
        float displacement=solSwell(x,t).z;
        pos.y+=displacement*solOcean.w*smoothstep(.03,.78,fract(p.y+.001));
        return;
    }
    for(int i=3;i<27;i++){
        if(solAtlas(coord,solBounds[i])){solThin=1.;break;}
    }
}

// Slabs, stairs and other partial blocks are missing from the shadow map.
// Follow the sun through the height map instead. Light that would have to
// come down through a roof is shade, light that enters from the side is not.
float roofShadow(vec3 p,float level,float shadow){
    if(level>.95 || shadow>.85*castPower())return 0.;
    vec2 L=solMapSun.xy;
    uint own=solCell(p.xz);
    if(own==0u || solidTop(own)<p.y+.45 || surveyFade(p.xz)<.5)return 0.;
    if(abs(L.x)<.02)return foliage(own)?0.:1.;
    float side=L.x<0.?-1.:1.,rise=L.y/abs(L.x);
    float first=side>0.?1.-fract(p.x):fract(p.x);
    for(int i=0;i<14;i++){
        float enter=i==0?0.:first+float(i)-1.;
        uint cell=solCell(vec2(floor(p.x)+side*float(i)+.5,p.z));
        float top=solidTop(cell);
        if(cell==0u || p.y+enter*rise>top-.01)return 0.;
        if(p.y+(first+float(i))*rise>top-.03)return foliage(cell)?0.:1.;
    }
    return 0.;
}
// Daylight without the direct sun, for a face and its sky light level.
vec3 outsideLight(vec3 n,float level,vec3 skyE,vec3 sunE,float near){
    vec3 level0=gameLight(0.,0.);
    level0*=level0*.62;
    // A wall has half of the sky behind it. A ceiling sees only the ground.
    float dome=n.y>0.?mix(.55,1.,n.y):mix(.55,.13,-n.y);
    vec3 onGround=sunE*(.20+.80*max(0.,solSun.y));
    // The gather pass adds sunlight that comes back from nearby ground.
    // Out of its range, average country has to stand in.
    float below=.5-.5*n.y;
    vec3 open=skyE*dome+below*(skyE*vec3(.20,.22,.13)+onGround*(1.-near)*vec3(.105,.125,.062)*(.4+.6*solBounce.y));
    // Daylight spreads through rooms by bouncing around, so it fades far
    // more slowly than the light level, and reaches the ceiling too.
    const vec3 weigh=vec3(.2125,.7154,.0721);
    float strength=.42*dot(onGround,weigh)/1.6+.58*min(4.,dot(skyE,weigh)/.066);
    vec3 cool=mix(vec3(1.),skyE/max(1.e-4,dot(skyE,weigh)),.55),warm=vec3(1.09,1.01,.79);
    vec3 inside=.100*level*strength*mix(warm,cool,clamp(.42+.36*n.y,0.,1.))*(.95+.05*n.y);
    float way=level*level;
    way*=way*level;
    return level0+mix(inside,open,way);
}
// Lamps shine with the inverse square of the distance, on the side that
// faces them. The game's flood fill tells if something is in between: light
// that went around a corner arrives weaker than the straight way allows.
vec3 lampLight(vec3 p,vec3 n,float block,float self){
    const vec3 weigh=vec3(.2125,.7154,.0721);
    vec3 level0=gameLight(0.,0.),flood=gameLight(0.,block);
    flood=max(vec3(0.),flood*flood-level0*level0);
    vec3 warmth=mix(vec3(1.),vec3(1.45,1.02,.66),solLighting.w);
    vec3 plain=flood*warmth;
    if(block<.004 && self<.01)return vec3(0.);
    vec3 local=p-vec3(0.,solMapSun.z-24.,0.);
    ivec3 cell=ivec3(floor(local*.125));
    if(solDetail.z<=.001 || any(lessThan(cell,ivec3(0))) || any(greaterThanEqual(cell,ivec3(10,7,10))))return plain;
    int index=cell.y*100+cell.z*10+cell.x;
    uint ids=solClusters[index/4][index%4];
    if(ids==0u)return plain;
    vec3 air=local+n*.5;
    vec4 weight=vec4(0.);
    vec3 part[4];
    float here=block*15.;
    for(int i=0;i<4;i++){
        part[i]=vec3(0.);
        int id=int(ids&255u)-1;
        if(id<0)continue;
        ids>>=8;
        uint a=solLamps[id/2][(id%2)*2],b=solLamps[id/2][(id%2)*2+1];
        vec3 delta=vec3(a&255u,(a>>16u)&255u,(a>>8u)&255u)+.5-local;
        float power=float(a>>24u)/15.,r2=dot(delta,delta),dist=sqrt(r2);
        weight[i]=power*power/(1.+r2);
        vec3 way=abs(delta-n*.5);
        float straight=15.*power-(way.x+way.y+way.z);
        float seen=smoothstep(-2.4,-.7,here-max(straight,1.2))*smoothstep(0.,5.5,straight);
        // The source is as large as a flame, not a point.
        float face=sat((dot(delta,n)/max(.05,dist)+.06)/1.06);
        vec3 hue=pow(vec3((b>>16u)&255u,(b>>8u)&255u,b&255u)/255.,vec3(1.15));
        hue=mix(vec3(dot(hue,weigh)),hue,solDetail.z);
        part[i]=hue*face*seen*power*power/(r2+.30);
    }
    // The survey lists the four strongest lamps per cell. Ease the weakest
    // out when the list is full, so nothing jumps at the edge of a cell.
    float least=weight.w;
    vec3 direct=vec3(0.),tone=vec3(0.);
    for(int i=0;i<4;i++){
        float keep=weight[i]>0.?1.-least/weight[i]:0.;
        direct+=part[i]*(least>0.?keep:1.);
        tone+=part[i]+1.e-5;
    }
    direct*=2.2+8.8*solDetail.w;
    // Light from the lamps that other surfaces pass on.
    float amount=dot(flood,weigh);
    vec3 hue=mix(warmth,tone/max(1.e-5,dot(tone,weigh)),.6);
    vec3 passed=amount*hue*(least>0.?.40:.25);
    float edge=surveyFade(p.xz)*(1.-smoothstep(22.,28.,abs(p.y-solMapSun.z)));
    vec3 result=mix(plain,direct+passed,edge);
    // Lamp blocks light themselves.
    return mix(result,plain*vec3(1.,.86,.62),smoothstep(.0,.35,self));
}

// Held and dropped emitters are separate from baked block light. They
// brighten nearby receivers in caves even when vanilla block light is zero.
vec3 carriedLight(vec3 p,vec3 n){
    vec3 energy=vec3(0.);
    if(solStyle.y<.001 || solMobile[0].w<.5)return energy;
    for(int i=0;i<3;i++){
        vec4 lamp=solMobile[i];
        if(lamp.w<.5)break;
        vec3 delta=lamp.xyz-p;
        float r2=dot(delta,delta);
        if(r2>110.)continue;
        uint rgb=uint(lamp.w);
        vec3 color=vec3((rgb>>16u)&255u,(rgb>>8u)&255u,rgb&255u)*(1./255.);
        vec3 hue=mix(vec3(max(color.r,max(color.g,color.b))),pow(color,vec3(1.15)),sat(1.2*solDetail.z));
        float reach=1.-smoothstep(40.,110.,r2);
        float face=sat((dot(n,delta)/sqrt(max(.0025,r2))+.10)/1.10);
        energy+=hue*face*reach/(r2+.80);
    }
    return energy*solStyle.y*(1.8+7.*solDetail.w);
}

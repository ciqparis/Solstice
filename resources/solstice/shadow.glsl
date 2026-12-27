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
// Survey lookups, defined with the water code further down.
uint solCell(vec2 p);
float heightOf(uint c);
uint waterBlocks(uint cell);
float surveyFade(vec2 p);
// Top of the solid ground. Water lets light through and is not a roof.
float solidTop(uint cell){return heightOf(cell)-float(waterBlocks(cell));}
bool foliage(uint cell){return ((cell>>10u)&32767u)==(15u<<5u);}

// ---- Light levels. Energies are squares of the display-like scene values.
// What the game bakes into its vertices for a sky and a block light level,
// both 0 to 1, at the default brightness.
vec3 gameLight(float s,float b){
    float day=pow(smoothstep(-.25,.25,solSun.y),1.8);
    float k=s/(4.-3.*s)*mix(.05,1.,day)*mix(.75,1.,solSun.z);
    b=b/(4.-3.*b)*1.45;
    vec3 c=k*mix(vec3(.62,.72,1.),vec3(1.),day)+vec3(b,b*((b*.6+.4)*.6+.4),b*(b*b*.6+.4));
    c=clamp(c*.96+.03,0.,1.);
    float high=max(c.r,max(c.g,c.b)),inverse=1.-high;
    c*=.5+.5*(1.-inverse*inverse*inverse*inverse)/high;
    return clamp(c*.96+.03,0.,1.);
}
// The game darkens faces by direction. Real light does that by itself.
float faceShade(vec3 n){
    vec3 a=n*n;
    return a.x*.6+a.z*.8+a.y*(n.y>0.?1.:.5);
}
float castPower(){
    return solLighting.y*solSun.z*smoothstep(.01,.085,solMapSun.y);
}
// Light on open, level ground, in the sun and in a cast shadow. The whole
// look hangs on these two. Everything else follows by geometry.
void groundLight(out vec3 lit,out vec3 dim){
    float day=daylight(),duskMix=dusk(),raking=goldenHour();
    vec3 ambient=mix(vec3(.40,.46,.66),vec3(.54,.62,.753),day);
    ambient=mix(ambient,vec3(.74,.53,.47),(.24+.42*day)*duskMix*solSun.z);
    ambient=mix(ambient,vec3(.318,.246,.300),roseDusk()*.90);
    float noon=smoothstep(.22,.74,solSun.y)*solSun.z;
    ambient*=1.-noon*vec3(.045,.100,.128);
    ambient*=mix(vec3(1.),vec3(.87,.88,.85),raking);
    // Cast shadows keep only a cool remainder of the sky.
    vec3 depth=mix(vec3(.50,.445,.37),vec3(.585,.540,.465),day);
    dim=ambient*max(vec3(.10),1.-castPower()*solSurfaceLook.z*(depth+noon*vec3(.10,.11,.12)+raking*vec3(.17,.15,.12)));
    dim*=1.-solDay.w*clearSunlight()*castPower()*.24*solSurfaceLook.z;
    vec3 direct=beam()*mix(vec3(1.),vec3(1.13,1.016,.826),solDay.x*clearSunlight());
    // Raking light is amber on the crests and leaves the rest in shade.
    direct*=mix(vec3(1.),vec3(.99,.865,.61),raking);
    lit=ambient+direct*sat(solSun.y*.80+.20)*solSun.z*smoothstep(-.04,.085,solSun.y)
        *solLighting.x*(.90+.76*duskMix);
    vec3 overcast=vec3(.86,.91,.98);
    lit=mix(lit,overcast,.55*(1.-solSun.z));
    dim=mix(dim,overcast,.55*(1.-solSun.z));
    vec3 open=gameLight(1.,0.);
    lit*=open;dim*=open;
}
// Terrain leaves its total light in the alpha channel of the scene, which
// is otherwise unused on solid blocks. Later passes divide by it to get the
// true colour of a surface back, also in the dark.
float codeEnergy(float e){return .52+.46*sat((log2(max(e,1.e-4))+10.)/12.);}
float readEnergy(float a){return a>.505 && a<.985?exp2((a-.52)*(12./.46)-10.):-1.;}
// Bounce light goes through 8-bit targets as a cube root, finest in the dark.
vec3 codeBounce(vec3 e){return pow(clamp(e*.5,0.,1.),vec3(1./3.));}
vec3 readBounce(vec3 c){return 2.*c*c*c;}
// Energy of the sun on a face that looks straight at it.
vec3 sunEnergy(vec3 lit,vec3 dim){
    return max(vec3(0.),lit*lit-dim*dim)/(.20+.80*max(.02,solSun.y));
}
// Sunlight that finds a way between the leaves. The holes sit on the
// 16-pixel grid of the face that the ray leaves through, and close up
// towards the middle of a crown, where many layers overlap.
float leafGaps(vec3 at,bool top,float blur,float rim){
    vec2 g=(top?at.xz:at.yz)*16.-.5;
    vec2 k=floor(g),f=g-k;
    float soft=clamp(blur*16.,.03,.5);
    f=smoothstep(vec2(.5-soft),vec2(.5+soft),f);
    float open=mix(.36,.085,smoothstep(.0,.95,rim));
    open*=.35+1.3*smoothstep(.28,.74,noise2(at.xz*1.27+at.y*.61));
    k=mod(k,4096.);
    vec4 h=step(vec4(1.-open),vec4(solHash(k),solHash(k+vec2(1.,0.)),solHash(k+vec2(0.,1.)),solHash(k+1.)));
    float holes=mix(mix(h.x,h.y,f.x),mix(h.z,h.w,f.x),f.y);
    // Beyond a few blocks the disc of the sun blends neighbouring holes.
    return mix(holes,open,smoothstep(.50,1.45,blur*16.));
}
// A leaf hit hides anything behind it on the same ray. Look for ground
// along the first few blocks, so hillsides never let light through.
bool groundBehind(vec3 p){
    vec2 L=solMapSun.xy;
    if(abs(L.x)<.02)return false;
    float side=L.x<0.?-1.:1.,rise=L.y/abs(L.x);
    float first=side>0.?1.-fract(p.x):fract(p.x);
    for(int i=0;i<6;i++){
        float run=first+float(i);
        uint cell=solCell(vec2(floor(p.x)+side*(float(i)+1.)+.5,p.z));
        // Foliage has the map colour 0,124,0. Anything else is solid below.
        bool leaves=((cell>>10u)&32767u)==(15u<<5u);
        if(cell!=0u && !leaves && heightOf(cell)-float(waterBlocks(cell))>p.y+run*rise+.02)return true;
    }
    return false;
}
// The map keeps only the outermost blocker on a ray. When that one fades out
// at the edge of the survey, something nearer may still stand in the way.
// Walk the column heights towards the sun to find out.
float nearerBlocker(vec3 p,float reach){
    vec2 L=solMapSun.xy;
    if(abs(L.x)<.05)return 0.;
    float side=L.x<0.?-1.:1.,rise=L.y/abs(L.x);
    float first=side>0.?1.-fract(p.x):fract(p.x),crowns=0.;
    for(int i=0;i<15;i++){
        float k=float(i),stepsOut=floor(k+.115*k*k);
        float run=first+stepsOut;
        if(run>reach*abs(L.x))break;
        uint cell=solCell(vec2(floor(p.x)+side*(stepsOut+1.)+.5,p.z));
        if(cell==0u)break;
        float y=p.y+run*rise,top=heightOf(cell)-float(waterBlocks(cell));
        if(y>top-.02)continue;
        // Just under a crown the ray may pass below the leaves. Far under
        // it, the ray has entered the ground that the tree stands on.
        bool leaves=((cell>>10u)&32767u)==(15u<<5u);
        if(!leaves || y>top-3.6 || y<top-8.5)return 1.;
        crowns+=1.;
    }
    // Level light does not get through a stand of trees.
    return crowns>1.5?.92:0.;
}
float shadowReach(){
    // From 90% on, reach is limited only by the surveyed area.
    return 4.+solRain.w*44.+70.*smoothstep(.74,.90,solRain.w);
}
// Blocks enter the survey at its border as the camera moves. Fade them in
// there, so new trees never switch a whole shadow on at once.
float holdShadow(vec3 p,float distanceTo){
    float reach=shadowReach();
    vec2 stand=vec2(p.x+solMapSun.x*distanceTo,p.z);
    vec2 inside=min(stand,80.-stand);
    float hold=smoothstep(.3,7.5,min(inside.x,inside.y))*(1.-smoothstep(reach*.74,reach,distanceTo));
    return hold<.985?max(hold,nearerBlocker(p,reach)):hold;
}
// Shadow of one row of blocks. A texel stores where sunlight leaves the
// topmost block on its ray. That point lies on a face, so one coordinate is
// a whole number, which identifies the block and gives its true outline.
// Edges are then exact instead of snapping to thirds of a block, and they
// glide as the sun moves. Returns cover and the distance to what covers it.
vec2 rowShadow(float row,float u,vec3 p,vec3 n,float here,float spread,float pixel){
    vec2 L=solMapSun.xy;
    float wide=.5*(L.y+abs(L.x)),side=L.x<0.?-1.:1.;
    float texel=floor(96.+3.*(u+solMapSun.w));
    // Per texel: blocked, left edge, right edge, distance.
    vec3 on=vec3(0.),from=vec3(0.),to=vec3(0.),gap=vec3(0.),porous=vec3(0.);
    vec3 exitPoint=vec3(0.);
    bool exitTop=true;
    float centre=(texel-95.5)/3.-solMapSun.w;
    for(int k=0;k<3;k++){
        float i=texel+float(k-1),ui=centre+float(k-1)/3.;
        vec2 hit=caster(vec2(i+.5,row+.5));
        if(hit.x<here-4.)continue;
        vec2 q=vec2(L.y*ui+L.x*hit.x,L.y*hit.x-L.x*ui);
        vec2 r=floor(q+.5),e=abs(q-r),cell;
        bool top=e.y<=e.x;
        if(top)cell=vec2(floor((ui+L.x*r.y)/L.y),r.y-1.);
        else cell=vec2(r.x-(side>0.?1.:0.),floor((L.y*r.x-ui)/L.x));
        vec2 mid=cell+.5;
        // A block cannot shade a surface that it only lines up with.
        vec3 beyond=vec3(mid+vec2(40.,solMapSun.z),row+.5)-p;
        if(dot(beyond,n)+.5*dot(abs(n),vec3(1.))<.02)continue;
        float um=L.y*mid.x-L.x*mid.y,off=clamp(u-um,-wide,wide);
        float sideOut=(.5-side*L.y*off)/max(abs(L.x),1.e-6),topOut=(.5+L.x*off)/L.y;
        float leave=dot(mid,L)+min(sideOut,topOut);
        if(leave-here<.015)continue;
        on[k]=1.;
        // Next to a lattice corner two blocks fit the stored depth. The
        // outline then ends at the sample itself, within a sixth of a block.
        bool unsure=max(e.x,e.y)<.0045;
        from[k]=unsure?ui:um-wide;
        to[k]=unsure?ui:um+wide;
        gap[k]=leave-here;
        porous[k]=hit.y<.9?1.:0.;
        if(k==1 || gap.y<.001){
            exitPoint=vec3(L.y*(um+off)+L.x*leave,L.y*leave-L.x*(um+off),p.z);
            exitTop=topOut<=sideOut;
        }
    }
    float found=on.x+on.y+on.z;
    if(found<.5)return vec2(0.);
    float distanceTo=on.y>.5?gap.y:max(gap.x,gap.z);
    float w=max(.004+spread*distanceTo,pixel);
    // Between two samples the outline of the covered one marks the edge.
    // Two covered neighbours belong together.
    float a=u-w,b=u+w,l=centre-1./3.,r=centre+1./3.;
    // Covered part of the span to the left sample and to the right sample.
    vec2 one=vec2(l),two=vec2(r);
    if(on.x>.5)one=vec2(l,on.y>.5?centre:clamp(to.x,l,centre));
    else if(on.y>.5)one=vec2(clamp(from.y,l,centre),centre);
    if(on.z>.5)two=vec2(on.y>.5?centre:clamp(from.z,centre,r),r);
    else if(on.y>.5)two=vec2(centre,clamp(to.y,centre,r));
    float sum=on.x*max(0.,min(b,l)-a)+on.z*max(0.,b-max(a,r));
    sum+=max(0.,min(b,one.y)-max(a,one.x))+max(0.,min(b,two.y)-max(a,two.x));
    float cover=sat(sum/(2.*w));
    cover*=cover*(3.-2.*cover);
    float leaf=on.y>.5?porous.y:max(porous.x,porous.z);
    if(leaf>.5 && cover>.002){
        // Thin at the outline of the crown, dense inside.
        float rim=min(on.x>.5?1.:u-from.y,on.z>.5?1.:to.y-u);
        if(on.y<.5)rim=0.;
        float open=leafGaps(exitPoint+vec3(solOrigin.x+40.,solMapSun.z,solOrigin.y),exitTop,max(w,pixel),max(0.,rim));
        if(open>.004 && groundBehind(p))open=0.;
        cover*=1.-.88*open;
    }
    if(cover<.004)return vec2(cover,distanceTo);
    return vec2(cover*holdShadow(vec3(p.xy,row+.5),distanceTo),distanceTo);
}
// Soft setting. Search for blockers in light space, then scale PCF by
// their mean separation from the receiver and the angular sun radius.
float softShadow(vec3 p,vec3 n,vec3 s,float amount){
    float bias=.047+.12*(1.-abs(dot(n,vec3(solMapSun.xy,0.))));
    float slope=clamp(-dot(n.xy,vec2(solMapSun.y,-solMapSun.x))/max(.15,dot(n.xy,solMapSun.xy)),-3.,3.);
    vec2 stepAround=vec2(1.,0.);
    mat2 turn=mat2(-.73737,.67549,-.67549,-.73737);
    float sum=0.,count=0.;
    for(int i=0;i<8;i++){
        vec2 uv=s.xy+stepAround*vec2(3.,1.)*sqrt(float(i)/7.)*(.19+amount*1.20);
        float delta=caster(uv).x-s.z-slope*(floor(uv.x)+.5-s.x)/3.;
        if(delta>bias){sum+=delta;count+=1.;}
        stepAround=turn*stepAround;
    }
    if(count==0.)return 0.;
    float radius=clamp(.043+amount*(.065+.090*sum/count),.043,2.4);
    float cover=0.;
    for(int i=0;i<16;i++){
        vec2 uv=s.xy+stepAround*vec2(3.,1.)*sqrt((float(i)+.5)/16.)*radius;
        vec2 blocker=caster(uv);
        float delta=blocker.x-s.z-slope*(floor(uv.x)+.5-s.x)/3.;
        cover+=mix(.88,1.,step(.9,blocker.y))*smoothstep(bias,bias+.09,delta);
        stepAround=turn*stepAround;
    }
    return cover/16.*holdShadow(p+vec3(0.,0.,n.z*.025),sum/count);
}
// The last two arguments are the steps to the neighbouring pixels. They set
// the least width of an edge, so distant outlines do not crawl.
float shade(vec3 p,vec3 n,float sky,vec3 stepX,vec3 stepY){
    if(solLighting.y<=.001 || solMapSun.y<.012 || sky<.08 || solRain.w<.01)return 0.;
    vec3 s=lightSpace(p+n*.025);
    float edge=atlasFade(s)*(1.-smoothstep(20.,30.,abs(p.y-solMapSun.z)));
    if(edge<=0.)return 0.;
    float result;
    if(solBounce.x>.55)result=softShadow(p,n,s,solBounce.x*solBounce.x);
    else{
        // The sun is half a degree wide. The default is a little crisper.
        float spread=.0022+.062*solBounce.x*solBounce.x*solBounce.x;
        vec2 across=vec2(solMapSun.y,-solMapSun.x);
        float pixel=min(.32,.60*(abs(dot(stepX.xy,across))+abs(dot(stepY.xy,across))));
        float pixelZ=min(.32,.60*(abs(stepX.z)+abs(stepY.z)));
        vec3 q=lightSpace(p);
        float u=(q.x-96.)/3.-solMapSun.w,z=p.z+n.z*.025;
        float row=floor(z),f=z-row;
        vec2 own=rowShadow(row,u,p,n,q.z,spread,pixel);
        // Rows of blocks meet at whole numbers. Blend across that line by
        // the same penumbra, only where it can matter.
        float next=f<.5?-1.:1.,away=min(f,1.-f);
        float limit=max(.004+spread*24.,pixelZ);
        if(away<limit){
            vec2 other=rowShadow(row+next,u,p,n,q.z,spread,pixel);
            float w=max(.004+spread*max(own.y,other.y),pixelZ);
            float share=.5*(1.-sat(away/w));
            own.x=mix(own.x,other.x,share*share*(3.-2.*share));
        }
        result=own.x;
        // Faces turned away from the sun lie in their own shadow. Ease in,
        // since the upright sides swap over when the sun crosses noon.
        result=max(result,smoothstep(.02,.20,-dot(n.xy,solMapSun.xy)));
    }
    return result*edge*solLighting.y*solSun.z*smoothstep(.01,.085,solMapSun.y);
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
    float blur=.006+(.0035+.045*solBounce.x*solBounce.x)*max(0.,distanceAlong);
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

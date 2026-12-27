// Volume occupies a weather layer in world space. Coarse noise sets the
// footprint, 3-D erosion hollows out the edges at different altitudes.
float noise3(vec3 p){
    vec3 i=floor(p),u=fract(p);u=u*u*(3.-2.*u);
    vec2 k=i.xz+i.y*vec2(23.,71.);
    vec2 a=vec2(solHash(k),solHash(k+vec2(23,71)));
    vec2 b=vec2(solHash(k+vec2(1,0)),solHash(k+vec2(24,71)));
    vec2 c=vec2(solHash(k+vec2(0,1)),solHash(k+vec2(23,72)));
    vec2 e=vec2(solHash(k+1.),solHash(k+vec2(24,72)));
    vec2 both=mix(mix(a,b,u.x),mix(c,e,u.x),u.z);
    return mix(both.x,both.y,u.y);
}
// The cloud renderer and the light map march the same wind-advected
// density field. The lower deck gathers into cells with a common floor.
float cloudBase(){return 136.+96.*solDiurnal.z-19.*rainfall()-9.*storm();}
float cloudTime(){return solLayers.w;}
float cloudSpan(){return 29.+61.*solVolume.y+23.*storm();}
vec3 cloudPoint(vec3 wp){
    return wp*vec3(.0102,.014,.0102)+vec3(.0098,0.,.0042)*cloudTime();
}
// Smooth union of rounded lobes on two offset lattices. Distort the
// lattice in world space before erosion to break up repetitive spacing.
float billow(vec3 p){
    vec3 a=fract(p)-.5,b=fract(p+.5)-.5;
    float da=dot(a,a),db=dot(b,b);
    float bridge=max(0.,.09-abs(da-db));
    return 1.-smoothstep(.007,.31,min(da,db)-bridge*bridge/.36);
}
float densityCloud(vec3 p,float h,bool fine){
    if(h<=0. || h>=1. || solLayers.y<=.001)return 0.;
    vec2 g=p.xz+vec2(.16,.045)*h;
    float weather=noise2(g*.49+vec2(8.7,1.3));
    float cells=noise2(g*1.12);
    float growth=noise3(p*2.7);
    // Favour the broad cells so banks merge into large masses with
    // open sky between them instead of many separate puffs.
    float field=.42*weather+.43*cells+.15*growth;
    float cutoff=.739+.125*nightSky()*solSun.z-.445*solAir.z-.405*(solLayers.y-.54)-.205*rainfall()-.075*storm()-.090*roseDusk();
    // Dense updrafts rise higher and retain more structure at the top.
    float tower=smoothstep(.33,.86,.54*weather+.46*cells);
    float cap=smoothstep(.19,.89+.105*tower,h);
    float body=field-cutoff-cap*(.35-.212*tower)-.073*(1.-smoothstep(.0,.155,h));
    if(body<-.185)return 0.;
    vec3 q=p*vec3(3.08,2.52,3.08);
    q+=vec3(cells,growth,weather)*.84;
    q.xz=mat2(.8,.6,-.6,.8)*q.xz;
    float warp=noise3(q+vec3(2.,8.,.2));
    q+=vec3(.62,-.37,.54)*(warp-.5);
    float dome=billow(q);
    float swell=smoothstep(.03,.46,h);
    // Billows model the surface of an established cloud. Fade them where
    // the footprint is thin, otherwise each lobe turns into a loose ball.
    float mass=smoothstep(-.10,.085,body);
    body+=(dome-.515)*(.040+.072*mass+.075*swell*mass)+.088*(warp-.5)-.022*(1.-mass);
    if(body<-.126)return 0.;
    if(fine && body<.27){
        vec3 fold=q*2.41+vec3(.49,-.61,.39)*growth;
        float curl=noise3(fold+vec3(3.2,1.7,-.9));
        vec3 tip=fold*1.88+vec3(.64,-.52,.71)*curl;
        float edge=.060*(billow(fold+curl*.37)-.53)+.112*(curl-.50);
        edge+=.080*(noise3(tip)-.52);
        if(solAir.w>.40)edge+=.058*(noise3(tip*2.6+1.6*dome)-.55);
        body+=edge*(1.-smoothstep(.055,.215,body))*(.74+.30*swell);
    }
    float shape=smoothstep(.0,.095,h)*(1.-smoothstep(.62,1.,h));
    return smoothstep(-.050,.168,body)*shape*smoothstep(0.,.18,solLayers.y)*smoothstep(0.,.17,solAir.z);
}
vec3 skyKey(){return solSun.y<0.?-sunDir():sunDir();}
vec2 cloudPlane(vec3 point){
    vec3 key=skyKey();
    return vec2(dot(point.xy,vec2(key.y,-key.x)),point.z);
}
const float cloudWidth=576.;
vec2 lightCenter(){
    return floor(cloudPlane(vec3(CameraBlockPos))/1.5)*1.5;
}
float cloudOD(vec3 p,float h,vec3 key,float thickness,bool detail){
    vec3 delta=key*vec3(.0102,.014,.0102);
    float dh=key.y/thickness;
    float a=densityCloud(p+delta*4.,h+4.*dh,false);
    float b=densityCloud(p+delta*15.,h+15.*dh,false);
    float c=densityCloud(p+delta*37.,h+37.*dh,false);
    float nearOD=detail?densityCloud(p+delta*1.5,h+1.5*dh,true):a;
    return .098*(nearOD*3.+a*6.+b*16.+c*28.);

}
vec4 middleDeck(vec3 ray,bool detail,float limit){
    if(solLayers.y<=.001)return vec4(0.);
    float bottom=cloudBase(),thickness=cloudSpan();
    vec3 eye=vec3(CameraBlockPos)-CameraOffset;
    float dy=abs(ray.y)<.0001?.0001:ray.y;
    float nearD=(bottom-eye.y)/dy,farD=(bottom+thickness-eye.y)/dy;
    float start=max(0.,min(nearD,farD)),endD=min(min(limit,1560.),max(nearD,farD));
    if(endD<=start)return vec4(0.);
    // Keep sample positions continuous as the view approaches the horizon.
    // Rounding the interval count before computing the step left bands.
    float samples=detail?15.+32.*solAir.w+23.*solAir.w*(1.-smoothstep(.07,.38,abs(dy))):5.;
    int count=int(ceil(samples));
    float stride=(endD-start)/samples;
    // Gradient noise spreads the error evenly over neighbours, so the upscale
    // to the screen blends it away. White noise left visible clumps.
    float dither=fract(52.9829189*fract(dot(gl_FragCoord.xy,vec2(.06711056,.00583715))));
    float jitter=detail?.5+(dither-.5)*mix(.25,.68,smoothstep(4.,11.,stride)):.5;
    float clear=solSun.z,day=daylight(),duskMix=dusk();
    vec3 key=skyKey();
    float mu=dot(ray,key),face=sat(mu);
    float silver=pow(face,32.)+.72*pow(face,130.);
    float phase=.70+.30*pow(sat(-mu),3.)+.32*pow(face,5.)+.96*silver;
    vec3 top=mix(vec3(.061,.076,.099),vec3(.640,.715,.815),day);
    top=mix(top,vec3(.44,.365,.54),duskMix*clear*.78);
    vec3 fill=top*(1.-.29*storm());
    vec3 tint=mix(vec3(.15,.17,.205),sunCloud(),smoothstep(-.125,.02,solSun.y));
    float keyPower=clear*(smoothstep(-.117,.04,solSun.y)+nightSky()*.52);
    vec3 color=vec3(0.);
    float trans=1.;
    for(int i=0;i<70;i++){
        if(i>=count || trans<.012)break;
        float dt=min(stride,endD-start-float(i)*stride);
        vec3 wp=eye+ray*(start+float(i)*stride+jitter*dt);
        float h=(wp.y-bottom)/thickness;
        vec3 p=cloudPoint(wp);
        float rho=densityCloud(p,h,detail && stride<18.);
        if(detail && stride>6.){
            float shift=(.5-jitter)*dt*.6+dt*.36;
            float next=densityCloud(cloudPoint(wp+ray*shift),h+ray.y*shift/thickness,false);
            rho=mix(rho,next,.5*smoothstep(6.,12.,stride));
        }
        rho*=1.-smoothstep(7.,14.,stride)*smoothstep(340.,1090.,length(wp-eye));
        if(rho<.002)continue;
        float od=cloudOD(p,h,key,thickness,detail && solAir.w>.42 && stride<11.);
        // Measure the sky column separately from direct illumination.
        // Thick undersides get only diffuse bounce. A sunlit, shallow
        // column gets the strong forward-scattered rim around the edge.
        float roof=rho;
        if(detail && solAir.w>.24){
            float a=densityCloud(p+vec3(0.,.119,0.),h+8.5/thickness,false);
            float b=densityCloud(p+vec3(0.,.37,0.),h+26.43/thickness,false);
            roof=.22*rho+.45*a+.33*b;
        }
        float single=exp(-od);
        float multi=.36*exp(-od*.40)+.150*exp(-od*.105);
        float powder=1.-exp(-4.2*rho);
        float shaping=solSkyLook.z*(.31+.69*day)*(.54+.46*clear);
        float under=smoothstep(.09,.85,roof)*(1.-smoothstep(.2,.82,h));
        float scatter=.43+.53*h+.17*single;
        // Ground and sky bounce keep daytime bases light grey.
        scatter*=1.-shaping*(.24*under+.13*roof);
        scatter+=.20*day*clear*(1.-h)*under;
        vec3 light=fill*scatter*(.95-.17*powder);
        float rim=(.42+silver*.80)*single*(1.-roof*.72);
        float diffuse=(single*phase+multi)*(.46+.32*h+.18*powder);
        light+=tint*keyPower*(diffuse*(1.-.56*under*shaping)+rim*shaping);
        light+=sunCloud()*smoothstep(-.15,.016,solSun.y)*clear*duskMix
              *(.075+.275*pow(face,3.))*(1.-.56*h);
        light=sunsetCloud(light,.13+.49*h+.50*single-.18*under+.15*rim);
        float alpha=1.-exp(-rho*dt*(.041+.047*solVolume.y));
        color+=trans*alpha*light;
        trans*=1.-alpha;
    }
    // Air between the camera and far clouds softens the lowest silhouettes.
    float haze=smoothstep(260.,990.,start)*(.62+.37*rainfall())*sat(solAir.x*1.4);
    color=mix(color,horizon(ray)*(1.-trans),haze);
    float skim=smoothstep(0.,36.,bottom-eye.y)*(1.-smoothstep(.015,.16,ray.y));
    return vec4(color,1.-trans)*(1.-smoothstep(520.,1160.,start))*(1.-skim*sat(solAir.x*1.15));
}

// Ragged stratus around the peaks, and a separate sheared ice layer.
// Leave an air gap above the stratus even at storm cloud heights.
float lowBase(){return 100.+38.*solDiurnal.z-10.*rainfall()-7.*storm();}
float lowSpan(){return 13.+11.*solVolume.y+3.*storm();}
float iceBase(){return cloudBase()+cloudSpan()+84.;}
float iceSpan(){return 22.+12.*solVolume.y;}
float stratus(vec3 wp,float h){
    if(solLayers.x<.001 || h<=0. || h>=1.)return 0.;
    vec2 p=wp.xz*vec2(.014,.019)+cloudTime()*vec2(.020,-.006)+vec2(4.14,9.23);
    float weather=noise2(p*.61);
    float turbulence=noise3(vec3(p*2.7,h*1.67));
    float field=.55*weather+.26*noise2(p*1.35)+.19*turbulence;
    float edge=.80+.090*nightSky()*solSun.z-.315*solLayers.x-.22*(solAir.z-.54)-.195*rainfall();
    float profile=abs(h-.39);
    float mass=field-edge-.45*profile*profile;
    if(mass<-.11)return 0.;
    mass+=.095*(noise3(vec3(p*7.65,h*3.1))-.5);
    return smoothstep(-.058,.114,mass)*smoothstep(.0,.24,h)*(1.-smoothstep(.55,1.,h))
         *smoothstep(.0,.15,solLayers.x)*smoothstep(0.,.19,solAir.z);
}
float cirrus(vec3 wp,float h){
    if(solLayers.z<.001 || h<=0. || h>=1.)return 0.;
    vec2 q=wp.xz*.0059+vec2(-.0038,.0013)*cloudTime()+vec2(.24,-.028)*h;
    q=mat2(.91,.414,-.414,.91)*q;
    q.y+=.59*noise2(q*.97)+.143*noise2(q*3.15);
    float veil=cloudField(q*vec2(.85,3.8),4);
    // Break the fibres up along their length so the finest strands
    // never line up into concentric contours.
    float fray=noise2(q*vec2(5.1,2.3)+7.);
    veil+=.090*(noise2(q*vec2(4.3,23.)+2.6*fray)-.5)+.036*(noise2(q*vec2(17.,41.)-3.1*fray)-.5);
    float edge=.76+.053*nightSky()*solSun.z-.355*solLayers.z-.20*(solAir.z-.54)-.055*roseDusk();
    return smoothstep(edge-.10,edge+.20,veil)*4.*h*(1.-h)
        *smoothstep(.0,.16,solLayers.z)*smoothstep(0.,.17,solAir.z);
}
vec4 thinDeck(vec3 ray,bool ice,float limit,bool detail){
    if((ice?solLayers.z:solLayers.x)<.001)return vec4(0.);
    float bottom=ice?iceBase():lowBase(),span=ice?iceSpan():lowSpan();
    vec3 eye=vec3(CameraBlockPos)-CameraOffset;
    float dy=abs(ray.y)<.0001?.0001:ray.y;
    float a=(bottom-eye.y)/dy,b=(bottom+span-eye.y)/dy;
    float start=max(0.,min(a,b)),last=min(min(limit,ice?2450.:385.),max(a,b));
    if(last<=start)return vec4(0.);
    int steps=detail?(ice?6:9+int(10.*solAir.w)):3;
    float thinCount=float(steps);
    if(detail && !ice)thinCount=max(thinCount,min(52.,(last-start)*.16+1.));
    steps=int(ceil(thinCount));
    float stride=(last-start)/thinCount;
    float jitter=mix(.405,.595,solHash(gl_FragCoord.xy+8.));
    vec3 key=skyKey();
    float face=sat(dot(ray,key)),day=daylight();
    vec3 base=mix(vec3(.032,.042,.058),vec3(.39,.46,.54),day);
    vec3 sun=mix(vec3(.071,.077,.089),sunCloud(),smoothstep(-.14,.06,solSun.y));
    sun*=solSun.z*(.6+.24*pow(face,6.));
    vec3 rgb=vec3(0.);
    float pass=1.;
    for(int i=0;i<52;i++){
        if(i>=steps || pass<.025)break;
        float dt=min(stride,last-start-float(i)*stride);
        float t=start+float(i)*stride+jitter*dt;
        vec3 wp=eye+ray*t;
        float h=(wp.y-bottom)/span;
        float rho=ice?cirrus(wp,h):stratus(wp,h);
        if(!ice){
            float soften=smoothstep(83.,376.,t);
            rho*=(1.-soften)*(1.-soften);
        }
        if(rho<.001)continue;
        float shadow=1.;
        if(!ice){
            float body=stratus(wp+6.*key,h+6.*key.y/span);
            shadow=exp(-body*1.72-.34*rho);
            float rise=cloudBase()+cloudSpan()*.31-wp.y;
            vec3 over=wp+key*rise/max(.13,key.y);
            shadow*=1.-.73*densityCloud(cloudPoint(over),.31,false);
        }
        float shaping=ice?0.:solSkyLook.z*day;
        vec3 scatter=base*(.64+.47*h)*(1.-.45*shaping*(1.-shadow))
                   +sun*(.14+.72*shadow+shaping*.35*shadow*shadow);
        scatter=sunsetCloud(scatter,.16+.26*h+.51*shadow);
        scatter=mix(scatter,horizon(ray),smoothstep(.15,.83,t/(ice?2450.:385.))*.92);
        float opacity=1.-exp(-rho*dt*(ice?.007:.058));
        rgb+=pass*scatter*opacity;
        pass*=1.-opacity;
    }
    float fade=1.-smoothstep(.42,.99,start/(ice?2450.:385.));
    if(!ice)fade*=1.-.87*(1.-smoothstep(.00,.09,abs(dy)))*smoothstep(5.,29.,bottom-eye.y);
    return vec4(rgb,1.-pass)*fade;
}
vec4 overDeck(vec4 front,vec4 back){return front+(1.-front.a)*back;}
vec4 layeredClouds(vec3 d,bool detail,float limit){
    vec4 mid=middleDeck(d,detail,limit);
    vec4 low=thinDeck(d,false,limit,detail);
    vec4 high=thinDeck(d,true,limit,detail);
    return d.y>=0.?overDeck(low,overDeck(mid,high)):overDeck(high,overDeck(mid,low));
}

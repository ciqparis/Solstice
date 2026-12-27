#version 330
#extension GL_ARB_separate_shader_objects : require
// SOLSTICE
// COLOR
// GRADING
uniform sampler2D InSampler;
uniform sampler2D NearSampler;
uniform sampler2D ScatterSampler;
uniform sampler2D MidSampler;
uniform sampler2D FarSampler;
uniform sampler2D MeterSampler;
layout(location=0) in vec2 texCoord;
layout(location=0) out vec4 fragColor;

// Sonic Ether (Cody Darr), SEUS Renewed v1.0.1, final.fsh.
// Equivalent cone responses and compression, evaluated as
// x * (1 + x^p)^(-1/p) in the scene-linear working space.
vec3 coneCoupling(vec3 c){
    return .020*c.grg + vec3(.002,.008,.002)*c.bbr;
}
vec3 renewed(vec3 light,float p){
    vec3 x=max(vec3(0.),light+coneCoupling(light));
    vec3 y=x*pow(1.+pow(x,vec3(p)),vec3(-1./p));
    return clamp(y*vec3(1.022,1.028,1.022)-coneCoupling(y),0.,1.);
}

// Fitted ACES RRT and ODT for the sRGB display, evaluated in linear light.
vec3 filmic(vec3 c){
    mat3 toACES=mat3(.59719,.07600,.02840, .35458,.90834,.13383, .04823,.01566,.83777);
    mat3 toDisplay=mat3(1.60475,-.10208,-.00327, -.53108,1.10813,-.07276, -.07367,-.00605,1.07602);
    vec3 x=toACES*c;
    vec3 a=x*(x+.0245786)-.000090537;
    vec3 b=x*(.983729*x+.432951)+.238081;
    return clamp(toDisplay*(a/b),0.,1.);
}


// Kappa v5.3 (RRe36), default ACES_AP1_SRGB response, adapted for
// Solstice linear Rec.709 input. Normalise at 4*pi in AP1 before ODT.
vec3 kappaScale(vec3 x){
    x*=1.313;
    return max(vec3(0.),(x*(x+.0313)-.00006)/(x*(.983729*x+.512951)+.168081));
}
vec3 kappaDisplay(vec3 light){
    const mat3 toAP1=mat3(.61310,.07019,.02062, .33952,.91635,.10957, .04738,.01346,.86981);
    const mat3 to709=mat3(1.70505,-.13026,-.02400, -.62179,1.14080,-.12897, -.08326,-.01054,1.15297);
    // Film emulation in the working gamut precedes the display transform.
    vec3 x=toAP1*light;
    vec3 toe=pow(max(1.-x/.29,vec3(0.)),vec3(2.,1.8,1.5));
    vec3 mid=.52+(x-.52)*vec3(1.12,1.11,1.14);
    x=max(vec3(0.),mix(mid*vec3(1.144,1.10,1.122),x*vec3(1.3312,1.2584,1.2376),toe));
    x/=1.+max(x-.52,vec3(0.))*vec3(.052,.068,.096);
    // ACES gamut compression about the largest channel.
    float peak=max(1.e-6,max(x.r,max(x.g,x.b)));
    const vec3 threshold=vec3(.815,.803,.880);
    const vec3 limit=vec3(1.147,1.264,1.312);
    const float power=2.078461;
    vec3 scale=(limit-threshold)/pow(pow((limit-threshold)/(1.-threshold),vec3(power))-1.,vec3(1./power));
    vec3 over=max(1.-x/peak-threshold,vec3(0.));
    x+=peak*over*(1.-pow(1.+pow(over/scale,vec3(power)),vec3(-1./power)));
    float satGlow=smoothstep(.2,.6,1.-min(x.r,min(x.g,x.b))/peak);
    x*=1.+.12*satGlow*(1.-smoothstep(.05333,.16,dot(x,vec3(.333333))));
    vec3 cv=kappaScale(pow(x,vec3(.95)))/kappaScale(vec3(12.5663706));
    cv=mix(vec3(dot(cv,vec3(.27223,.67408,.05369))),cv,.89);
    vec3 display=clamp(to709*cv,0.,1.);
    return mix(12.92*display,1.055*pow(display,vec3(1./2.4))-.055,step(vec3(.0031308),display));
}

// AgX display encoding, matched to the local IterationT Final.glsl
// settings (13 stops, 18% grey, 2.3 input gain and blue correction).
// Matrices below use column vectors. Output is already display encoded.
vec3 clearDayAgX(vec3 light){
    vec3 inputRGB=max(light,vec3(0.));
    inputRGB.b+=.0072558*(inputRGB.b-inputRGB.r);
    const mat3 inset=mat3(.84247906,.04232824,.04237565,
                          .07843360,.87846864,.07843360,
                          .07922375,.07916613,.87914297);
    const mat3 outset=mat3(1.19687901,-.05289685,-.05297164,
                           -.09802088,1.15190313,-.09804345,
                           -.09902974,-.09896118,1.15107367);
    vec3 stops=log2(max(inset*inputRGB*(2.3/.18),vec3(.00001)));
    vec3 x=clamp(.5+stops/13.,0.,1.);
    vec3 xx=x*x;
    vec3 contrast=(xx*(xx*(xx*15.5-x*40.14+31.96)-6.868*x+.4298)+.1191*x-.00232);
    return clamp(outset*contrast,0.,1.);
}

vec3 energy(sampler2D source,vec2 uv){
    vec3 c=texture(source,uv).rgb;
    return 3.*c*c;
}
vec3 halo(sampler2D source,vec2 uv,float radius){
    vec2 d=radius/vec2(textureSize(source,0));
    vec2 axis=vec2(d.x,-d.y);
    vec3 L=energy(source,uv)*.20;
    L+=(energy(source,uv+d)+energy(source,uv-d)+energy(source,uv+axis)+energy(source,uv-axis))*.116;
    d*=1.53;
    L+=(energy(source,uv+vec2(d.x,0.))+energy(source,uv-vec2(d.x,0.))
       +energy(source,uv+vec2(0.,d.y))+energy(source,uv-vec2(0.,d.y)))*.084;
    return L;
}
vec3 diffusion(vec2 uv,vec3 scene){
    vec3 tight=halo(NearSampler,uv,.84);
    vec3 soft=halo(MidSampler,uv,1.15);
    vec3 broad=halo(FarSampler,uv,1.46);
    vec3 spread=.50*tight+.32*soft+.18*broad;
    // Film backscatter is most noticeable on the dark side of bright edges.
    float mask=1.-smoothstep(.06,.68,luma(scene));
    vec3 halation=vec3(1.,.254,.075)*max(0.,soft.r*.78+broad.r*.35-scene.r*.12);
    float wet=solOrigin.z;
    vec3 light=spread*mix(1.48,1.84,wet)+mask*halation*.63*solLens.z;
    // Horizontal glare only around high-energy emitters.
    if(solLens.y>.001){
        vec3 streak=vec3(0.);
        for(int i=1;i<=6;i++){
            float s=float(i);
            vec2 dx=vec2(s*(.003+.00091*s)*ScreenSize.y/ScreenSize.x,0.);
            vec3 pair=energy(MidSampler,uv+dx)+energy(MidSampler,uv-dx);
            streak+=max(pair-.085,vec3(0.))*.069*exp(-s*.36);
        }
        light+=streak*vec3(.69,.85,1.)*solLens.y;
    }
    return light*solFilm.w;
}
vec3 sunLens(vec2 uv,float visibility){
    if(visibility<=.001 || solLens.y<=.001)return vec3(0.);
    vec2 aspect=vec2(ScreenSize.x/ScreenSize.y,1.);
    vec4 clip=solVP*vec4(sunDir(),0.);
    vec2 sun=.5*clip.xy/max(.001,clip.w)*aspect;
    vec2 xy=(uv-.5)*aspect;
    vec2 delta=xy-sun;
    float radius=length(delta);
    float axis=atan(delta.y,delta.x+1e-6);
    float blades=pow(abs(cos(5.*axis+.27)),29.);
    float streak=exp(-abs(delta.y)*315.-abs(delta.x)*8.4);
    vec3 aura=vec3(1.,.89,.69)*(.22*exp(-radius*9.5)+.46*exp(-radius*19.)*blades);
    aura+=vec3(.64,.77,.94)*.14*streak;
    // Soft internal reflections follow the optical axis.
    float ghost=length(xy+sun*.47);
    float ring=length(xy+sun*1.14);
    float falloff=smoothstep(.04,.40,length(sun));
    vec3 glass=vec3(.26,.64,.59)*.014*exp(-ghost*ghost*174.);
    glass+=vec3(.99,.48,.20)*.012*exp(-95.*abs(ring-.073))*exp(-ring*5.);
    return (aura*mix(beam(),vec3(1.),.38)+glass*falloff)*visibility*solLens.y;
}

// A narrow core keeps edges legible. A wider skirt softens contrast
// progressively towards the corners, in proportion to the image height.
vec3 lensImage(vec2 uv,vec4 center,float noon){
    vec3 direct=toLinear(center);
    vec2 field=uv*2.-1.;
    float radius=dot(field,field)*.5;
    float softness=solGlass.x*(.24+.76*noon+.16*roseDusk())*(1.-.67*solOrigin.z);
    vec2 px=vec2(ScreenSize.y/ScreenSize.x,1.)/800.;
    if(solGlass.w>.001){
        // Mild radial dispersion. The optical centre stays registered.
        vec2 shift=px*solGlass.w*field*radius*2.15;
        vec2 rb=vec2(toLinear(texture(InSampler,uv+shift)).r,
                     toLinear(texture(InSampler,uv-shift)).b);
        direct.rb=mix(direct.rb,rb,.81);
    }
    if(softness<=.001)return direct;
    // Combine the inner and outer taps of each axis by bilinear
    // interpolation. Both axes must include odd pixel offsets to
    // suppress checkerboard patterns in distant alpha-tested leaves.
    vec2 stepUV=px*(1.04+.22*softness+.17*radius);
    vec2 crossUV=vec2(stepUV.x,-stepUV.y);
    vec3 diagonal=toLinear(texture(InSampler,uv+stepUV))+toLinear(texture(InSampler,uv-stepUV))
              +toLinear(texture(InSampler,uv+crossUV))+toLinear(texture(InSampler,uv-crossUV));
    vec2 t=stepUV;
    vec3 axial=toLinear(texture(InSampler,uv+vec2(t.x,0.)))+toLinear(texture(InSampler,uv-vec2(t.x,0.)))
             +toLinear(texture(InSampler,uv+vec2(0.,t.y)))+toLinear(texture(InSampler,uv-vec2(0.,t.y)));
    vec3 soft=.09*diagonal+.12*axial+.16*direct;
    // Keep fine glints and delicate dark twigs from turning into bright dots.
    float difference=abs(luma(soft)-luma(direct));
    float strength=min(.94,softness*(1.04+.18*radius))*(1.-.30*smoothstep(.09,.54,difference));
    return mix(direct,soft,strength);
}

vec3 diffusedScene(vec2 uv,vec3 L,float noon){
    float power=solGlass.y*(.23+.77*noon+.20*roseDusk())*(1.-.75*solOrigin.z);
    if(power<=.001)return L;
    vec3 field=halo(ScatterSampler,uv,.89)*(2./3.);
    vec3 wide=halo(ScatterSampler,uv,2.62)*(2./3.);
    // Shift a little energy from the brightest side of an edge into
    // adjacent areas. Attenuate the spread over the deepest shadows.
    vec3 tint=mix(vec3(1.),vec3(1.13,.99,.80),solDay.x*noon);
    vec3 scattered=mix(field,wide,.39)*tint;
    float toe=.23+.77*smoothstep(.003,.060,luma(L));
    vec3 spread=max(scattered-L*.73,vec3(0.));
    return L+power*(.144*spread*toe+.055*field*tint);
}

float emulsion(vec2 pixel,float y){
    // Grain is most visible at intermediate density. Run on a film
    // cadence and share it across channels to avoid coloured sparkle.
    float frame=mod(floor(24.*solClock.x),97.);
    vec2 p=floor(pixel/(1.+2.*solTuning.y));
    vec2 seed=vec2(frame*3.71,frame*8.27);
    float n=solHash(p+seed)+solHash(p.yx-seed+17.1)-1.;
    return n*solGlass.z*.062*smoothstep(.008,.146,y)*(1.-.85*smoothstep(.74,1.,y));
}
void main(){
    vec4 raw=texture(InSampler,texCoord);
    if(solSun.w<.5){fragColor=vec4(raw.rgb,1.);return;}
    vec2 meter=texelFetch(MeterSampler,ivec2(0),0).rg;
    float noonLight=openDay();
    vec3 L=lensImage(texCoord,raw,noonLight);
    L=diffusedScene(texCoord,L,noonLight);
    if(solFilm.w>.001)L+=diffusion(texCoord,L);
    L+=sunLens(texCoord,meter.y);
    float ev=(meter.x-.25)*4.*solGrade.y;
    vec2 xy=2.*texCoord-1.;
    float corner=smoothstep(.24,2.10,dot(xy,xy));
    L*=exp2(ev-.84*corner*solLens.x)*solFilm.x*solFilm.x;
    bool kappa=solBounce.w>.015;
    float clearGrade=kappa?0.:solSkyLook.x*solSun.z*solSun.z*smoothstep(.22,.62,solSun.y)
        *smoothstep(.04,.71,solClimate.y)*(1.-solOrigin.z);
    float y=luma(L);
    // Reduce night exposure after metering, retaining luminous points
    // and the immediate amber pool around a torch.
    float nocturne=nightSky()*solCelestial.w;
    float keep=max(smoothstep(.066,.42,y),smoothstep(.009,.079,L.r-L.b));
    float dark=nocturne*(1.-.96*keep)*(.32+.68*solClimate.y);
    // Allow a little more exposure for the silver sky and reflected
    // moonlight, leaving the deepest terrestrial shadows undisturbed.
    float silver=solTuning.x*smoothstep(.011,.102,y)*nightSky()*solSun.z;
    dark*=1.-.36*silver;
    L*=exp2(-2.16*dark);
    y=luma(L);
    float scotopic=(1.-daylight())*exp(-y*32.);
    L=mix(L,y*vec3(.97,.999,1.025),scotopic*.52*(1.-keep));
    // Warm direct light and cool fill, tapering to neutral white and black.
    float fill=1.-smoothstep(.012,.19,y);
    float warm=smoothstep(.105,.61,y)*(1.-smoothstep(.84,1.65,y));
    L*=1.+vec3(-.022,.010,.038)*fill+vec3(.076,.014,-.058)*warm;
    // White balance before the display curve. Concentrate amber in
    // midtones, leaving dark ocean blues, moonlight and specular whites.
    float blue=smoothstep(.03,.46,(L.b-L.r)/(.05+y));
    float warmth=solSurfaceLook.w*smoothstep(.006,.145,y)*(1.-smoothstep(.92,2.4,y));
    warmth*=1.-.72*roseDusk();
    warmth*=mix(.53,1.,daylight())*(1.-.54*blue)*(1.-.65*solOrigin.z);
    // Fade back the static white balance in cool conditions. Keep
    // warm emissive blocks distinct from the surrounding blue light.
    float dim=max(nightSky()*solAuto.z,rainfall()*solAuto.w);
    warmth*=1.-dim*solAuto.x*solFilmLook.y*solClimate.y*(1.-smoothstep(.025,.31,L.r-L.b));
    L*=exp2(warmth*vec3(.355,.047,-.385));
    // Preserve shape in shaded water with a little midtone separation.
    L*=mix(.91,1.042,smoothstep(.028,.31,y)*daylight()+.66*(1.-daylight()));
    float p=2.+solGrade.x*4.;
    vec3 c;
    if(kappa){
        // Keep the bottom of the camera response clear of the spline's
        // black cutoff in moonlight, preserving Kappa's daylight whites.
        float lift=(.034+.087*nightSky())*(1.-smoothstep(.005,.096,luma(L)));
        c=kappaDisplay(L*1.25+lift*sqrt(max(L,vec3(0.))));
    }
    else{
        vec3 mapped=solBounce.w<.005?renewed(L*1.085,p):filmic(1.36*L+.019*sqrt(L));
        c=pow(max(mapped,vec3(.0)),vec3(1./2.2));
    }
    if(clearGrade>.001)c=mix(c,clearDayAgX(L),clearGrade);
    float grey=luma(c);
    // Apply contrast about the middle grey without clipping blacks.
    float gain=solFilm.y*(kappa?.915:1.)*(1.+daylight()*.058-.088*clearGrade);
    float value=grey<.45?.45*pow(max(1e-6,grey/.45),gain):1.-.55*pow(max(1e-6,(1.-grey)/.55),gain);
    c*=value/max(.0001,grey);
    float high=max(c.r,max(c.g,c.b)),low=min(c.r,min(c.g,c.b));
    float neutral=(1.-sat(high-low))*(1.-sat(high));
    float vibrance=solGrade.z*.30*sat(4.5*neutral*value);
    c=mix(vec3(value),c,solFilm.z*(1.+vibrance));
    c=mix(c,vec3(luma(c)),nightSky()*(1.-keep)*(.41-.33*silver));
    c+=vec3(.005,.0055,.006)*(1.-smoothstep(.01,.21,value));
    // Lavender shadow floor and rose midtones fade with the actual setting sun.
    float evening=roseDusk()*smoothstep(.02,.66,solClimate.y)*(1.-solOrigin.z);
    float shade=1.-smoothstep(.07,.55,value);
    vec3 twilight=mix(c,vec3(luma(c)),.105);
    c=mix(c,twilight*vec3(.963,.965,.996)+vec3(.069,.048,.095)*shade,evening);
    if(solFilmLook.y>0.)c=gradeDisplay(c);
    // Reduce residual cool bias in moonlit greys, preserving the hue
    // of warm lamps, underwater views and customised night cooling.
    float neutralNight=nightSky()*(1.-keep)*(1.-.81*silver)*(1.-solAuto.z)*solSun.z*(1.-solOrigin.z);
    float cool=max(0.,c.b-c.r);
    c+=vec3(.23,-.025,-.30)*cool*neutralNight;
    if(solGlass.z>.001)c+=emulsion(gl_FragCoord.xy,luma(c));
    c+=(solHash(gl_FragCoord.xy)-solHash(gl_FragCoord.yx+8.37))/255.;
    fragColor=vec4(clamp(c,0.,1.),1.);
}

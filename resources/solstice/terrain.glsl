bool solInside(vec4 rect){
    return all(greaterThanEqual(texCoord0,rect.xy)) && all(lessThanEqual(texCoord0,rect.zw)) && rect.z>rect.x;
}

// Water draws before the screen-space light map exists. Integrate the
// three cloud decks only for fragments inside the specular lobe.
float glintVisibility(vec3 wp){
    vec3 key=skyKey();
    if(solVolume.y<.001 || solAir.z<.001 || key.y<.042)return 1.;
    float depth=0.;
    for(int i=0;i<8;i++){
        float h=(float(i)+.5)*.125;
        float rise=cloudBase()+cloudSpan()*h-wp.y;
        if(rise>0.)depth+=densityCloud(cloudPoint(wp+key*rise/key.y),h,false)
            *cloudSpan()*(.041+.047*solVolume.y);
        rise=lowBase()+lowSpan()*h-wp.y;
        if(rise>0.)depth+=stratus(wp+key*rise/key.y,h)*lowSpan()*.058;
        rise=iceBase()+iceSpan()*h-wp.y;
        if(rise>0.)depth+=cirrus(wp+key*rise/key.y,h)*iceSpan()*.007;
        if(depth>32.*key.y)break;
    }
    return mix(1.,exp(-depth/(8.*key.y)),smoothstep(.042,.18,key.y)*.96);
}
vec4 solSurface(vec4 raw){
    vec3 dir=normalize(solsticeRel);
    vec3 wp=solsticeRel-CameraOffset+vec3(CameraBlockPos);
    vec3 pos=mapPosition(solsticeRel);
    float sky=sat(solsticeLight.y*1.065);
    float fire=sat(solsticeLight.x*1.065);
    bool water=solOrigin.w>.5 && (solInside(solBounds[0])||solInside(solBounds[1])||solInside(solBounds[2]));
    vec3 stepX=dFdx(solsticeRel),stepY=dFdy(solsticeRel);
    vec3 norm=normalize(cross(stepX,stepY)+vec3(1e-10));
    norm*=dot(norm,dir)>0.?-1.:1.;
    if(water){
        vec2 slope=waves(wp.xz,wp.y,dir);
        vec3 n=abs(norm.y)>.76?waterNormal(slope,dir)*sign(norm.y):norm;
        vec3 r=reflect(dir,n);
        float cosI=sat(dot(-dir,n));
        float fres=waterFresnel(cosI);
        float dep=waterDepth(pos.xz);
        float column=dep/sqrt(.438+.562*cosI*cosI);
        // Renewed models a more diffuse column. PTGI relies primarily on
        // chromatic extinction in the bed pass, leaving more detail below.
        float turbidity=useRenewed()?.172:(usePTGI()?.104:.143);
        float trans=exp(-column*turbidity*mix(2.26,.51,solLiquid.z));
        // Let light from the bed show through in the last metre near land.
        float littoral=1.-smoothstep(.65,3.8,dep);
        trans=mix(trans,sqrt(trans),littoral*.75);
        float river=solOptics.y*(1.-solOrigin.z);
        trans=mix(trans,pow(trans,.59),river*(1.-smoothstep(3.,11.,dep)));
        // The bed only receives its depth tint inside the local survey.
        // Further out let the body colour carry it, so distant shallows
        // stay turquoise instead of showing bare, sunlit sand.
        trans*=mix(.30,1.,surveyFade(pos.xz));
        float reflection=riverReflection(cosI,dep)*solLiquid.y*(.037+.963*fres)*smoothstep(.07,.82,sky);
        // Keep only the off-screen fallback contribution where the world pass
        // can resolve a reflection from the real scene.
        float survey=surveyFade(pos.xz);
        uint surfaceCell=solCell(pos.xz);
        if(solOrigin.z<.5 && solLiquid.y>.55 && abs(norm.y)>.76 && waterBlocks(surfaceCell)!=0u
                && abs(pos.y-heightOf(surfaceCell)+.12)<.13)
            reflection*=1.-.75*survey;
        // Air/water reciprocity. Outside Snell's window the underside
        // becomes a mirror, with the critical angle shifted by each wave.
        float airCos=sqrt(max(0.,1.-1.777*(1.-cosI*cosI)));
        if(solOrigin.z>.5){
            reflection=solLiquid.y*waterFresnel(airCos);
            trans=mix(.67,.96,solLiquid.z);
        }
        raw.a=clamp(1.-trans*(1.-reflection),.14-.078*river,.988);
        #ifndef OIT_ALPHA_ONLY
        float clearSun=lightSample(pos+vec3(0.,.135,0.))*sky*solSun.z*smoothstep(-.01,.12,solSun.y);
        vec3 shallow=mix(vec3(.041,.439,.396),vec3(.155,.54,.444),littoral);
        shallow=mix(shallow,mix(vec3(.016,.416,.391),vec3(.243,.672,.526),littoral),river);
        vec3 scatter=mix(mix(vec3(.007,.131,.164),vec3(.009,.186,.205),river),shallow,trans*trans)
            *(.23+.77*daylight())*(.14+.86*sky)*(.68+.32*clearSun);
        if(useRenewed())scatter=mix(scatter,vec3(.051,.334,.389)*(.13+.87*daylight())
            *(.24+.76*sky)*(.69+.31*clearSun),.43*(1.-littoral));
        if(usePTGI())scatter*=vec3(.84,.85,1.08);
        if(solOrigin.z>.5 && dir.y>.0){
            vec3 airRay=refract(dir,n,1.333);
            vec3 ceiling=vec3(.031,.153,.177)*(.16+.84*daylight())*(.22+.78*sky);
            if(airCos>.001 && sky>.02){
                vec3 dome=mix(horizon(airRay),zenithColor(daylight(),dusk(),solSun.z),sat(airRay.y));
                float disk=pow(sat(dot(airRay,sunDir())),920.)*clearSun;
                vec3 transmitted=dome*sky*.92+beam()*disk*1.6;
                ceiling=mix(ceiling,transmitted,1.-reflection);
            }
            raw.rgb=ceiling;
            return raw;
        }
        vec3 reflected=bankReflection(pos,r,reflectedAir(atmosphere(r,false),r,pos.y,airLimit()));
        float cosA=max(0.,dot(r,sunDir()));
        float glint=(pow(cosA,5900.)*7.2+pow(cosA,1470.)*1.85+pow(cosA,390.)*.46+pow(cosA,34.)*.055)*solWaves.z;
        vec3 spec=beam()*glint*clearSun*solLiquid.y;
        float moon=sat(dot(r,-sunDir()));
        float silver=pow(moon,1640.)*1.47+.28*pow(moon,135.)+.043*pow(moon,19.);
        spec+=vec3(.85,.89,.95)*silver*(1.-daylight())*solSun.z*sky*sky*solLiquid.y*solWaves.z;
        if(max(spec.r,spec.b)>.001)spec*=glintVisibility(wp);
        raw.rgb=mix(scatter,reflected,min(.996,reflection/raw.a))+spec;
        #endif
        return raw;
    }
    #ifndef OIT_ALPHA_ONLY
    float day=daylight();
    // Crossed quads of grass and flowers take the light of the ground they
    // grow on. Their own diagonal faces would flicker between lit and dark.
    bool plant=max(abs(norm.x),max(abs(norm.y),abs(norm.z)))<.92;
    if(plant){
        norm=vec3(0.,1.,0.);
        // Less light reaches the foot of a tuft than its tips.
        float foot=pos.y-heightOf(solCell(pos.xz));
        float rooted=surveyFade(pos.xz)*step(-.12,foot)*(1.-smoothstep(.95,1.25,foot));
        raw.rgb*=mix(.90,mix(.60,.97,smoothstep(-.05,.85,foot)),rooted);
    }
    float shadow=max(shade(pos,norm,sky,stepX,stepY),avatarShadow(pos,sky));
    float skyLevel=sat(solsticeLight.y*1.0667-.0333),blockLevel=sat(solsticeLight.x*1.0667-.0333);
    // Take the game's own light and its fixed shading per face back out.
    // What remains is the colour of the material, with the corners darkened.
    vec3 baked=gameLight(skyLevel,blockLevel);
    vec3 surface=raw.rgb/(baked*(plant?1.:faceShade(norm)));
    // Night vision lights everything evenly. Leave that alone.
    float lifted=smoothstep(1.35,2.2,max(raw.r,max(raw.g,raw.b))/max(.02,baked.r));
    surface=min(surface,vec3(1.));
    uint above=solCell((pos+norm*.3).xz);
    float roofed=foliage(above)?0.:step(pos.y+norm.y*.3+.6,solidTop(above));
    shadow=max(shadow,roofShadow(pos+norm*.02,skyLevel,shadow)*castPower());
    // The look is set on level ground, once in sunlight and once in shade.
    // Every other surface follows from those two by geometry.
    vec3 lit,dim;
    groundLight(lit,dim);
    vec3 skyE=dim*dim,sunE=sunEnergy(lit,dim);
    float hidden=sat(shadow/max(.05,castPower()));
    // Leaves let part of the sky through, and grass has no single side.
    float facing=sat(dot(norm,sunDir())*mix(1.,.80,sat(norm.y))+.20*sat(norm.y)+.012);
    if(plant)facing*=.80;
    vec3 sunlight=sunE*facing*(norm.y>.5?1.:.86)*(1.-hidden)*smoothstep(.03,.16,skyLevel);
    // Under water, and past the surveyed area where nothing is known about
    // roofs, sunlight fades with the sky light level instead.
    float sunk=step(.5,float(waterBlocks(above)))*step(pos.y,heightOf(above)-.12);
    sunlight*=mix(smoothstep(.30,.97,skyLevel),1.,surveyFade(pos.xz)*(1.-sunk));
    float dayPart=smoothstep(-.05,.2,solSun.y);
    vec3 moon=gameLight(skyLevel,0.);
    vec3 fill=mix(moon*moon,outsideLight(norm,skyLevel,skyE,sunE,surveyFade(pos.xz)*(1.-.6*roofed)),dayPart);
    vec3 energy=sunlight*dayPart+fill;
    float self=emissionAt(pos-norm*.021);
    energy+=lampLight(pos,norm,blockLevel,self)+carriedLight(pos,norm);
    vec3 lightened=surface*sqrt(max(energy,vec3(1.e-5)));
    float moonFace=sat(-dot(norm,sunDir()));
    lightened+=vec3(.037,.039,.043)*sky*sky*(1.-day)*(.43+1.16*moonFace*solSun.z*lightSample(pos+norm*.18));
    raw.rgb=mix(lightened,raw.rgb,lifted);
    float bright=smoothstep(.35,.97,sky)*dayPart;
    if(solThin>.4 && solBounce.z>.0){
        float back=sat(dot(dir,sunDir()));
        float through=(.22+.78*sat(-dot(norm,sunDir())))*(.21+1.20*pow(back,4.));
        raw.rgb+=sqrt(max(raw.rgb,vec3(0.)))*vec3(.77,.85,.39)*beam()*through
            *sky*solSun.z*solBounce.z*smoothstep(.0,.18,solSun.y)*(1.-shadow*.72);
    }
    if(solOrigin.w>.5){
        uint column=solCell(pos.xz);
        float dep=heightOf(column)-wp.y-.12;
        if((waterBlocks(column))>0u && dep>.05 && dep<float(waterBlocks(column))+.15){
            vec3 tint=exp(-vec3(.19,.060,.030)*dep*(1.20-solLiquid.z*.70));
            float sun=lightSample(pos+norm*.11)*solSun.z*smoothstep(.035,.18,solSun.y);
            float ca=causticField(wp.xz,dep)*solLiquid.w*(2.6-1.6*solLiquid.w)*sun*sqrt(sky);
            raw.rgb+=vec3(.105,.160,.145)*ca;
            // Filter the bed itself so seagrass and sand retain their contrast.
            float river=solOptics.y*(1.-solOrigin.z);
            vec3 filtered=exp(-vec3(.341,.061,.048)*dep*(1.16-.62*solLiquid.z));
            // Absorption adapted from Renewed composite2.fsh and PTGI
            // HRR 3 lib/Common.inc, scaled for the Solstice scene buffer.
            if(useRenewed())filtered=pow(vec3(.396,.7425,.99),vec3(.25+.25*dep));
            if(usePTGI())filtered=exp(-vec3(.25,.04,.01)*dep);
            raw.rgb*=mix(tint,filtered,river)+vec3(.72,.91,.87)*ca;
            float clearBed=river*sky*day*solSun.z*(.39+.61*sun);
            raw.rgb*=1.+vec3(.034,.32,.239)*clearBed;
            raw.rgb+=vec3(.018,.11,.081)*clearBed*(1.-exp(-.65*dep));
            // Diffuse sky fill on shallow sand, including faces that
            // receive no direct sunlight. Fall off below the first steps.
            float shelf=river*day*sqrt(sky)*(1.-smoothstep(2.5,6.5,dep));
            raw.rgb*=mix(vec3(1.),vec3(.560,.905,.830),shelf*smoothstep(.02,.55,dep));
            raw.rgb+=vec3(.016,.082,.068)*shelf*(.5+.5*norm.y);
        }
    }
    // Give bright diffuse materials more headroom, especially pale
    // sand and snow. Roll channels off before the display transform.
    float protection=clearSunlight()*solGlass.y*bright*(1.-fire);
    vec3 shoulder=max(raw.rgb-.41,vec3(0.));
    vec3 diffuseKnee=min(raw.rgb,vec3(.41))+shoulder/(1.+shoulder*1.26);
    vec3 excess=max(raw.rgb-.68,vec3(0.));
    raw.rgb=min(raw.rgb,vec3(.68))+.32*(1.-exp(-3.125*excess));
    raw.rgb=mix(raw.rgb,diffuseKnee,protection);
    // Glass and ice need their alpha. Everything solid has none.
    if(raw.a>.995 || (solThin>.4 && raw.a>=.5)){
        float bare=dot(surface,vec3(.2125,.7154,.0721)),shown=dot(raw.rgb,vec3(.2125,.7154,.0721));
        float e=shown/max(.004,bare);
        raw.a=codeEnergy(e*e)+(solHash(gl_FragCoord.xy+3.7)-.5)/255.;
    }
    #endif
    return raw;
}

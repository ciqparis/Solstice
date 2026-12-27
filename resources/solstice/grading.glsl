// Display-referred grading. The tone mappers share this pass.
// Off and untouched Neutral leave the preceding transfer function intact.
vec3 gradeHue(float degrees){
    vec3 wheel=abs(fract(degrees/360.+vec3(0.,2./3.,1./3.))*6.-3.);
    vec3 rgb=clamp(wheel-1.,0.,1.);
    return rgb-luma(rgb);
}

// Keep the hue direction when a channel reaches the display gamut.
vec3 gradeGamut(vec3 rgb,float y){
    vec3 d=rgb-y;
    float hi=max(max(d.r,d.g),max(.00001,d.b));
    float lo=max(max(-d.r,-d.g),max(.00001,-d.b));
    return y+d*min(1.,min((1.-y)/hi,y/lo));
}

// Sun-faded print response. Bend greens towards olive in sunlight,
// protect cyan water, and let the brightest paper whites turn ivory.
vec3 summerPrint(vec3 c,float strength){
    float y=luma(c);
    float mid=smoothstep(.04,.40,y)*(1.-smoothstep(.72,1.,y));
    float high=smoothstep(.36,.92,y);
    float blue=smoothstep(.022,.285,c.b-c.r);
    float aqua=blue*smoothstep(-.07,.15,c.g-c.b);
    float grass=smoothstep(.02,.26,c.g-max(c.r,c.b));
    float sun=strength*(1.-.86*aqua);
    vec3 outRGB=c;
    outRGB=mix(outRGB,vec3(y),.098*mid+.14*high+.08*grass*mid);
    vec3 shift=vec3(.076,.015,-.072)*mid+vec3(.062,.014,-.085)*high;
    // Only sunlit midtones need the full warm response. Keep
    // the sky, cool shade and pale whites close to the camera grade.
    shift*=smoothstep(.10,.36,y)*(1.-.76*blue)*(1.-.22*high);
    shift+=vec3(.091,.003,-.016)*grass*mid;
    outRGB+=shift;
    // A small toe and rounded shoulder keep the dynamic range natural.
    float density=.012*(1.-smoothstep(.01,.18,y))-.039*smoothstep(.025,.19,y)*(1.-smoothstep(.20,.42,y));
    outRGB+=density*vec3(.9,1.,1.04);
    outRGB+=vec3(.014,.019,.016)*smoothstep(.11,.56,y)*blue;
    vec3 excess=max(outRGB-.87,vec3(0.));
    outRGB=min(outRGB,vec3(.87))+.13*(1.-exp(-excess/.13));
    return mix(c,clamp(outRGB,0.,1.),sun);
}
vec3 gradeDisplay(vec3 source){
    int film=int(solFilmLook.x*100.+.5);
    float amount=solFilmLook.y;
    float tint=solFilmLook.z*2.-1., fade=solFilmLook.w;
    vec2 channels=solSelective.xy*2.-1.;
    vec3 density=vec3(solSelective.w,solToning.y,solToning.w);
    float autoMix=film==5?0.:solAuto.x*(.10+.90*solClimate.y)*(1.-.75*solOrigin.z);
    float noon=smoothstep(.23,.71,solSun.y)*solSun.z*solSun.z;
    float golden=(1.-.65*roseDusk())*lowSun()*solSun.z*solSun.z*solAuto.y;
    float night=nightSky()*solAuto.z;
    float rain=rainfall()*solAuto.w;
    if(film==0 && autoMix*(golden+night+rain+noon*(solDiurnal.x+solDiurnal.y+solDay.x))+abs(tint)+fade+length(channels)+length(density)<.00001)return source;
    vec3 base=clamp(source,0.,1.);
    float y=luma(base);
    // Broad, overlapping luminance ranges smooth the transition on skies.
    float shadows=1.-smoothstep(.10,.51,y);
    float highlights=smoothstep(.48,.91,y);
    vec3 zones=vec3(shadows,1.-shadows-highlights,highlights);
    float slope=0.,satScale=1.;
    vec3 dark=vec3(0.),mid=vec3(0.),bright=vec3(0.);
    if(film==1){
        // Amber. Deep petrol shadows, honey mids, soft warm whites.
        dark=vec3(-.052,.018,.036);
        mid=vec3(.039,.004,-.043);
        bright=vec3(.065,.015,-.065);
        channels+=vec2(.13,.21);
        slope=.13; satScale=1.035;
    }else if(film==2){
        // Coast. Cooler marine hues and a gentle lifted toe.
        dark=vec3(-.060,.032,.069);
        mid=vec3(-.042,.024,.044);
        bright=vec3(.019,.026,.004);
        channels+=vec2(-.29,.54);
        slope=.075; satScale=1.07; fade+=.13;
    }else if(film==3){
        // Alpine. Dense forest greens and clean daylight.
        dark=vec3(-.034,.010,.008);
        mid=vec3(.005,.037,-.014);
        bright=vec3(.04,.023,-.009);
        channels+=vec2(-.42,-.13);
        slope=.23; satScale=1.13;
    }else if(film==4){
        // Dusk. Violet shade and a rose shoulder.
        dark=vec3(.027,-.023,.085);
        mid=vec3(.060,-.025,.018);
        bright=vec3(.092,.008,-.047);
        channels+=vec2(.42,-.24);
        slope=.055; satScale=.94; fade+=.21;
    }else if(film==5){
        // Silver. Panchromatic at full strength, toning still applies.
        slope=.31; satScale=0.;
    }else if(film==6){
        // Natural. Neutral sun, cyan skylight, restrained vegetation.
        // Leave the colour of lamps intact in the low end at night.
        dark=vec3(-.040,.014,.026)*daylight();
        mid=vec3(-.027,.007,.018)*daylight();
        bright=vec3(-.022,.001,.012)*daylight();
        // Clear daylight is left to the camera curve. Only a trace of the
        // cool print remains, so stone, sand and cloud read as neutral.
        float plainDay=openDay();
        dark*=1.-.72*plainDay;mid*=1.-.82*plainDay;bright*=1.-.92*plainDay;
        // Olive meadows at golden hour, natural leaf green at noon.
        channels+=vec2(.12+.65*goldenHour(),.33-.25*plainDay)*daylight();
        satScale=.94+.13*nightSky();
    }
    vec3 bias=dark*zones.x+mid*zones.y+bright*zones.z;
    // Clear low sun colours the mids and shoulder. In bad weather
    // dial back the stock warm look before introducing the cooler fill.
    float protect=smoothstep(.04,.40,base.r-base.b)*smoothstep(.14,.66,y);
    float cool=max(night,rain)*(1.-.94*protect);
    float waterBlue=smoothstep(.05,.34,base.b-base.r);
    vec3 sunset=vec3(.118,.021,-.088)*golden*(1.-.69*waterBlue)
               *(.25*zones.x+zones.y+.88*zones.z);
    vec3 moon=vec3(-.052,-.007,.102)*night*(.66+.34*zones.x);
    vec3 overcast=vec3(-.038,.002,.046)*rain*(1.+.21*storm());
    bias*=1.-autoMix*cool*.81;
    bias+=autoMix*(sunset+(1.-.94*protect)*(moon*(1.-.66*rain)+overcast));
    satScale*=1.-autoMix*rain*(.14+.09*storm())*(1.-protect);
    float sunGrade=noon*autoMix;
    // The daylight transform already separates the shadow tones.
    // Back off the baked film tint and keep blue skies and foliage distinct.
    float filmDay=noon*(solBounce.w>.015?.86:solSkyLook.x)*solClimate.y*(1.-solOrigin.z);
    bias*=1.-.51*filmDay;
    slope*=1.-.61*filmDay;
    slope+=.48*solDiurnal.y*sunGrade*(1.-.58*filmDay);
    bias+=vec3(.067,.009,-.071)*sunGrade*solDiurnal.x*(.24*zones.x+zones.y+.61*zones.z)*(1.-.79*waterBlue);
    satScale*=1.-sunGrade*(.058+.12*smoothstep(.02,.23,base.g-max(base.r,base.b)));
    // Signed channel controls target chroma, leaving neutral stone alone.
    float green=max(0.,base.g-max(base.r,base.b));
    float blue=max(0.,base.b-base.r)*smoothstep(-.05,.14,base.b-base.g+.05);
    vec3 chroma=(base-y)+channels.x*green*vec3(.76,-.07,-.41)
                       +channels.y*blue*vec3(-.12,.51,-.22);
    bias+=tint*vec3(.076,-.073,.063);
    if(density.x>.0)bias+=gradeHue(solSelective.z*100.)*(.23*density.x*zones.x);
    if(density.y>.0)bias+=gradeHue(solToning.x*100.)*(.23*density.y*zones.y);
    if(density.z>.0)bias+=gradeHue(solToning.z*100.)*(.23*density.z*zones.z);
    // Work around the current brightness. Keep neutral extremes and
    // moderate the strength in moonlight and near saturated lamp cores.
    float mask=smoothstep(.01,.20,y)*(1.-smoothstep(.79,1.,y));
    float tone=y+slope*y*(1.-y)*(2.*y-1.);
    tone+=min(1.,fade)*.145*(1.-smoothstep(0.,.57,y));
    vec3 target=tone+satScale*(chroma-luma(chroma))+(bias-luma(bias))*mask;
    vec3 graded=gradeGamut(target,tone);
    if(film==6){
        float plainDay=openDay();
        float outdoors=daylight()*smoothstep(.015,.66,solClimate.y)*(1.-solOrigin.z);
        float sunlit=outdoors*(1.-.76*roseDusk());
        // Lift the toe to the cool colour of open shade, then compress
        // sunlit midtones and whites with a continuous shoulder.
        vec3 toe=vec3(.006,.015,.021)*(1.-smoothstep(.015,.445,y));
        vec3 emulsion=graded*vec3(.945,.958,.962)+toe;
        float grass=smoothstep(.021,.17,graded.g-graded.b)*smoothstep(.29,.64,y);
        emulsion+=mix(vec3(-.018,-.052,-.078),vec3(-.046,-.062,-.088),plainDay)*grass;
        emulsion-=vec3(.030,.040,.062)*smoothstep(.52,.98,y);
        float skyBlue=smoothstep(.032,.19,graded.b-graded.r)*smoothstep(.34,.62,y);
        emulsion*=1.-vec3(.14,.11,.10)*skyBlue;
        graded=mix(graded,emulsion,sunlit);
    }
    float printAmount=solDay.x*openDay()*min(1.,1.34*autoMix);
    if(printAmount>.001)graded=summerPrint(graded,printAmount);
    return mix(base,graded,amount);
}

// Shared by the world composite, the reflective ground film and water.
// Distances are in blocks. The last part of the atmosphere extends beyond
// loaded chunks so visibility doesn't jump when render distance changes.
float airLimit(){
    return clamp(max(380.,solClock.w*1.12),380.,760.);
}
float dampAir(){
    return solMist.y*(rainfall()+.44*storm()+.28*max(0.,solClock.y-rainfall()));
}
float airScale(){
    float twilight=lowSun()*solSun.z;
    return (17.+69.*solMist.x)*(1.-.26*twilight)+10.*dampAir();
}
float extinctionRate(){
    float twilight=lowSun()*(.56+.44*solSun.z)*(1.-.40*roseDusk());
    return solAir.x*(.00305+.0033*twilight+.0081*dampAir()+.00065*nightSky());
}
// Spectral extinction combines the old land-scatter control with haze.
// Both act on air in front of geometry and on air behind the silhouette.
vec3 airExtinction(){
    float rayleigh=solDetail.y*(.24+.76*daylight())*solSun.z;
    return extinctionRate()*(1.+rayleigh*vec3(.31,.56,.87));
}
vec3 skyLightInAir(vec3 d){
    float facing=sat(dot(d,sunDir()));
    float day=daylight();
    float moon=pow(sat(dot(-sunDir(),d)),9.)*nightSky()*solSun.z;
    vec3 fill=horizon(d)*(.71+.17*day+.064*facing);
    fill=mix(fill,vec3(.335,.414,.525)*(.15+.85*day),rainfall()*.57);
    // Look through progressively less warm dust on upward paths.
    // The same angular transition applies to slopes, clouds and water.
    float upper=smoothstep(.10,.60,d.y);
    vec3 high=zenithColor(day,dusk(),solSun.z);
    fill=mix(fill,high,upper*(.25+.46*lowSun()*solSun.z));
    vec3 duskAir=mix(vec3(.262,.205,.330),vec3(.480,.360,.385),smoothstep(.01,.20,d.y));
    fill=mix(fill,duskAir+vec3(.055,.024,.016)*facing,roseDusk());
    // Clear air stays blue and darker than the sky behind it, so far
    // slopes keep their shape. A low sun turns the same air to honey.
    float golden=solDay.x*clearSunlight();
    vec3 ochre=mix(vec3(.673,.685,.704),vec3(.917,.822,.710),facing*facing);
    fill=mix(fill,ochre,.39*golden*(1.-.74*upper));
    // Daytime aerosol has a cooler, neutral fill away from the sun.
    vec3 diffuseSky=mix(vec3(.332,.432,.530),vec3(.540,.598,.640),facing*facing);
    fill=mix(fill,diffuseSky,clearSunlight()*.80*(1.-.5*upper));
    vec3 honey=mix(vec3(.470,.490,.500),vec3(.965,.805,.520),smoothstep(.0,.96,facing));
    fill=mix(fill,honey,goldenHour()*.80*(1.-.62*upper));
    fill+=vec3(.036,.039,.043)*moon;
    return fill*(1.-.24*storm())*solRain.z;
}
vec3 directInAir(vec3 d){
    float facing=sat(dot(d,sunDir()));
    float forward=.16*pow(facing,4.)+.22*pow(facing,15.)+.17*pow(facing,65.);
    float sun=smoothstep(-.125,.095,solSun.y)*solSun.z;
    vec3 sunlight=beam()*mix(vec3(1.),vec3(1.22,1.045,.834),solDay.x*clearSunlight());
    return sunlight*sun*(1.-.78*roseDusk())*solVolume.w*(.076+forward*(.34+.48*lowSun()))
        *(1.-.49*smoothstep(.13,.5,d.y));
}
// Cheap single-column approximation for the reflected ray only. The
// camera-to-surface path still gets the full integration in world.fsh.
vec3 reflectedAir(vec3 base,vec3 d,float height,float path){
    float h=max(0.,height-64.)/airScale();
    float rise=max(0.,d.y)*path/airScale();
    float column=path*exp(-h)*(rise<.001?1.:(1.-exp(-rise))/rise);
    column*=1.+solDay.y*.49*smoothstep(12.,102.,path)*(1.-.62*clearSunlight());
    vec3 pass=exp(-airExtinction()*column*(.41+.75*solMist.z));
    vec3 scatter=skyLightInAir(d)+directInAir(d);
    float glow=solTuning.x*skyGlow()*solSun.z*smoothstep(.88,1.,path/airLimit());
    return mix(scatter,base,mix(pass,vec3(1.),glow));
}

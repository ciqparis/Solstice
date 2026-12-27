layout(std140) uniform Globals {
    ivec3 CameraBlockPos; float GlintAlpha;
    vec3 CameraOffset; float GameTime;
    vec2 ScreenSize; int MenuBlurRadius; int UseRgss;
    vec4 solSun, solOrigin, solClock, solMapSun;
    vec4 solBounds[27];
    vec4 solLighting, solAir, solLiquid, solFilm, solRain;
    vec4 solBounce, solVolume, solOcean, solDetail, solWaves;
    vec4 solGrade, solLens, solSurfaceLook;
    vec4 solFilmLook, solSelective, solToning;
    vec4 solAuto, solMist, solCelestial, solDiurnal, solLayers, solSkyLook, solOptics;
    vec4 solGlass, solDay, solClimate;
    mat4 solVP, solInv, solPrevious;
    uvec4 solMap[1600];
    uvec4 solDepth[1920];
    uvec4 solLights[256];
    uvec4 solClusters[175];
    uvec4 solLamps[64];
};

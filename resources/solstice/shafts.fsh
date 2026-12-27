#version 330
#extension GL_ARB_separate_shader_objects : require
// SOLSTICE
uniform sampler2D CloudMapSampler;
layout(location=0) in vec2 texCoord;
layout(location=0) out vec4 fragColor;
// Integrate illuminated aerosol in four distance intervals. The world
// pass truncates the result at scene depth so it can be filtered without
// a discontinuity at the edge of every branch.
void main(){
    fragColor=vec4(0.);
    if(solSun.w<.5 || solOrigin.z>.5 || solSun.y<=.065 || solSun.z<.02 ||
       solAir.z<.001 || solVolume.y<.001 || solSkyLook.w*solAir.y*solVolume.x<.0001)return;
    vec3 d=normalize((solInv*vec4(texCoord*2.-1.,.000001,1.)).xyz);
    vec3 eye=vec3(CameraBlockPos)-CameraOffset;
    vec2 start=(cloudPlane(eye)-lightCenter())/cloudWidth;
    vec2 stepUV=cloudPlane(d)/cloudWidth;
    float base=cloudBase();
    if(eye.y>base+20. || d.y<-.42)return;
    float jitter=.40+.2*solHash(gl_FragCoord.xy);
    vec4 lit=vec4(0.);
    int n=6+int(10.*solVolume.x);
    float begin=0.;
    const vec4 ends=vec4(55.,126.,220.,340.);
    for(int band=0;band<4;band++){
        float width=ends[band]-begin;
        float sum=0.;
        for(int i=0;i<16;i++){
            if(i>=n)break;
            float t=begin+width*(float(i)+jitter)/float(n);
            float y=eye.y+d.y*t;
            if(y>base+13. || y<36.)break;
            vec2 uv=start+t*stepUV;
            float edge=1.-smoothstep(.415,.497,max(abs(uv.x),abs(uv.y)));
            vec3 tr=textureLod(CloudMapSampler,.5+clamp(uv,vec2(-.49),vec2(.49)),0.).rgb;
            float sun=tr.g*tr.b*mix(tr.r,1.,smoothstep(lowBase(),lowBase()+lowSpan(),y));
            float air=smoothstep(38.,64.,y)*(1.-smoothstep(base-19.,base+13.,y));
            sum+=edge*air*sun;
        }
        lit[band]=sum/float(n);
        begin=ends[band];
    }
    fragColor=lit;
}

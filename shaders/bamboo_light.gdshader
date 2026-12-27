shader_type spatial;
render_mode unshaded, fog_disabled, blend_add, depth_draw_never, cull_disabled;
uniform float intensity;
uniform float clock;
uniform float ignite;
varying vec4 flight;
void vertex(){
    flight=INSTANCE_CUSTOM;
}
void fragment(){
    float x=UV.x;
    float y=abs(UV.y);
    float tip=length(UV-vec2(.993,0.));
    float pulse=exp(-abs(fract(clock*.42+flight.y*3.)*1.66-.31-x)*15.);
    float blade=smoothstep(.13,.31,x)*(1.-smoothstep(.86,1.07,x));
    float sheath=blade*(.20*exp(-y*30.)+.069*exp(-y*13.));
    float wake=smoothstep(-.45,.11,x)*(1.-smoothstep(.06,.31,x))*exp(-y*57.);
    vec3 jade=vec3(.08,.89,.59);
    float energy=(.71+ignite+pulse*.64)*(.56+.44*flight.z);
    vec3 col=jade*(sheath+wake*.26+exp(-tip*27.)*.23)*energy;
    col+=vec3(.68,1.,.91)*exp(-tip*107.)*(.29+ignite+pulse);
    col+=flight.w*jade*(1.87*exp(-tip*29.)+.65*blade*exp(-y*21.)+.63*wake);
    ALBEDO=col;
    ALPHA=flight.x*intensity*(1.-smoothstep(.105,.145,y))*(1.-.54*flight.w);
}

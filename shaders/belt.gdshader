shader_type spatial;
render_mode unshaded, fog_disabled, cull_disabled, depth_draw_never, blend_add;
uniform bool fanren=false;
uniform float clock;
uniform float power;
uniform float dim;
uniform float victory;
uniform vec3 grade;
void fragment(){
    float d=abs(UV.y-.5)*2.;
    float wave=fract(UV.x*round(COLOR.g*5.)-clock*COLOR.b);
    wave*=1.-smoothstep(.982,1.,wave);
    float hot=pow(wave,7.);
    float peak=exp(-d*25.)*2.8+exp(-d*4.)*.46;
    vec3 col=mix(vec3(.11,.21,1.),vec3(.66,.16,1.),COLOR.r);
    col=mix(col,vec3(1.,.34,.042),max(step(.97,COLOR.r),victory*.75));
    if(fanren) col=mix(vec3(.07,.39,.38),vec3(.86,.55,.18),COLOR.r)*.64;
    col=mix(col,grade*.68,victory*.83);
    col+=vec3(1.,.78,.56)*pow(wave,54.);
    ALBEDO=col*(.26+hot*1.8+power*.33)*COLOR.a*peak*(1.-dim);
    ALPHA=1.;
}


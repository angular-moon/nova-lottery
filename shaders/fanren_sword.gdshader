shader_type spatial;
render_mode unshaded, fog_disabled, cull_disabled, depth_draw_never;
uniform sampler2D blade : source_color, filter_linear_mipmap, repeat_disable;
uniform float intensity;
uniform float clock;
instance uniform bool jade;
void fragment(){
    vec2 dx=dFdx(UV)*.28;
    vec2 dy=dFdy(UV)*.28;
    vec4 art=(texture(blade,UV+dx+dy)+texture(blade,UV+dx-dy)
             +texture(blade,UV-dx+dy)+texture(blade,UV-dx-dy))*.25;
    float flash=exp(-abs(UV.x-fract(clock*.31))*31.);
    vec3 metal=mix(art.rgb,art.g*vec3(.49,1.05,1.13),float(jade)*smoothstep(.21,.28,UV.x));
    float envelope=smoothstep(.16,.56,UV.x)*(1.-smoothstep(.82,.99,UV.x));
    float light=exp(-abs(UV.y-.5)*21.)*envelope;
    vec3 tint=jade?vec3(.37,.92,.87):vec3(1.,.57,.17);
    ALBEDO=mix(tint,metal*1.02,art.a)+light*tint*(.21+1.17*flash);
    ALPHA=clamp(art.a+.53*light,0.,1.)*intensity;
}

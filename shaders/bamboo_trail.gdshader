shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled, depth_draw_never, blend_add;

uniform float strength;
void fragment(){
    float t=UV.x;
    float y=UV.y;
    float tail=smoothstep(.0,.085,t)*(1.-smoothstep(.09,1.,t));
    float core=exp(-abs(y)*29.)+.43*exp(-abs(y)*5.);
    float strands=exp(-abs(y-.34+.10*sin(12.*t))*45.);
    strands+=exp(-abs(y+.26-.08*sin(9.*t))*35.);
    ALBEDO=vec3(.08,.89,.58)*core+vec3(.61,1.,.92)*(.35*strands+.53*exp(-abs(y)*65.));
    ALPHA=strength*tail*(1.-smoothstep(.68,1.,abs(y)));
}

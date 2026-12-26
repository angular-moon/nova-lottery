shader_type spatial;
render_mode unshaded, depth_draw_never, blend_add, cull_disabled, fog_disabled;
uniform float travel;
uniform float drive;
varying flat vec4 tint;
void vertex(){
    float id=float(INSTANCE_ID);
    float seed=fract(id*0.382179);
    float angle=id*2.392;
    float depth=mod(id*.712-travel*(1.+seed),33.);
    float rad=2.+fract(id*.34875)*6.;
    vec2 unit=vec2(cos(angle),sin(angle));
    float span=.24+seed*seed*4.;
    float width=.006+.021*seed;
    vec3 p=vec3(unit*rad,-depth);
    p.xy+=vec2(-unit.y,unit.x)*VERTEX.x*width;
    p.z+=span*VERTEX.y;
    POSITION=PROJECTION_MATRIX*vec4(p,1.);
    vec3 color=mix(vec3(.05,.42,1.),vec3(.68,.15,1.),rad*.134);
    if(seed>.81) color=vec3(1.,.55,.17);
    tint=vec4(color,drive*smoothstep(1.,5.,depth)*(1.-smoothstep(16.,32.,depth)));
}
void fragment(){
    float s=1.-abs(UV.x-.5)*2.;
    ALBEDO=tint.rgb*s*s*tint.a*pow(sin(UV.y*PI),2.)*1.2;
    ALPHA=1.;
}

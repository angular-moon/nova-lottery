shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, fog_disabled;
uniform float clock;
uniform float orbit;
uniform float power;
uniform float dim;
uniform float victory;
uniform float blast;
uniform float phase;
uniform vec3 grade;
varying flat vec4 tint;
void vertex(){
    vec4 c=INSTANCE_CUSTOM;
    float lane=floor(c.w);
    float seed=fract(c.w);
    float a=c.x+orbit*(.5+seed)*3.4;
    float r=c.y;
    float h=c.z;
    vec3 pos=vec3(cos(a)*r,h,sin(a)*r);
    vec3 view_pos=(VIEW_MATRIX*MODEL_MATRIX*vec4(pos,1.)).xyz;
    float size=.014+.06*seed*seed*seed;
    float streak=1.+power*seed*4.;
    vec2 tangent=normalize((VIEW_MATRIX*MODEL_MATRIX*vec4(-sin(a),0.,cos(a),0.)).xy+.001);
    float shine=.45+.55*pow(.5+.5*sin(clock*(2.+seed*3.)+c.x*31.),3.);
    vec3 hue=mix(vec3(.22,.48,1.),vec3(.79,.32,1.),seed);
    if(lane==1. || seed>.82) hue=vec3(1.,.45,.08);
    hue=mix(hue,grade,victory*.86);
    float alpha=1.-dim;
    if(lane==2.) {
        float age=max(0.,blast);
        float travel=(1.-exp(-age*(.9+seed*1.3)))*r;
        view_pos=vec3(cos(c.x)*travel,sin(c.x)*travel+h*age-age*age*.43,seed*7.-2.);
        tangent=normalize(vec2(cos(c.x),sin(c.x)-age*age*.1));
        streak=1.+exp(-age*2.5)*seed*58.;
        size=.035+.115*seed;
        alpha=step(.001,blast)*(1.-smoothstep(.65,3.6+seed*1.8,age));
        hue=mix(grade*grade,grade+.21,seed);
    }
    if(lane==3.){
        size*=8.;
        shine*=.78;
        streak=1.;
        tangent=vec2(1.,0.);
    }
    if(lane==4.) {
        float group=floor(mod(float(INSTANCE_ID),4.));
        float age=phase-1.62-group*.29;
        float side=mod(group,2.)*2.-1.;
        float delay=fract(c.y*7.9)*.26;
        vec2 origin=vec2(side*(group<2.?6.14:8.23),group<2.?1.86:-1.);
        vec2 dir=vec2(cos(c.x),sin(c.x));
        float speed=2.+seed*6.;
        float life=clamp(age-delay,0.,3.);
        float travel=speed*.5*(1.-exp(-life*2.));
        view_pos=vec3(origin+dir*travel-vec2(0.,life*life*.84),0.);
        tangent=normalize(dir*speed*exp(-life*2.)-vec2(0.,life*1.68));
        size=.053+.091*seed;
        streak=1.+exp(-life*2.8)*seed*14.;
        hue=mix(vec3(1.,.32,.03),vec3(1.,.86,.46),seed);
        if(group==1. || group==2.) hue=mix(vec3(.72,.28,1.),vec3(1.,.72,.5),seed);
        alpha=step(delay,age)*(1.-smoothstep(.53,1.5+seed*.8,life))*1.6;
    }
    vec2 local=mat2(tangent,vec2(-tangent.y,tangent.x))*(VERTEX.xy*vec2(streak,1.))*size;
    POSITION=PROJECTION_MATRIX*vec4(view_pos+vec3(local,0.),1.);
    tint=vec4(hue*shine*alpha,lane);
}
void fragment(){
    vec2 p=abs(UV-.5)*2.;
    float k=dot(p,p);
    float spark=exp(-k*7.)*4.+.42*exp(-k*3.);
    if(tint.a==3.) spark=exp(-k*63.)*4.+exp(-p.x*p.y*140.)*exp(-k*4.)*2.;
    ALBEDO=tint.rgb*spark;
    ALPHA=1.;
}

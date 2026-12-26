uniform float serial;
uniform vec3 metal;
uniform vec3 base;
uniform float tier;
uniform float clock;
uniform vec2 tilt;
uniform float shine;
uniform float opacity=1.;
uniform bool revealed=false;
const vec2 CARD_AREA=vec2(1.38,1.9);

float edge_distance(vec2 p){
    vec2 t=abs(p)-vec2(.465,.644);
    return max(length(max(t,0.))+min(max(t.x,t.y),0.)-.035,abs(p.x)+abs(p.y)-1.124);
}
vec3 spectrum(float h){
    return .52+.48*cos(6.28318*(h+vec3(.0,.68,.32)));
}
float thread(float d,float w){
    return 1.-smoothstep(w,w+max(.0018,fwidth(d)),abs(d));
}
float gem(vec2 uv,float span){
    vec2 q=abs(uv)/span;
    return 1.-smoothstep(.83,1.,q.x+q.y);
}
float glint(vec2 p,vec2 o,float scale){
    vec2 q=abs(p-o)/scale;
    return exp(-length(q)*5.)*2.2+exp(-q.x*q.y*210.-length(q)*2.6);
}
float band(vec2 p){
    return p.x+.48*p.y+tilt.x*.57+tilt.y*.15+.73*sin(clock*.85+tier+serial*.483);
}

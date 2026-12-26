shader_type canvas_item;
render_mode unshaded;
#include "res://shaders/noise.gdshaderinc"
void fragment(){
    vec2 q=(UV-.5)*vec2(10./3.,1.25);
    vec2 p=rot(.31)*q;
    vec2 u=p*3.4+vec2(.021,0.);
    float w=fbm(u*1.1+6.);
    float n=fbm(u*1.75+4.*w);
    float f=fbm(5.*u+vec2(n*3.,w*2.));
    float dust=pow(n,3.)*(.28+1.9*f*f);
    float band=exp(-abs(p.y+.14*(n-.5)+.085*sin(p.x*10.)) * 5.);
    vec3 tint=mix(vec3(.05,.22,1.3),vec3(.48,.07,.82),smoothstep(-.45,.55,q.x+.4*sin(p.x*8.)+w-.5));
    vec3 sky=vec3(.0018,.003,.015)+vec3(.007,.009,.052)*w;
    sky+=tint*(.032+1.82*dust)*band*(.3+smoothstep(.24,.67,length(q)));
    sky+=vec3(.055,.15,.5)*dust*.21;
    sky+=vec3(.3,.48,.98)*pow(max(0.,n+f*.22-.59),2.)*band;

    COLOR=vec4(sqrt(sky),1.);
}

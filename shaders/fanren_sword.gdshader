shader_type spatial;
render_mode unshaded, fog_disabled, cull_front, depth_draw_never;
#include "res://shaders/noise.gdshaderinc"
uniform float intensity;
uniform float clock;
uniform float ignite;
varying vec4 flight;
varying vec3 local;

void vertex(){
    flight=INSTANCE_CUSTOM;
    local=VERTEX;
}
void fragment(){
    vec3 n=normalize(NORMAL);
    if(n.z<0.) n=-n;
    vec3 sun=normalize(vec3(-.59,.53,.61));
    vec3 reflected=reflect(-VIEW,n);
    float key=max(0.,dot(n,sun));
    float fill=max(0.,dot(n,vec3(.73,-.32,.6)));
    float stripe=pow(max(0.,dot(reflected,sun)),12.);
    float rim=pow(1.-abs(n.z),2.);
    float x=local.x;
    float glow=1.-.47*flight.w;
    float wave=fract(clock*.42+flight.y*3.);
    float sweep=exp(-abs(wave*1.66-.31-x)*14.);
    float cloud=noise2(vec2(48.*x,local.y*265.));
    // Jade is shaded as dark lacquer in close-up. In formation light
    // travels inside the stone, leaving the bamboo spine in relief.
    vec3 dark=vec3(.002,.027,.019);
    vec3 mint=vec3(.083,.79,.54);
    vec3 pearl=vec3(.71,1.,.91);
    float l=.61*key+.35*fill;
    vec3 col=dark+vec3(.022,.143,.097)*l*l;
    float energy=glow*(.33+.67*flight.z)*(.36+.56*cloud+.54*sweep+.41*ignite);
    float spec=.23;
    if(UV.y<.5){
        // Shallow fuller on each side between the cane and the gilt bevel.
        float side=abs(local.y)/max(.002,.038-.020*x);
        float groove=smoothstep(.39,.77,side);
        col*=.67+.57*groove+.21*cloud;
        col+=mint*(energy*(.16+.44*groove+.19*key)+.095*rim);
        col+=pearl*(.21*rim+.45*stripe+.37*sweep*energy);
        col+=mint*smoothstep(.92,.994,x)*(.11+.67*energy);
    }else if(UV.y<1.5){
        // Swept leaf grooves and stacked chevrons cut into the grip.
        float u=local.y*42.;
        float s=x<.116 ? -1. : 1.;
        float vein=(x-.113)*28.;
        float cut=abs(sin(163.*x+s*(u*3.3-u*u*1.1)+vein*vein*.51));
        if(x<.043) cut=abs(sin(249.*x+abs(u)*3.));
        col*=.54+.73*smoothstep(.03,.58,cut);
        col+=pearl*.12*exp(-abs(cut-.36)*12.)*(.3+key);
        col+=mint*(.081*energy+.14*rim+.038*flight.w);
    }else if(UV.y<2.5){
        // Both cutting edges and the thin disc inlay are aged gold.
        float grain=noise2(local.xy*vec2(242.,512.));
        float gold=.22+.48*key+.22*fill+.32*grain+.45*stripe;
        col=vec3(.98,.713,.316)*gold*gold+vec3(.082,.046,.018);
        col+=vec3(1.,.88,.59)*(.35*sweep+.12*rim);
        col=mix(col,pearl*vec3(.91,1.,.85)*(.44+.42*gold),.56*energy);
        spec=.68;
    }else if(UV.y<3.5){
        col*=.61+.65*l+.37*cloud;
        col+=mint*(.21*energy+.11*rim);
        spec=.42;
    }else{
        float width=max(.002,.0175-.0135*x);
        float u=local.y/width;
        float leaf=exp(-abs(u+.48)*9.)+.37*exp(-abs(u-.64)*14.);
        col*=(.34+.66*l)*(.83+.18*cos(u*3.14));
        col+=mint*(.116*leaf+energy*(.09+.14*key+.37*leaf));
        // The lips of the joints catch the light on their upper side.
        col+=pearl*(.18+.24*energy)*max(0.,-normalize(NORMAL).y*.2+abs(n.x)-.21);
        spec=.29;
    }
    col+=pearl*(stripe*spec+(.048+.12*sweep)*pow(l,5.)+.03*cloud*cloud);
    ALBEDO=col;
    // In the wheel, the hilts disappear into the mist.
    float fog=mix(.27,1.,smoothstep(.08,.49,x+.09*cloud));
    if(UV.y>1.5 && UV.y<2.5) fog*=.72;
    ALPHA=flight.x*intensity*mix(fog,1.,flight.w);
}

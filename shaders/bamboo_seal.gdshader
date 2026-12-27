shader_type spatial;
render_mode unshaded, fog_disabled, depth_draw_never, cull_disabled;
#include "res://shaders/noise.gdshaderinc"
uniform float radius;
uniform float spin;
uniform float clock;
uniform float intensity;
uniform float ignite;
uniform float phase;
uniform vec2 tilt;

// Distances on the bronze dial are in a 200-unit reference radius.
float trace(float d){
    return 1.-smoothstep(.23,1.48,abs(d));
}
float band(float r,float a,float b){
    return smoothstep(a-1.,a,r)*(1.-smoothstep(b,b+1.,r));
}
float tooth(float a,float count,float r){
    return abs(fract(a*count/6.2831853+.5)-.5)*6.2831853*r/count;
}
vec3 dial(float a,float r){
    float slow=a+clock*.085;
    float turn=a-clock*.114;
    float sun=.52+.26*sin(5.*a+clock)+.22*cos(9.*a-clock*.76);
    float brass=.21+.39*sun;
    vec3 gold=vec3(1.,.67,.23);
    vec3 ivory=vec3(1.,.90,.62);
    float lines=trace(r-197.)+.78*trace(r-192.)+.93*trace(r-171.)+.47*trace(r-164.);
    lines+=trace(r-133.)+.45*trace(r-129.)+.71*trace(r-116.)+trace(r-78.);
    lines+=.57*trace(r-73.)+.83*trace(r-55.)+trace(r-50.);
    // Engraved outer scale interrupted by alternating pairs of bars.
    float marker=tooth(slow,24.,r);
    float scale=band(r,175.,189.)*(1.-smoothstep(1.4,2.6,marker));
    scale+=band(r,181.,189.)*(1.-smoothstep(.5,1.5,tooth(slow,144.,r)));
    scale+=band(r,174.,177.)*smoothstep(6.,8.,marker);
    float vane=tooth(turn,72.,r);
    float rays=band(r,80.,114.)*(1.-smoothstep(.6,1.86,vane));
    rays+=band(r,138.,161.)*(1.-smoothstep(1.,2.2,tooth(slow,96.,r)));
    rays+=.79*band(r,58.,70.)*(1.-smoothstep(.32,1.48,tooth(turn,48.,r)));
    // Twelve gold clasps, with pierced lozenges and concentric segments.
    float x=tooth(turn,12.,r);
    float key=abs(r-125.)+x*2.1;
    float flower=trace((key-33.)*.63)+.58*trace((key-25.)*.64);
    flower+=band(r,87.,163.)*trace(x)*.84;
    flower+=1.38*trace(length(vec2(r-125.,x))-6.);
    flower+=band(r,121.,128.)*smoothstep(16.,18.,x)*(1.-smoothstep(24.,26.,x));
    float dots=exp(-.17*length(vec2(x,r-125.)));
    float glint=1.68*dots+.153*exp(-abs(r-125.)*.068)+.16*exp(-abs(r-195.)*.13);
    float hub=trace(r-38.)+trace(r-34.)+.66*band(r,20.,33.)*trace(tooth(slow,12.,r));
    float segments=band(r,80.,114.)*smoothstep(1.,4.,vane)*(.68+.28*cos(12.*turn));
    vec3 base=vec3(.003,.019,.018)+vec3(.07,.044,.008)*(sun+.4)*segments;
    vec3 metal=mix(gold,ivory,sun*.67);
    return base+gold*(brass*(.71*scale+.63*rays)+.38*glint)
        +metal*((.72+.35*sun)*lines+.89*flower+glint+hub);
}
void fragment(){
    vec2 p=(UV-.5)*vec2(1960.,1120.)-tilt;
    float r=length(p)*200./max(radius,12.);
    float a=atan(-p.y,p.x+.00001);
    float bloom=smoothstep(.435,.72,phase);
    float k=a-spin;
    vec3 jade=vec3(.097,.78,.48);
    vec3 light=vec3(.48,1.,.81);
    vec3 amber=vec3(1.,.76,.27);
    float d=r-200.;
    // Dust and streaks follow the sword sockets, without crossing the hub.
    vec2 dir=vec2(cos(k),sin(k));
    vec2 id=dir*21.+vec2(r*.006-clock*.33);
    float mist=noise2(id)+.48*noise2(id*2.83)+.23*noise2(id*5.67);
    float sectors=.5+.5*cos(12.*k);
    float taper=max(0.,1.-abs(d-54.)*.005);
    float gas=max(0.,mist-.37)*taper*taper;
    float spoke=tooth(k,72.,r);
    float ray=exp(-spoke*.42)*exp(-abs(d-61.)*.008);
    float shafts=pow(max(0.,cos(k*72.+3.14159)),10.)*gas;
    float edge=exp(-abs(d)*.036);
    float cover=smoothstep(98.,199.,r);
    vec3 col=jade*(gas*.58+edge*.16+ray*.13+shafts*.22)*cover*bloom;
    // Airborne fragments catch the light in a band outside the dial.
    vec2 dust=vec2(a*93.,r*.084-clock*1.58);
    float grain=hash(floor(dust));
    float mote=exp(-length(fract(dust)-.5)*17.)*smoothstep(.86,.999,grain);
    col+=vec3(.78,1.,.89)*(1.72*mote+.16*gas*noise2(dir*137.+r*.1))*cover*bloom*(1.-smoothstep(237.,490.,r));
    // The intake ring traces the bend, then expands with the dial.
    float charge=smoothstep(.06,.445,phase)*(1.-bloom);
    float bend=490.-416.*smoothstep(.02,.48,phase)+122.*bloom;
    float pinch=length(p)-bend;
    col+=jade*charge*(.47*trace(pinch)+.34*exp(-abs(pinch)*.053));
    col+=light*charge*exp(-length(p)*.018)*1.13;
    col+=light*gas*gas*.18*cover*bloom;
    float alpha=.66*(1.-smoothstep(215.,515.,r))*bloom;
    if(r<212.){
        float disc=1.-smoothstep(197.,209.,r);
        col+=dial(a,r)*disc*(.42+.47*bloom);
        alpha=mix(alpha,.86,disc);
        float beam=exp(-r*.041)+.106*exp(-abs(r-47.)*.086);
        float center=1.-.93*smoothstep(1.52,1.91,phase);
        col+=center*(light*beam*(.29+1.39*smoothstep(.57,.81,phase))+amber*exp(-r*.12)*3.);
        col*=1.-.51*smoothstep(1.66,2.05,phase)*(1.-smoothstep(55.,145.,r));
    }
    if(abs(d)<62.){
        // A short circuit of gold lightning follows the outside brass edge.
        vec2 q=dir*18.+floor(clock*12.);
        float strike=d-12.-(noise2(q)+.58*noise2(q*3.2)+.32*noise2(q*8.)-.93)*24.;
        float flicker=pow(max(0.,cos(k*3.+clock*1.6)),6.);
        float bolt=(trace(strike)*1.3+.38*exp(-abs(strike)*.23))*(.22*flicker+ignite);
        col+=amber*bolt*bloom;
    }
    // The pressure front sheds hot flecks before the award enters.
    if(phase>.525 && phase<1.05){
        float t=phase-.525;
        vec2 sector=vec2(floor(a*65.),8.);
        float speed=hash(sector);
        float radius_px=(1.-exp(-t*4.9))*(195.+940.*speed);
        float along=(length(p)-radius_px)/mix(37.,4.,smoothstep(.0,.4,t));
        float across=(fract(a*65.)-.5)*length(p)*.014;
        float fleck=exp(-along*along-across*across);
        col+=mix(amber,light,hash(sector-6.))*fleck*speed*exp(-t*5.5);
    }
    float halo=exp(-abs(d-9.)*.014);
    col+=jade*(.053+.15*ignite)*halo;
    col+=light*(.24+.21*sectors)*exp(-abs(d-3.)*.38)*bloom;
    // A translucent color wash beyond the blade tips. Keep the label
    // and button quiet once the stage HUD has returned.
    float edges=1.-smoothstep(872.,973.,abs(p.x));
    float hud=smoothstep(1.79,2.18,phase)*(1.-smoothstep(126.,292.,abs(p.x)));
    float mask=edges*(1.-.81*hud*smoothstep(318.,467.,abs(p.y)));
    float weight=clamp(max(alpha,max(col.g,col.r)),.002,1.);
    ALBEDO=col/weight;
    ALPHA=intensity*mask*weight;
}

shader_type canvas_item;
render_mode unshaded;
#include "res://shaders/noise.gdshaderinc"
uniform bool fanren=false;
uniform float clock;
uniform float power;
uniform float dim;
uniform float blast;
uniform float victory;
uniform float phase;
uniform float tier;
uniform float collapse;
uniform float pulse;
uniform int motion;
uniform vec2 span;
void fragment(){
    vec2 p=(UV-.5)*span;
    float r=length(p);
    float a=atan(p.y,p.x+.000001);
    // Anchor the vignette to the frame edges, keeping flares circular in stage space.
    vec2 frame=(UV-.5)*vec2(16./9.,1.);
    float vignette=smoothstep(.29,.53,abs(frame.y))*.82+.26*smoothstep(.62,1.,length(frame));
    vec3 col=vec3(.006,.009,.053);
    float alpha=vignette+power*.16*smoothstep(.22,.48,abs(p.y));
    float hot=0.;
    vec3 tone=vec3(1.,.34,.064);
    if(tier>.5) tone=vec3(1.,.69,.24);
    if(tier>1.5) tone=vec3(.69,.34,1.);
    if(tier>2.5) tone=vec3(.17,.73,1.);

    // A small, steady pool of reflected light, with no full-frame speed lines.
    if(power>0.){
        vec2 axis=rot(motion==2 ? .54 : .161)*p;
        float band=exp(-abs(axis.y)*83.-abs(axis.x)*3.8);
        hot+=power*band*smoothstep(.18,.28,r)*.32;
    }
    if(collapse>0.){
        float pull=smoothstep(.04,.98,collapse);
        float radius=.42*(1.-pull)+.02;
        float angle=a+pull*.67;
        float strands=pow(.5+.5*cos(angle*6.),4.);
        float ring=abs(r-radius);
        hot+=pull*(1.-dim)*(.39*exp(-ring*475.)+.18*exp(-ring*41.))*(.26+strands);
        if(tier<.5) tone=vec3(1.,.19,.068);
    }
    if(dim>0.) {
        alpha=mix(alpha,1.,dim);
        col*=1.-dim;
        hot*=1.-dim;
        // Hold a glowing seed in the quiet beat. Its echoes are triggered by
        // the same clock as the two heart sounds in the SP presentation.
        float core=exp(-r*94.)+.31*exp(-r*22.);
        float needle=exp(-abs(p.y)*680.-abs(p.x)*18.);
        hot+=dim*(1.19*core+.68*needle);
        if(pulse>.001){
            float echo=abs(r-.155*(1.-pulse));
            hot+=pulse*(core+.77*needle+.27*exp(-echo*188.)+.31*exp(-echo*39.));
        }
    }
    // Both impacts stay local to the award. Preserve the dark surround for
    // the audience and keep the portraits readable during the second one.
    if(blast>0. && phase<1.5 && !(fanren && tier<.5)){
        float radius=.67*(1.-exp(-phase*2.55));
        float trail=abs(r-radius);
        float wave=0.;
        if(motion==1) {
            trail=abs(r-radius*(.88+.12*cos(2.*a+phase*6.)));
        } else if(motion==2) {
            vec2 axis=rot(.54)*p;
            wave+=.66*exp(-abs(axis.y)*166.-abs(axis.x)*3.9-phase*4.1);
        } else if(motion==3) {
            float front=abs(r-radius*.68);
            wave+=exp(-phase*3.)*(.57*exp(-front*133.)+.20*exp(-front*26.));
        }
        float shards=pow(noise2(vec2(a*42.,45.)),5.);
        wave+=(.57*exp(-trail*260.)+.44*exp(-trail*49.)+.65*shards*exp(-trail*16.))*exp(-phase*2.56);
        wave+=exp(-phase*6.9-r*5.3)*(2.52+shards*1.4);
        wave+=exp(-abs(p.y)*166.-abs(p.x)*3.-phase*4.3)*1.4;
        hot+=wave*(1.-dim);
    }
    // SR builds a glint just before the edge-on frame, peaking at the flip cue.
    float rise=tier>2.5 ? smoothstep(1.50,1.60,phase) : step(1.60,phase);
    if(rise>0. && phase<2.72) {
        float t=max(0.,phase-1.60);
        float ring=abs(r-.063*rise-.49*(1.-exp(-t*4.)));
        float burst=exp(-ring*183.)+.49*exp(-ring*31.);
        hot+=rise*burst*exp(-t*5.2)*.56;
        hot+=rise*exp(-t*11.-abs(p.y)*130.-abs(p.x)*3.)*1.3;
        if(tier<.5) tone=mix(tone,.56+.44*cos(vec3(0.,2.,4.)+a*3.),exp(-ring*57.));
    }
    if(victory>0.){
        float rays=pow(noise2(vec2(a*17.+clock*.29,8.)),3.);
        hot+=victory*(.14+rays*.36)*exp(-r*3.6)*smoothstep(.19,.32,r);
    }
    if(fanren && tier<.5){
        if(phase>0. && phase<1.08){
            // Briefly pull in the light, then send a pressure front
            // along the twelve streams. The flip remains a separate hit.
            float charge=smoothstep(.17,.445,phase)*(1.-smoothstep(.445,.60,phase));
            alpha+=charge*.19*smoothstep(.12,.55,r);
            hot+=charge*(1.13*exp(-r*28.)+.29*exp(-abs(p.y)*327.-abs(p.x)*9.));
            float t=max(0.,phase-.49);
            float fire=smoothstep(.47,.538,phase)*exp(-t*8.4);
            float radius=.069+.79*(1.-exp(-t*5.8));
            float d=r-radius;
            float energy=pow(.5+.5*cos(a*12.+3.2),4.);
            float ray=pow(noise2(vec2(a*76.,.17)),4.);
            hot+=fire*(exp(-abs(d)*266.)+exp(-abs(d)*28.)*.56)*(.52+energy+ray);
            hot+=fire*(1.65*exp(-r*17.6)+1.16*exp(-abs(p.y)*226.-abs(p.x)*5.));
            hot+=fire*(energy*.42+ray*1.28)*exp(-r*3.6);
        }
        float mask=1.-smoothstep(.10,.27,abs(p.x));
        // Reserve a softer strip behind the branding and show controls.
        if(p.y<0.) mask=max(mask,.81*smoothstep(.31,.45,-p.y));
        float hud=smoothstep(1.76,2.13,phase)*mask;
        alpha=mix(alpha,.94,hud*smoothstep(.29,.395,abs(p.y)));
        hot*=1.-.75*hud*smoothstep(.29,.395,abs(p.y));
        float thunder=smoothstep(1.57,1.61,phase)*(1.-smoothstep(1.61,1.95,phase));
        tone=mix(vec3(.044,.89,.47),vec3(1.,.79,.27),max(.82*max(pulse,thunder),smoothstep(.49,.54,phase)*(1.-smoothstep(.54,.67,phase))));
    }
    vec3 flare=mix(tone,vec3(1.,1.,.94),smoothstep(.42,1.21,hot));
    COLOR=vec4(mix(col,flare,clamp(hot/max(.001,alpha+hot),0.,1.)),clamp(alpha+hot,0.,1.));
}

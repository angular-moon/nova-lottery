shader_type spatial;
render_mode unshaded, fog_disabled, blend_add, depth_draw_never, cull_disabled;
#include "res://shaders/noise.gdshaderinc"
uniform float tier;
uniform float clock;
uniform float intensity;
uniform float phase;
uniform vec2 tilt;
float trace(float v,float sharpness){
    return exp(-abs(v)*sharpness);
}
float ticks(float a,float count){
    return pow(.5+.5*cos(a*count),14.);
}
void fragment(){
    vec2 p=(UV-.5)*vec2(1960.,1120.)+tilt*18.;
    float t=clock*.28;
    float a=atan(p.y,p.x+.00001);
    float r=length(p);
    float rad=260.+94.*smoothstep(.32,1.49,phase);
    float d=r-rad;
    vec3 col=vec3(0.);
    float x=abs(p.x);
    if(tier<2.5) {
        float ring=trace(d,1.2)+.55*trace(d+9.,1.4)+.25*trace(d-41.,1.4);
        float sector=a+t*.37;
        ring+=.8*trace(d-16.,.11)*ticks(sector,144.);
        ring+=.67*trace(d-27.,.3)*ticks(sector,24.);
        ring+=.32*trace(d-32.,1.)*smoothstep(-.1,.2,cos(sector*12.));
        ring+=trace(d+36.+17.*cos((a-t*.24)*12.),1.3)*.55;
        ring+=.84*trace(d+26.,.095)*ticks(a-t*.24,12.);
        float haze=.085*trace(d,.014);
        if (tier>1.5){
            float fork=0.;
            if(abs(d)<153.){
                for(int i=0;i<3;i++){
                    float j=float(i);
                    vec2 u=vec2(a*6.5+j*111.,t*5.+j);
                    float n=noise2(u)*85.+noise2(u*3.7)*29.+noise2(u*15.)*12.+noise2(u*45.)*4.;
                    float bolt=d-n+100.-j*39.;
                    fork+=(trace(bolt,.84)*1.65+trace(bolt,.16)*.73)*smoothstep(-.47,.5,sin(a*4.+clock*4.6+j*2.14));
                }
            }
            col=vec3(.6,.18,1.35)*(ring+.7*haze+fork)+vec3(.23,.12,.8)*trace(d,.037);
            col+=vec3(.69,.32,1.)*exp(-abs(x-247.+27.*sin(p.y*.011+t))*0.026)*.45;
        } else {
            vec3 sun=vec3(1.,.54,.12);
            float shaft=pow(noise2(vec2(p.x*.024,t*2.1)),3.)*trace(x-210.,.011);
            float strength=max(0.,1.-smoothstep(1.63,3.7,phase));
            col=sun*(ring*.87+haze+shaft*(.31+strength*.89));
            col+=sun*trace(x-224.,.11)*(.14+strength*.7);
            if(tier<.5){
                float faceted=trace(d-81.,1.2)+.45*trace(d-91.,.86);
                faceted+=trace(d-112.,.079)*ticks(a+t*.37,48.);
                faceted+=.53*trace(d-105.,1.)*smoothstep(-.1,.1,cos(a*16.+t*4.));
                vec3 rainbow=.54+.46*cos(vec3(0.,2.1,4.2)+a*2.+t*1.6);
                col+=mix(sun,rainbow,.51)*faceted;
                col+=vec3(1.,.078,.028)*trace(d-55.,.009)*(.14+.41*noise2(vec2(a*26.,clock*.61)));
            }
        }
    }else{
        float glow=trace(r-277.,.024);
        col=vec3(.029,.31,.78)*(.33*glow+trace(r-282.,1.3)*.58);
        col+=vec3(.12,.51,1.)*exp(-abs(p.y)*.06-x*.003)*.94;
    }
    ALBEDO=col*intensity;
    ALPHA=1.;
}

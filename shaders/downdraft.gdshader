shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled;
#include "res://shaders/noise.gdshaderinc"
uniform float life;
uniform float tier;
uniform float opacity;
varying float alpha;
varying float shine;

void vertex() {
    float side=UV2.x;
    bool down=UV2.y>.5;
    vec4 seed=COLOR;
    float fire=1.-tier;
    float period=down ? 4.7+seed.y*2. : 2.65+seed.w*2.05;
    float start=down ? seed.x*2.12 : seed.x*1.34;
    float time=max(0.,life-start);
    float u=fract(time/period);
    float t=u*period;
    float twirl=seed.y*6.283+time*(1.71+seed.x*1.48);
    float wing=(seed.y-.5)*2.;
    float surface=mix(.1+wing*.78,wing,fire);
    float path=t*1.75+9.3*seed.z;
    float impulse=1.-exp(-t*2.04);
    float x=256.+345.*seed.z+impulse*(146.+189.*seed.x)+sin(path)*48.;
    float y=surface*(186.+fire*91.)+impulse*(surface*96.+104.*seed.w);
    float z=48.+(seed.w-.34)*174.+sin(path)*57.;
    alpha=smoothstep(.02,.46,t)*(1.-smoothstep(.54,.97,u))*opacity;
    if(down) {
        float flutter=cos(twirl);
        x+=t*20.+sin(twirl)*53.;
        y+=sin(twirl*.84)*35.-t*t*(12.+seed.w*16.);
        z+=sin(twirl+1.2)*106.;
        float roll=twirl*1.4+.8*UV.x;
        vec3 local=VERTEX*(29.+seed.w*59.);
        local.yz=rot(roll)*vec2(local.y*.288,0.);
        local.y+=sin(UV.x*PI)*(6.+flutter*4.);
        local.xy=rot(.48*wing+.68*flutter+seed.x*3.2+.17*t)*local.xy;
        VERTEX=vec3(side*x,y,z)+local;
        alpha*=.49+.37*seed.z;
        shine=.66+.35*flutter;
    }else{
        x+=u*87.;
        y+=t*(seed.x-.4)*115.+22.*sin(path*2.6);
        float radiance=pow(.5+.5*cos(twirl*2.9),5.);
        float size=(7.+17.*pow(seed.z,4.))*(.7+.8*radiance);
        VERTEX=vec3(side*x,y,z)+VERTEX*size;
        shine=.28+1.44*radiance;
        alpha*=.52+.4*fire;
    }
    alpha*=1.-smoothstep(915.,1050.,x);
    alpha*=1.-smoothstep(348.,459.,abs(y));
    alpha*=smoothstep(248.,353.,x);
}

void fragment(){
    float fire=1.-tier;
    vec3 amber=mix(vec3(1.49,1.11,.67),vec3(1.93,.54,.076),fire);
    vec3 ivory=mix(vec3(1.16,1.07,.92),vec3(1.41,.95,.36),fire);
    if(UV2.y>.5){
        float t=UV.x;
        float v=abs(UV.y*2.-1.);
        float quill=exp(-v*21.);
        float grain=noise2(vec2(53.*(t-v*.14),COLOR.x*18.));
        float width=pow(max(.0,sin(t*PI)),.72)-pow(grain,6.)*.22;
        float vane=smoothstep(-.065,.08,width-v);
        ALBEDO=mix(amber*.27,ivory,t)*(.53+.35*grain+quill+shine*.37);
        ALPHA=alpha*max(vane,quill)*smoothstep(0.,.19,t);
    }else{
        vec2 p=abs(UV-.5);
        float r=length(p);
        float sparkle=(exp(-p.x*66.-p.y*8.)+exp(-p.y*66.-p.x*8.))*shine;
        ALBEDO=(amber+ivory*shine)*(1.+shine);
        ALPHA=alpha*(1.-smoothstep(.14,.48,r))*min(1.,exp(-r*17.)+sparkle*.47+exp(-r*8.)*.12);
    }
}

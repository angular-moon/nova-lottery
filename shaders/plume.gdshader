shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled;
#include "res://shaders/noise.gdshaderinc"

uniform float tier;
uniform float clock;
uniform float intensity;
uniform float phase;
uniform float hover_age;
uniform float fold;
uniform vec2 tilt;
instance uniform float hand=1.;
instance uniform float flight=0.;
varying float warmth;
varying float light_angle;
varying float opacity;
varying float span;

void vertex(){
    float order=COLOR.r, layer=COLOR.g, seed=COLOR.b;
    vec2 root=UV2;
    vec2 chord=VERTEX.xy-root;
    float outer=clamp((root.x-90.)/302.,0.,1.);
    float along=UV.x;
    float reach=along*(1.-layer*.78);
    float delay=flight*.165+hand*.013+seed*.032;
    float t=phase-delay;
    float shoulder=smoothstep(.65,1.37,t);
    float elbow=smoothstep(.78,1.60,t-.083*outer);
    float wrist=smoothstep(.9,1.70,t-.092*reach-.075*order);
    float lift=sin(PI*elbow);
    // Propagate the impulse from the shoulder out to the distal barbs.
    float lag=.16*outer+.34*reach+.10*order;
    float impulse=max(0.,hover_age-.59*lag-flight*.09);
    float flick=sin(8.4*impulse)*exp(-3.4*impulse)*smoothstep(0.,.12,impulse);
    float life=clock*1.61-flight*.86-hand*.155+.21*sin(.87*clock-hand*.75);
    float beat=sin(life-2.43*lag)+.26*sin(life*1.52-4.*lag);
    float follow=max(0.,phase-1.51-lag*.39-flight*.13);
    float settle=sin(11.7*follow)*exp(-4.85*follow);
    float wave=sin(life*1.68-3.8*lag+order*3.15+seed*.39);
    float flutter=.023*sin(life*2.5+seed*5.+order*7.-along*1.7);
    float sense=1.-flight*.77;
    float curl=(1.-wrist);
    float pull=smoothstep(.0,.75,fold);
    vec2 joint=vec2(84.,-12.);
    vec2 arm=root-joint;
    // Foreshortening through depth keeps the arm attached to the shoulder.
    float sweep=(1.-elbow)*1.08+pull*1.18;
    float wrist_sweep=curl*1.31+fold*1.42;
    float z=VERTEX.z-arm.x*sin(sweep)-chord.x*sin(wrist_sweep);
    arm.x*=cos(sweep);
    chord.x*=cos(wrist_sweep);
    float hinge=-.54*(1.-shoulder)+.12*lift+.06*beat+.11*settle;
    hinge+=.042*tilt.y+hand*tilt.x*.026-.46*fold+.119*flick;
    arm=rot(hinge*sense)*arm;
    // The wrist opens in a fan. Tips keep moving after the inner arm stops.
    float fan=(-.92*curl-.25*fold)*sense+.42*(order-.43)*curl;
    float recoil=(settle*(.19+.13*reach)+flick*(.11+.14*reach))*sense;
    float flex=(.106*beat+.042*wave+flutter*reach)*(.35+.65*outer);
    chord=rot(fan+hinge*.53+recoil+flex+.05*tilt.y)*chord;
    float socket=1.-smoothstep(1.39,1.88,phase)*(1.-smoothstep(.0,.22,fold));
    vec2 pos=joint+arm+chord;
    pos.x-=socket*(77.-15.*reach);
    pos.y+=27.*sin(life-2.1*lag)*reach*reach;
    pos.y+=smoothstep(1.32,1.98,phase)*(1.-min(1.,fold*2.))*reach*(15.-flight*18.);
    pos.y-=37.*fold*outer;
    float far=clamp((VERTEX.x-133.)/700.,0.,1.);
    pos.y+=far*(12.*wave+8.*hand*tilt.x)+sin(life-.83*lag)*6.;
    pos.x+=tilt.x*hand*(7.+14.*far);
    // Ease the tips into the available space below the title and above the controls.
    float edge=max(0.,abs(pos.y)-295.);
    pos.y+=sign(pos.y)*(edge/(1.+.0037*edge)-edge);
    z+=far*(57.*cos(life-lag*2.)+tilt.x*hand*57.);
    VERTEX=vec3(pos,z);
    warmth=step(tier,.5);
    opacity=smoothstep(.62,.99,t)*intensity;
    light_angle=wave*.12+settle*.2+beat*.23+hand*tilt.x*.14+flick*.28;
    span=far;
}

void fragment(){
    float t=UV.x;
    float order=COLOR.r;
    float seed=COLOR.b;
    float layer=COLOR.g;
    float signed_v=UV.y*2.-1.;
    float v=abs(signed_v);
    float sun=step(0.,signed_v);
    float shadow=1.-sun;
    float fire=warmth;
    // Barbs sweep away from the quill. Clumps separate near the trailing edge.
    float shape=pow(max(.0001,sin(PI*pow(t,.79+.23*layer))),.67-.24*layer);
    shape*=mix(1.04,.85,t)+.041*sin(t*11.+seed*25.);
    float feather=v/max(shape,.02);
    float fibre=t-(.167+.046*shadow)*v*(.7+.56*t)-.032*v*v;
    float id=fibre*(132.-62.*layer)+seed*56.;
    float noise=noise2(vec2(id,seed*279.));
    float groups=noise2(vec2(id*.32,seed*55.));
    float cut=pow(groups,12.)*(.33+shadow*.47)+.06*pow(noise,4.);
    float dist=shape-v-cut*smoothstep(.26,1.,feather);
    float aa=clamp(fwidth(dist)*.6,.007,.09);
    float alpha=smoothstep(-aa,aa,dist)*smoothstep(0.,.115,t);
    if(alpha<.002)discard;
    float split=smoothstep(-.046,.066,signed_v);
    float stem=exp(-v*36.)*(1.-t*t);
    float seam=exp(-abs(signed_v+.041)*29.)*(1.-t*t);
    float fine=sin(id*6.283+2.*noise)*clamp(1.2-fwidth(id),0.,1.);
    float silk=.94+.21*(noise-.5)+.17*(groups-.5)+fine*.046;
    float band=t*.89+order*.23+seed*.1+light_angle*.41-layer*.47;
    float lobe=pow(max(.0,cos(band*6.+.56*signed_v)),10.);
    float roundness=sin(PI*min(feather,1.));
    float occlusion=smoothstep(.1,.86,t+.08*seed);
    float bounce=.25+.67*occlusion+.08*sun;
    float shine=smoothstep(.08,1.,t)*(.46+.26*roundness+.23*split);
    vec3 root=mix(vec3(.122,.077,.085),vec3(.112,.004,.039),fire);
    vec3 mid=mix(vec3(.79,.469,.246),vec3(.83,.089,.028),fire);
    vec3 tip=mix(vec3(1.14,.92,.62),vec3(1.57,.659,.15),fire);
    vec3 core=mix(vec3(1.136,1.069,1.001),vec3(1.85,1.16,.47),fire);
    float tone=t*.85+sun*.04+seed*.115+layer*.12-.115*flight*fire;
    vec3 col=mix(root,mid,smoothstep(.13,.67,tone));
    col=mix(col,tip,smoothstep(.54,.9,tone));
    col=mix(col,core,smoothstep(.68,.98,tone));
    col*=silk*(.71+.19*split+.10*roundness)*bounce;
    col+=tip*(.08+.34*shine)*lobe;
    float border=exp(-abs(dist)*13.);
    float light=exp(-abs(t-.94)*11.);
    col*=1.-.39*seam;
    col+=core*(.38+.34*seed)*stem;
    float shimmer=.5+.5*cos(9.*t-8.*order+2.*clock+light_angle);
    col+=vec3(.13,.19,.33)*lobe*(1.-fire)*.66*(.6+shimmer);
    col+=vec3(.65,.089,.024)*fire*shimmer*shine;
    col+=core*(.31+.42*split)*border*(.35+.49*t)*(1.-.3*layer);
    col+=mid*light*.14;
    col+=fire*vec3(1.18,.64,.26)*pow(t,8.)*(.35+.73*shimmer)*(1.-.62*layer);
    // A narrow specular wave runs outwards once at the flip.
    float flash=exp(-abs(span-(phase-1.53)*2.01+flight*.21)*10.);
    col+=core*flash*(.12+.36*shine);
    col*=.77+.23*smoothstep(.14,.75,span);
    ALBEDO=col;
    ALPHA=alpha*opacity;
}

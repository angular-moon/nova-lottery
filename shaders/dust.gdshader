shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, fog_disabled;
#include "res://shaders/helix.gdshaderinc"
uniform bool fanren=false;
uniform float clock;
uniform float orbit;
uniform float power;
uniform float dim;
uniform float collapse;
uniform float core_scale;
uniform float victory;
uniform float blast;
uniform float spark_fade;
uniform float phase;
uniform int motion;
uniform vec3 grade;
uniform vec3 accent;
varying flat vec4 tint;
varying flat float comet;

vec2 direction(float angle) {
    return vec2(cos(angle),sin(angle));
}

// Each track has its own depth. Slide particles down the inclined disk and
// recycle them only beyond the top and bottom edges of the projected stage.
vec3 rain(vec4 c, float seed, float speed, vec2 dir) {
    float y = 15.-30.*fract(c.x/TAU + clock*speed/30.);
    float x = (fract(c.y*3.47)-.5)*64. + y*dir.x/dir.y;
    return vec3(x,y,-25.+seed*8.);
}

void vertex(){
    vec4 c=INSTANCE_CUSTOM;
    float lane=floor(c.w);
    float seed=fract(c.w);
    // Faster inner orbits, with a short inward spiral at the lock.
    float pull=smoothstep(.0,.97,collapse);
    float a=c.x+orbit*(.74+.58*seed)*9./max(2.4,c.y)+pull*(.58+seed*.8);
    float r=c.y*(1.-.78*pull);
    float h=c.z*(1.-pull);
    vec3 pos=vec3(cos(a)*r,h,sin(a)*r);
    vec3 view_pos=(VIEW_MATRIX*MODEL_MATRIX*vec4(pos,1.)).xyz;
    float size=.016+.057*seed*seed*seed;
    float streak=1.+power*seed*(lane==1.?5.:2.4)+pull*seed*6.;
    vec2 tangent=normalize((VIEW_MATRIX*MODEL_MATRIX*vec4(-sin(a),0.,cos(a),0.)).xy+.001);
    float shine=.34+.52*pow(.5+.5*sin(clock*(.8+seed*.73)+c.x*31.),3.);
    vec3 hue=mix(vec3(.22,.48,1.),vec3(.79,.32,1.),seed);
    if(lane==1. || seed>.82) hue=vec3(1.,.45,.08);
    hue=mix(hue,accent+.14,power*.58);
    hue=mix(hue,grade,victory*.86);
    float alpha=(1.-dim)*.76;
    comet=0.;
    if (lane<2. && motion==1 && (lane==1. || seed>.8)) {
        // Fixed delays keep the dust on the two wakes as the lens changes size.
        float side = mod(float(INSTANCE_ID),2.)*2.-1.;
        float drift = max(0.,c.y-2.18)/3.1;
        float mean = helix_phase(clock) + (side>0. ? 0. : PI) - helix_lag(drift);
        vec2 axis = helix_direction(mean + c.z*.64 + .14*sin(c.x+clock*.81));
        vec2 plane = vec2(1.,mix(HELIX_PLANE.y,.54,smoothstep(.4,2.,drift)));
        mat2 disk = mat2(direction(DISK_TILT),direction(DISK_TILT+PI*.5));
        vec2 point = axis*(1.+drift*(1.-.77*pull))-vec2(HELIX_E,0.);
        vec2 local_pos = point*plane*helix_radius(power,collapse);
        view_pos = vec3(disk*local_pos*core_scale,-21.);
        tangent = normalize(disk*(vec2(-axis.y,axis.x)*plane));
        hue = mix(side>0. ? vec3(1.,.44,.1) : vec3(.21,.57,1.),accent+.09,power*.54);
        streak = 1.+seed*(2.+power*5.);
        // Don't restore the collapsed arms when the separate burst takes over.
        alpha *= phase<0. ? (1.-victory)*smoothstep(1.31,1.6,length(local_pos))*.77 : 0.;
    } else if (lane<2. && motion==2) {
        if (lane==0. && seed>.83) {
            float depth = (seed-.83)/.17;
            tangent = -direction(.54+.06*c.z);
            view_pos = rain(c,depth,2.2+depth*5.1,tangent);
            streak = 5.+depth*depth*(17.+12.*power);
            size = .029+.058*depth;
            hue = mix(vec3(.23,.65,1.),accent,power*.73) + depth*.36;
            comet = 1.;
            alpha *= (1.-victory)*(1.-smoothstep(5.2,9.2,abs(view_pos.y)));
        } else {
            // Incline the surrounding orbital dust with the disk.
            mat2 grade_plane = mat2(direction(.379),direction(.379+PI*.5));
            view_pos.xy = grade_plane*view_pos.xy;
            tangent = grade_plane*tangent;
        }
    } else if (lane<2. && motion==3 && (lane==1. || seed>.85)) {
        // A faster expulsion along the poles, and a wider radial spray.
        float life = fract(c.x/TAU+clock*(.16+seed*.16));
        float launch = life*life;
        if (lane==1. && seed<.41) {
            float side = mod(float(INSTANCE_ID),2.)*2.-1.;
            tangent = direction(.161+PI*.5+c.z*.43)*side;
            view_pos = vec3(tangent*(1.78+launch*7.1),-21.);
            size *= 1.46;
            hue = mix(vec3(.31,.71,1.),accent,power*.72)+.28;
        } else {
            tangent = direction(c.y*22.4);
            view_pos = vec3(tangent*(1.8+11.*launch),-21.);
        }
        streak = 1.+life*(3.+power*14.);
        alpha *= .86*(1.-victory)*smoothstep(.04,.34,life)*(1.-smoothstep(.68,1.,life));
        comet = 1.;
    }
    if(lane==2.) {
        float age=max(0.,blast);
        float travel=(1.-exp(-age*(.9+seed*1.3)))*r;
        // POSITION below expects view space. Keep every emitter in front
        // of the camera and align the tails with the ballistic velocity.
        vec2 dir=vec2(cos(c.x),sin(c.x));
        vec2 velocity=dir*r*(.9+seed*1.3)*exp(-age*(.9+seed*1.3));
        view_pos=vec3(dir*travel+vec2(0.,h*age-age*age*.43),seed*7.-23.);
        tangent=normalize(velocity+vec2(0.,h-age*.86)+.0001);
        streak=1.+exp(-age*3.4)*seed*23.;
        size=.033+.084*seed;
        alpha=spark_fade*smoothstep(.015,.14,age)*(1.-smoothstep(.50,2.3+seed*1.6,age));
        hue=mix(grade*grade,grade+.21,seed);
        if (motion==1) {
            // The pair winds out into two streams that loosen into sparks.
            float side = mod(float(INSTANCE_ID),2.)*2.-1.;
            float twist = 4.4*(1.-exp(-age*2.1)) - travel*.49;
            vec2 arm = side*direction(twist + c.z*(.2+.61*age));
            view_pos.xy = arm*travel - vec2(0.,.38*age*age);
            tangent = normalize(arm*(length(velocity)+.0001)+vec2(-arm.y,arm.x)*travel*(9.24*exp(-age*2.1)-.49*length(velocity)+.61*c.z));
            hue = mix(hue,side>0. ? vec3(1.,.5,.15) : vec3(.28,.58,1.),.36);
            alpha *= .71;
        } else if (motion==2 && seed>.26) {
            // A diagonal wave of falling stars follows the first radial flash.
            float fall = 3.8+seed*6.;
            tangent = -direction(.54+c.z*.047);
            view_pos.xy = vec2((c.y-10.)*1.92,c.x*1.63) + tangent*(fall*age);
            streak = 4.+18.*seed*exp(-age*.82);
            alpha *= smoothstep(.04,.27,age)*(1.-smoothstep(.6,1.9,age));
            comet = 1.;
        } else if (motion==3) {
            // Delayed spokes inside the broad first shock front.
            float spoke = round(c.x*24./TAU)*TAU/24.;
            float delay = seed>.58 ? .11 : 0.;
            float age2 = max(0.,age-delay);
            float shock = 1.-exp(-age2*3.4);
            tangent = direction(mix(c.x,spoke,.79)+c.z*.019);
            view_pos.xy = tangent*r*shock - vec2(0.,.58*age2*age2);
            streak = 2.+seed*32.*exp(-age2*3.7);
            alpha *= smoothstep(.0,.11,age2);
            comet = 1.;
        }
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
        view_pos=vec3(origin+dir*travel-vec2(0.,life*life*.84),-21.);
        tangent=normalize(dir*speed*exp(-life*2.)-vec2(0.,life*1.68));
        size=.048+.066*seed;
        streak=1.+exp(-life*2.8)*seed*11.;
        hue=mix(vec3(1.,.32,.03),vec3(1.,.86,.46),seed);
        if(group==1. || group==2.) hue=mix(vec3(.72,.28,1.),vec3(1.,.72,.5),seed);
        alpha=spark_fade*smoothstep(.0,.07,life)*(1.-smoothstep(.38,1.4+seed*.64,life));
    }
    vec2 local=mat2(tangent,vec2(-tangent.y,tangent.x))*(VERTEX.xy*vec2(streak,1.))*size;
    POSITION=PROJECTION_MATRIX*vec4(view_pos+vec3(local,0.),1.);
    if(fanren) hue=mix(mix(vec3(.17,.66,.61),vec3(1.,.69,.3),seed),grade,float(lane==2. || lane==4.)*.7);
    tint=vec4(hue*shine*alpha,lane);
}
void fragment(){
    vec2 p=abs(UV-.5)*2.;
    float k=dot(p,p);
    float spark=exp(-k*7.)*4.+.42*exp(-k*3.);
    if (comet>.5) {
        // Tangent points forward. Reserve most of the quad for a tapered tail.
        float x=UV.x-.78;
        float head=exp(-x*x*232.-p.y*p.y*6.);
        float tail=exp(-p.y*p.y*16.-abs(x)*3.)*smoothstep(0.,.16,UV.x);
        spark=head*3.9+tail*1.4;
    }
    if(tint.a==3.) spark=exp(-k*63.)*4.+exp(-p.x*p.y*140.)*exp(-k*4.)*2.;
    ALBEDO=tint.rgb*spark;
    ALPHA=1.;
}

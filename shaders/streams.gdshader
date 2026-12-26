shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, fog_disabled, cull_disabled;

uniform bool fanren=false;
uniform float travel;
uniform float power;
uniform float fade;
uniform vec3 grade;
uniform int motion;

void fragment() {
    float t = UV.x;
    float y = UV.y;
    float speed = UV2.x;
    float phase = travel*speed + UV2.y*.17;
    float falloff = smoothstep(.16,.4,t)*(1.-smoothstep(.78,.97,t));
    float wave = fract((t-phase)*4.);
    float tip = exp(-abs(wave-.74)*11.);
    float center = y-.06*sin(t*16.+UV2.y);
    float light = .06*exp(-center*center*4.);
    for (int i=0; i<3; i++) {
        float lane = float(i)-1.;
        float bend = lane*(.22+.099*sin(t*21.+lane+phase));
        float d = abs(center-bend);
        float peak = exp(-d*74.)+.14*exp(-d*13.);
        light += peak*(.21+tip*.91)*(.93-abs(lane)*.45);
    }
    vec3 cold = mix(vec3(.114,.38,1.),vec3(.61,.22,1.),step(0.,UV2.y));
    vec3 tint = mix(cold,grade+.14,power*.73);
    if (motion==1) {
        tint = mix(UV2.y>0. ? vec3(1.,.46,.12) : vec3(.14,.64,1.),grade+.18,power*.45);
        light *= 1.4+.6*cos(t*21.-phase*18.);
        falloff = smoothstep(.02,.2,t)*(1.-smoothstep(.85,1.,t));
    } else if (motion==2) {
        float current = fract(t-phase);
        float head = exp(-abs(current-.68)*56.);
        light = (.22+head+smoothstep(.21,.68,current)*(1.-smoothstep(.68,.71,current)))*exp(-abs(y)*58.);
        light += .073*exp(-abs(y)*7.)*head;
        falloff = smoothstep(.05,.26,t)*(1.-smoothstep(.65,.98,t));
    } else if (motion==3) {
        float wake = pow(.5+.5*cos((t-phase)*12.56),5.);
        light = (.21+.94*wake)*exp(-abs(y)*67.)+.032*wake*exp(-abs(y)*4.);
        falloff = smoothstep(.03,.29,t)*(1.-smoothstep(.65,.92,t));
    }
    if(fanren) tint=mix(vec3(.14,.55,.52),vec3(.94,.64,.29),step(0.,UV2.y));
    ALBEDO = tint*light*speed*fade*falloff*(.55+power*1.47);
    ALPHA = 1.;
}

shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never, fog_disabled;
uniform sampler2D badges : source_color,filter_linear_mipmap_anisotropic,repeat_disable;
uniform bool fanren=false;
uniform vec2 badge_grid=vec2(1.);
uniform float clock;
instance uniform vec4 badge_data;
instance uniform float charging=0.;
uniform vec3 selected_tint;
uniform float lock;
uniform bool gather;
uniform float drain;

// Distances on the face are in card-width units. Keep a subpixel inlay
// from growing into a solid luminous band as the card recedes.
float stroke(float d, float width, float aa){
    return 1.-smoothstep(width-aa*.5,width+aa*.5,abs(d));
}

vec3 sealed_badge(vec2 p, float edge, float aa){
    vec3 cold=vec3(.006,.011,.035);
    vec3 metal=mix(selected_tint,vec3(1.),.22);
    float settled=smoothstep(.13,.36,charging);
    float band=p.x+.44*p.y-mix(-1.,1.,smoothstep(.19,.54,charging));
    float sweep=exp(-abs(band)*15.)+.31*exp(-abs(band-.115)*62.);
    float sheen=.5+.5*cos(9.*p.y+4.*p.x-3.*settled);
    vec3 bevel=metal*(.43+.47*sheen)+sweep*(metal+.42);

    // A compass star echoes the award back without sampling any roster art.
    vec2 c=p+vec2(0.,.102);
    vec2 v=abs(c);
    float r=length(c);
    vec3 pic=cold+selected_tint*(.012+.085*exp(-abs(r-.388)*19.)+.23*exp(-r*8.));
    float angle=atan(c.y,c.x+.00001);
    float ticks=smoothstep(.85,.99,cos(32.*angle));
    pic+=bevel*(stroke(r-.325,.002,aa)+ticks*stroke(r-.344,.012,aa));
    vec2 orbit=vec2(c.x*.94-c.y*.34,c.x*.34+c.y*.94);
    pic+=metal*.71*stroke(length(orbit*vec2(1.,3.2))-.349,.004,aa*2.);
    float compass=min(v.x+.30*v.y,v.y+.30*v.x);
    float star=1.-smoothstep(.084-aa,.084+aa,compass);
    float facet=step(0.,c.x*c.y);
    pic+=bevel*stroke(v.x+v.y-.222,.004,aa);
    pic=mix(pic,metal*(.68+.63*facet+.45*sweep),star);
    pic+=vec3(1.,.93,.81)*1.7*exp(-r*38.);
    pic+=bevel*(stroke(r-.375,.0045,aa)+.52*stroke(r-.393,.002,aa));
    pic+=selected_tint*.84*stroke(r-.405,.005,aa)*smoothstep(.31,.389,v.x);
    pic+=sweep*metal*.19;

    // A small diamond and tapered engraving occupy the nameplate.
    vec2 q=abs(p-vec2(0.,.436));
    float diamond=stroke(q.x+q.y*.83-.057,.004,aa);
    float wing=stroke(q.y,.0037,aa)*smoothstep(.08,.11,q.x)*(1.-smoothstep(.18,.374,q.x));
    float points=1.-smoothstep(.015-aa,.015+aa,abs(q.x-.213)+q.y);
    pic+=bevel*(diamond+wing+points)+metal*.36*exp(-length(q)*25.);

    // Two narrow rails, with four inset facets catching the same reflection.
    vec2 corner=abs(p)-vec2(.41,.55);
    float stud=1.-smoothstep(.023-aa,.023+aa,abs(corner.x)+abs(corner.y));
    pic+=bevel*(stroke(edge+.010,.0065,aa)+.57*stroke(edge+.034,.0028,aa)+stud);
    return pic;
}

void fragment(){
    vec2 p=(UV-.5)*vec2(1.24,1.536);
    vec2 d=abs(p)-vec2(.432,.572);
    float edge=length(max(d,vec2(0.)))+min(max(d.x,d.y),0.)-.068;
    float aa=max(.0015,fwidth(edge));
    float body=1.-smoothstep(-aa*.5,aa*.5,edge);
    vec3 color;
    float a;
    if(charging>0.){
        color=mix(selected_tint,sealed_badge(p,edge,aa),body);
        a=mix(exp(-max(0.,edge)*34.)*.33,1.,body);
    }else{
        vec2 st=p/vec2(1.,1.28);
        vec2 coords=vec2(mod(badge_data.x,badge_grid.x),floor(badge_data.x/badge_grid.x));
        vec3 pic=texture(badges,(coords+clamp(st+.5,.005,.995))/badge_grid).rgb;
        vec3 tint=mix(vec3(.09,.52,1.),vec3(.66,.23,1.),badge_data.y);
        tint=mix(tint,vec3(1.,.51,.15),step(.88,badge_data.y));
        if(fanren){
            tint=mix(vec3(.15,.59,.58),vec3(1.,.67,.25),badge_data.y);
            // Key only the rim of the circular portrait, above the name and ID.
            float radius=length(p+vec2(0.,.132));
            float rim_mask=smoothstep(.205,.317,radius)*(1.-smoothstep(.35,.37,radius));
            pic=mix(pic,vec3(.013,.032,.04),rim_mask*smoothstep(.78,.97,min(pic.r,min(pic.g,pic.b))));
        }
        float highlight=pow(max(0.,cos(3.*st.y+st.x-clock+badge_data.x)),16.);
        float rim=exp(-abs(edge+.011)*104.);
        vec3 glass=pic+tint*(.02+.07*highlight)+(.02+highlight*.04)*max(0.,-st.y);
        color=mix(tint*1.22,glass+rim*(tint*1.22+.11)*(1.+.66*highlight),body);
        a=mix(exp(-max(0.,edge)*34.)*.35,1.,body);
        // Every badge follows the same fade, including the winners.
        if(gather) a*=1.-smoothstep(.0,.28,lock);
        color=mix(color,vec3(dot(color,vec3(.21,.71,.08)))*.3,drain);
        a*=1.-.71*smoothstep(.16,.47,lock);
    }
    ALBEDO=color*badge_data.z;
    ALPHA=a*badge_data.w;
}



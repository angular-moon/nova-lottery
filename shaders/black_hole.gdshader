shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, fog_disabled, cull_disabled;

uniform float clock;
float disk_time() { return clock; }

#include "res://shaders/black_hole.gdshaderinc"

void fragment() {
    vec4 hole = black_hole(UV);
    ALBEDO = hole.rgb;
    ALPHA = hole.a;
}

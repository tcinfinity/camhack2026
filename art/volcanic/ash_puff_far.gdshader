shader_type spatial;
// One billow of a distant volcano's ash column, beyond the depth fog, so it
// reads against the sky (see ash_puff.gdshaderinc).
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

#include "res://art/volcanic/ash_puff.gdshaderinc"

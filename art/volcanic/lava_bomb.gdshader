shader_type spatial;
// The volcano's lava bomb on a surface run: lava_rock.gdshaderinc without fog,
// since Earth tracks it and it must read through the haze (RunSky).
render_mode unshaded, fog_disabled;

#include "res://art/volcanic/lava_rock.gdshaderinc"

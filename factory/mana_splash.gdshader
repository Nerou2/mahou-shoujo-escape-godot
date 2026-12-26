shader_type canvas_item;
render_mode unshaded;

#define REFRACT
uniform sampler2D background : hint_screen_texture, repeat_disable, filter_linear;
#include "res://factory/mana_splash.gdshaderinc"

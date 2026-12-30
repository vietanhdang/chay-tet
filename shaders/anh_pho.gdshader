shader_type spatial;
// Mặt phố dán ảnh chụp thật (scripts/world/photo_front.gd). Ảnh đã có sẵn sáng tối nên chỉ ăn nắng nhẹ.
render_mode ambient_light_disabled;
#include "res://shaders/air.gdshaderinc"
uniform sampler2D anh : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec4 o = vec4(0.0, 0.0, 1.0, 1.0);      // chỗ của tấm này trong ảnh gộp
uniform float night = 0.0;
varying vec3 wpos;
varying vec3 wnrm;
varying float v_sun;
void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}
void fragment() {
	vec4 c = texture(anh, UV * o.zw + o.xy);
	if (c.a < 0.5) { discard; }
	vec2 hs = house_shade(wpos, wnrm, false);
	v_sun = hs.x * 0.28;
	c.rgb = mix(c.rgb, sqrt(c.rgb) * 0.62, 0.3);      // ảnh chụp ngược nắng có bóng rất gắt: nâng vùng tối lên
	ALBEDO = c.rgb;
	ROUGHNESS = 0.95;
	SPECULAR = 0.0;
	float lamp = night * exp(-max(wpos.y - 1.2, 0.0) / 3.2);
	EMISSION = c.rgb * mix(air_light(wnrm, hs.y), vec3(dot(air_light(wnrm, 1.0), vec3(0.333))), 0.5) * 0.92 + c.rgb * vec3(1.0, 0.76, 0.5) * 0.5 * lamp;
	FOG = air_fog(wpos, CAMERA_POSITION_WORLD);
}
void light() {
	DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * (LIGHT_IS_DIRECTIONAL ? v_sun : 1.0) * max(dot(NORMAL, LIGHT), 0.0) / PI;
}

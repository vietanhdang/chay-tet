shader_type spatial;
// Mặt hồ: gợn lăn tăn, soi trời và soi mờ hàng cây ven bờ. Không cần dựng cảnh lần hai nên máy yếu vẫn chạy được.
render_mode ambient_light_disabled, specular_disabled;
#include "res://shaders/air.gdshaderinc"

uniform vec3 deep : source_color = vec3(0.34, 0.45, 0.33);
uniform float bank = 9.0;      // hàng cây, dãy nhà bên bờ cao chừng nào trong bóng nước (độ)

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

vec2 ripple(vec2 p, float t) {
	// đạo hàm của vài lớp sóng nhỏ chạy lệch hướng nhau
	vec2 g = vec2(0.0);
	g += vec2(0.8, 0.6) * cos(dot(p, vec2(0.8, 0.6)) * 1.7 + t * 1.1);
	g += vec2(-0.5, 0.86) * cos(dot(p, vec2(-0.5, 0.86)) * 2.9 - t * 1.4 + sin(p.x * 0.31) * 1.5);
	g += vec2(0.95, -0.3) * cos(dot(p, vec2(0.95, -0.3)) * 5.3 + t * 2.1 + sin(p.y * 0.47) * 2.0) * 0.7;
	g += vec2(0.2, 0.98) * cos(dot(p, vec2(0.2, 0.98)) * 8.7 - t * 2.6 + sin(p.x * 0.9) * 1.3) * 0.5;
	return g;
}

void fragment() {
	vec3 d = wpos - CAMERA_POSITION_WORLD;
	float dist = length(d);
	d /= max(dist, 0.001);
	// chỗ gió, chỗ lặng
	float calm = 0.55 + 0.45 * sin(wpos.x * 0.043 + sin(wpos.z * 0.031) * 2.0 + TIME * 0.05);
	vec2 g = ripple(wpos.xz, TIME) * mix(0.05, 0.012, smoothstep(10.0, 140.0, dist)) * calm;
	vec3 n = normalize(vec3(-g.x, 1.0, -g.y));
	vec3 r = reflect(d, n);
	r.y = abs(r.y);
	float fre = 0.04 + 0.96 * pow(1.0 - clamp(-dot(d, n), 0.0, 1.0), 5.0);
	float elev = degrees(asin(clamp(r.y, 0.0, 1.0)));
	float az = atan(r.x, r.z);
	float edge = bank * (0.75 + 0.25 * sin(az * 23.0) + 0.18 * sin(az * 61.0 + 1.7));
	vec3 sky = mix(g_hor, g_zen, clamp(r.y * 1.4, 0.0, 1.0));
	vec3 trees = mix(vec3(0.05, 0.085, 0.04), vec3(0.11, 0.14, 0.07), 0.5 + 0.5 * sin(az * 37.0)) * (g_hor + g_bounce) * 0.55;
	vec3 seen = mix(trees, sky, smoothstep(edge - 2.5, edge + 2.5, elev));
	vec3 body = deep * (g_zen * 0.6 + g_hor * 0.5);
	vec3 col = mix(body, seen, clamp(fre * 1.25, 0.0, 0.9));
	col += g_glow * pow(max(dot(r, g_sun), 0.0), 220.0) * 2.5;
	vec4 fog = air_fog(wpos, CAMERA_POSITION_WORLD);
	ALBEDO = vec3(0.0);
	ROUGHNESS = 1.0;
	EMISSION = mix(col, fog.rgb, fog.a);
}

shader_type spatial;
// Vật liệu chung cho nhà, cột điện, đồ vật: màu đỉnh làm màu chính.
// UV.x > 1.5: phần tự phát sáng khi trời tối, UV.y là độ sáng.
// Phần còn lại của UV.x là loại bề mặt (MeshKit.tag): 0 trơn, 0.2 tường, 0.3 tường có cửa sổ, 0.4 kính,
// 0.5 lòng cửa hàng, 0.6 cửa cuốn, 0.7 gạch vỉa hè, 0.8 mái ngói, 0.9 lá cây, 1.0 da, 1.1 vải, 1.2 tóc.
render_mode ambient_light_disabled;
#include "res://shaders/air.gdshaderinc"

uniform float night : hint_range(0.0, 1.0) = 0.0;
uniform float wet : hint_range(0.0, 1.0) = 0.0;
uniform sampler2D wall_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform float wall_tex_amount = 0.35;
// chất liệu có độ sần (tools/bake/pho.py): RG độ nghiêng, B sáng tối; chỉ vật liệu của phố mới gắn
uniform float has_tex = 0.0;
uniform sampler2D tuong_tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D via_tex : filter_linear_mipmap_anisotropic, repeat_enable;

varying vec3 wpos;
varying vec3 wnrm;
varying vec3 lpos;
varying vec3 v_thin;       // ánh xuyên qua lá, qua vành tai
varying float v_sun;       // nắng lọt qua dãy nhà
varying float v_wrap;     // da và vải: nắng ăn mềm qua mép tối

void vertex() {
	lpos = VERTEX;
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	if (UV.x > 0.85 && UV.x < 0.95) {
		// gió: cả tán đưa chậm, lá rung nhanh; càng cao càng đưa nhiều
		float k = smoothstep(1.0, 7.0, wpos.y);
		float ph = dot(wpos.xz, vec2(0.11, 0.07));
		vec3 w = vec3(sin(TIME * 0.9 + ph) * 0.11 + sin(TIME * 2.3 + ph * 5.0) * 0.03, 0.0, cos(TIME * 0.7 + ph * 1.3) * 0.08) * k;
		w += NORMAL * sin(TIME * 4.1 + dot(wpos, vec3(2.1, 1.7, 1.9))) * 0.02 * k;
		VERTEX += w;
		wpos += w;
	}
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

float hash(vec2 p) {
	p = fract(p * vec2(0.1031, 0.1030));
	p += dot(p, p.yx + 33.33);
	return fract((p.x + p.y) * p.x);
}

#ifdef LITE
// máy yếu: lấy nhiễu từ ảnh vân tường thay vì tự tính
float vnoise(vec2 p) { return clamp(texture(wall_tex, p * 0.055).r * 1.6 - 0.35, 0.0, 1.0); }
#else
float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}
#endif

void fragment() {
	// màu đỉnh khai báo bằng mã màu web (sRGB), phải đổi sang tuyến tính mới ra đúng màu
	vec3 base = pow(COLOR.rgb, vec3(2.0));
	vec3 col = base;
	float g = step(1.5, UV.x);
	float glow = g * UV.y;
	int kind = int((UV.x - 2.0 * g) * 10.0 + 0.5);
	bool flat_up = abs(wnrm.y) > 0.6;
	// u chạy ngang theo mặt tường, y là độ cao
	vec2 q = flat_up ? wpos.xz : vec2(dot(wpos.xz, vec2(-wnrm.z, wnrm.x)), wpos.y);
	float far = clamp(length(VERTEX) / 90.0, 0.0, 1.0);
	float rough = 0.92;
	float spec = 0.0;
	vec3 emi = base;
	vec3 thin = vec3(0.0);
	float wrap = 0.0;
	float occ = 1.0;
	vec3 rim = vec3(0.0);
	float shopfront = 0.0;
	vec3 rel = vec3(0.5, 0.5, 0.5);      // độ sần của bề mặt đang vẽ
	float rk = 0.0;
	if (kind == 2 || kind == 3) {
		float t = texture(wall_tex, q * 0.17).r;
		float t2 = texture(wall_tex, q * 0.045 + 0.37).r;
		col *= mix(1.0, 0.45 + t * 0.95, 0.35) * mix(1.0, 0.5 + t2 * 0.9, 0.5);
		if (has_tex > 0.5) {
			rel = texture(tuong_tex, q * 0.25).rgb;
			col *= clamp(0.18 + rel.b * 1.64, 0.0, 1.5);
			rk = 0.85;
		}
		if (!flat_up) {
			// nước mưa chảy thành vệt, chân tường ố
#ifndef LITE
			float streak = vnoise(vec2(q.x * 3.1, q.y * 0.16)) * vnoise(vec2(q.x * 9.0, q.y * 0.35 + 7.0));
			col *= mix(vec3(1.0), vec3(0.66, 0.65, 0.62), smoothstep(0.3, 0.75, streak));
			float moss = smoothstep(0.55, 0.85, vnoise(q * vec2(0.7, 0.45) + 11.0) - 0.05 * q.y);
			col *= mix(vec3(1.0), vec3(0.62, 0.68, 0.5), moss * 0.7);
#endif
			col *= mix(0.68, 1.0, smoothstep(0.0, 1.5 + vnoise(vec2(q.x * 1.7, 3.0)), q.y));
			if (kind == 3) {
				vec2 c = vec2(q.x / 3.1, q.y / 3.3);
				vec2 f = fract(c);
				float r = hash(floor(c));
				float has = step(0.18, fract(r * 17.0)) * step(0.5, floor(c.y) + 0.6);      // ô nào cũng có cửa thì trông giả
				float w = step(0.33, f.x) * step(f.x, 0.67) * step(0.32, f.y) * step(f.y, 0.74) * has;
				// khuôn cửa sáng, bệ cửa có vệt nước, song giữa
				float trim = step(0.30, f.x) * step(f.x, 0.70) * step(0.28, f.y) * step(f.y, 0.765) * has - w;
				float drip = has * step(0.3, f.x) * step(f.x, 0.7) * smoothstep(0.0, 0.28, f.y) * step(f.y, 0.28);
				float bar = max(step(abs(f.x - 0.5), 0.012), step(abs(f.y - 0.6), 0.01));
				col = mix(col * (1.0 - 0.25 * drip), col * 1.35 + 0.05, trim);
				vec3 pane = mix(vec3(0.05, 0.075, 0.1) + r * 0.05, vec3(0.2, 0.26, 0.24), step(0.72, r));
				col = mix(col, mix(pane, vec3(0.32, 0.31, 0.28), bar), w * 0.92);
				emi = vec3(1.0, 0.78, 0.48);
				glow = w * step(0.55, r) * 0.6;
			}
		} else {
			col *= 0.8;
		}
	} else if (kind == 4) {
		// cửa kính: khung nhôm, rèm, bóng trời
		vec2 c = vec2(q.x / 0.72, q.y / 1.15);
		vec2 f = abs(fract(c) - 0.5);
		float frame = max(step(0.455, f.x), step(0.47, f.y));
		float curtain = 0.5 + 0.5 * sin(q.x * 38.0 + hash(floor(c.xx)) * 6.0);
		float r = hash(vec2(floor(q.x / 2.2), floor(q.y / 3.2)));
		vec3 sky = mix(vec3(0.05, 0.075, 0.1), vec3(0.3, 0.42, 0.52), vnoise(q * vec2(0.7, 0.5)) * 0.8);
		vec3 day = mix(sky * 0.75, vec3(0.36, 0.3, 0.22) * (0.7 + 0.3 * curtain), step(0.6, r) * 0.7);
		day = mix(day, vec3(0.25, 0.26, 0.27), frame * 0.8);
		col = mix(day, col * 0.8, night * g);
		emi *= (0.7 + 0.3 * curtain) * (1.0 - frame * 0.85);
		rough = 0.2;
		spec = 0.5;
		vec3 rf = reflect(normalize(wpos - CAMERA_POSITION_WORLD), wnrm);
		float fr = 0.10 + 0.75 * pow(1.0 - clamp(dot(-normalize(wpos - CAMERA_POSITION_WORLD), wnrm), 0.0, 1.0), 4.0);
		rim = mix(g_bounce * 0.6, mix(g_hor, g_zen, clamp(rf.y, 0.0, 1.0)), smoothstep(-0.12, 0.2, rf.y + vnoise(q * vec2(0.5, 0.35)) * 0.25 - 0.1)) * fr * (1.0 - frame);
	} else if (kind == 5) {
		// lòng cửa hàng có chiều sâu thật: bắn tia nhìn vào căn phòng tưởng tượng.
		// COLOR.r chọn kiểu: tạp hóa, quần áo, quán ăn, thùng hộp
		int shop = int(COLOR.r * 4.0);
		float W = COLOR.b * 10.0;
		const float H = 2.7;
		const float D = 3.4;
		vec3 o = vec3(COLOR.g * W, COLOR.a * H, 0.0);
		vec3 dw = normalize(wpos - CAMERA_POSITION_WORLD);
		vec3 ux = vec3(wnrm.z, 0.0, -wnrm.x);
		vec3 d = vec3(dot(dw, ux), dw.y, max(-dot(dw, wnrm), 0.02));
		float sd = floor(dot(wpos.xz - ux.xz * o.x, vec2(1.3, 2.1)));     // mỗi tiệm một kiểu bày
		float tz = D / d.z;
		float tx = (d.x > 0.0 ? W - o.x : -o.x) / (abs(d.x) < 1e-4 ? 1e-4 : d.x);
		float ty = (d.y > 0.0 ? H - o.y : -o.y) / (abs(d.y) < 1e-4 ? 1e-4 : d.y);
		float th = min(tz, min(tx, ty));
		vec3 h = o + d * th;
		vec3 wl = shop == 2 ? vec3(0.66, 0.70, 0.62) : mix(vec3(0.72, 0.62, 0.48), vec3(0.60, 0.64, 0.66), hash(vec2(sd, 1.0)));
		vec3 inner;
		bool wall = false;
		if (th == ty) {
			if (d.y > 0.0) {
				// trần trắng, đèn tuýp
				vec2 l = abs(vec2(h.x - W * 0.5, h.z - 1.5));
				inner = vec3(0.62, 0.6, 0.55) + vec3(3.0, 2.8, 2.3) * smoothstep(0.62, 0.55, l.x) * smoothstep(0.075, 0.05, l.y);
			} else {
				vec2 tl = abs(fract(h.xz / 0.4) - 0.5);
				inner = mix(vec3(0.42, 0.34, 0.27), vec3(0.5, 0.48, 0.44), hash(vec2(sd, 2.0))) * (1.0 - 0.3 * smoothstep(0.46, 0.49, max(tl.x, tl.y)));
				inner *= 0.55 + 0.45 * smoothstep(0.0, 0.6, min(min(h.x, W - h.x), D - h.z));
			}
		} else {
			vec2 s = th == tz ? vec2(h.x, h.y) : vec2(h.z + 20.0, h.y);
			inner = wl;
			wall = true;
			if (shop == 0 || shop == 3 || (shop == 1 && th == tz)) {
				// kệ gỗ ba bốn tầng, hàng xếp so le
				float ch = shop == 3 ? 0.62 : 0.46;
				vec2 c = vec2(s.x / (shop == 3 ? 0.46 : 0.17), (s.y - 0.12) / ch);
				vec2 f = fract(c);
				vec2 id = floor(c) + sd;
				float r = hash(id);
				vec3 item = shop == 3 ? mix(vec3(0.55, 0.38, 0.22), vec3(0.62, 0.5, 0.34), r)
					: mix(vec3(0.62, 0.10, 0.07), mix(vec3(0.72, 0.52, 0.14), mix(vec3(0.16, 0.34, 0.22), vec3(0.66, 0.60, 0.50), step(0.55, fract(r * 7.0))), step(0.5, fract(r * 5.0))), step(0.38, r));
				item *= 0.75 + 0.35 * smoothstep(0.0, 0.4, f.x) * smoothstep(1.0, 0.6, f.x);
				float top = 0.45 + 0.42 * fract(r * 13.0);
				float has = step(0.07, f.x) * step(f.x, 0.93) * step(0.07, f.y) * step(f.y, top) * step(0.1, fract(r * 23.0));
				vec3 back = wl * mix(0.62, 0.3, smoothstep(0.55, 1.0, f.y));
				inner = mix(mix(back, item * mix(0.6, 1.0, f.y / top), has), vec3(0.34, 0.22, 0.13), step(f.y, 0.07));
				inner = mix(inner, wl, step(2.35, s.y));
			} else if (shop == 1) {
				// quần áo treo san sát trên giá hai bên
				float row = fract((s.y - 0.2) / 1.15);
				float ci = floor(s.x / 0.11);
				float r = hash(vec2(ci, floor((s.y - 0.2) / 1.15) + sd));
				vec3 cloth = mix(vec3(0.70, 0.16, 0.14), mix(vec3(0.80, 0.70, 0.55), vec3(0.24, 0.32, 0.46), step(0.45, fract(r * 7.0))), step(0.3, r));
				float on = step(0.1 + 0.3 * fract(r * 11.0), row) * step(row, 0.88);
				inner = mix(wl * 0.8, cloth * (0.5 + 0.5 * sin(fract(s.x / 0.11) * 3.14)), on);
				inner = mix(inner, vec3(0.3), smoothstep(0.015, 0.005, abs(row - 0.91)));
			} else {
				// quán ăn: ốp gạch men, tranh và bảng giá treo tường
				vec2 tl = abs(fract(s / 0.2) - 0.5);
				vec3 tile = vec3(0.74, 0.80, 0.78) * (1.0 - 0.2 * step(0.455, max(tl.x, tl.y)));
				inner = mix(wl, tile, step(s.y, 1.25));
				vec2 pc = vec2(fract(s.x / 1.3) - 0.5, s.y - 1.85);
				float pin = step(abs(pc.x), 0.32) * step(abs(pc.y), 0.24) * step(0.3, hash(vec2(floor(s.x / 1.3), sd)));
				inner = mix(inner, mix(vec3(0.62, 0.09, 0.06), vec3(0.85, 0.72, 0.42), step(0.02, abs(fract(pc.y * 11.0) - 0.5) - 0.2)), pin);
			}
			inner *= 0.62 + 0.38 * smoothstep(0.0, 0.5, h.y);
			inner *= 0.7 + 0.3 * smoothstep(0.0, 0.45, th == tz ? min(h.x, W - h.x) : D - h.z);
		}
		// đồ bày giữa tiệm: hai lớp quầy, bàn, sạp ở độ sâu khác nhau
		for (int i = 1; i >= 0; i--) {
			float zz = i == 0 ? 0.75 : 2.0;
			float t2 = zz / d.z;
			if (t2 < th) {
				vec3 m = o + d * t2;
				float cw = shop == 2 ? 1.25 : 0.95;
				float ci = floor(m.x / cw + float(i) * 0.4);
				float fx = fract(m.x / cw + float(i) * 0.4);
				float r = hash(vec2(ci + sd, float(i) + 4.0));
				float ht = shop == 2 ? 0.62 : 0.55 + 0.5 * r;
				float on = step(0.36, r) * step(0.1, fx) * step(fx, 0.9) * step(m.y, ht);
				vec3 it = shop == 2 ? mix(vec3(0.60, 0.07, 0.05), vec3(0.08, 0.22, 0.48), step(0.65, r)) : mix(vec3(0.50, 0.34, 0.2), vec3(0.62, 0.55, 0.45), r);
				if (shop == 2) { on *= max(step(0.5, m.y), step(abs(abs(fx - 0.5) - 0.28), 0.09) * step(m.y, 0.36)); it = m.y > 0.5 ? vec3(0.62, 0.64, 0.66) : it; }
				else {
					float g = hash(vec2(floor(m.x / 0.15), floor(m.y / 0.16)) + sd);
					it = mix(it, mix(vec3(0.75, 0.2, 0.1), vec3(0.85, 0.62, 0.16), g), step(ht - 0.17, m.y) * 0.85);
				}
				inner = mix(inner, it * (0.45 + 0.55 * m.y / ht), on);
				h = mix(h, m, on);
			}
		}
		// đèn trong tiệm toả từ trần, gần cửa thì hứng sáng ngoài phố
		float il = 0.55 + 0.75 / (1.0 + 0.8 * dot(h - vec3(W * 0.5, 2.5, 1.5), h - vec3(W * 0.5, 2.5, 1.5)));
		vec3 dayl = (g_hor * 0.5 + g_bounce * 0.3) * exp(-h.z * 0.75);
		vec3 lampc = vec3(1.0, 0.84, 0.62) * il * (UV.y > 0.3 ? 1.0 : 0.16);
		emi = inner * (dayl + lampc * mix(0.42, 0.85, night));
		col = vec3(0.0);
		glow = 0.0;
		shopfront = 1.0;
	} else if (kind == 1) {
		// vải bạt: sọc trắng xen, đường may, vệt mưa bám bụi
		float st = step(0.5, fract(q.x / 0.62));
		float on = step(0.35, fract(dot(base, vec3(31.7, 17.3, 9.1))));
		col = mix(col, vec3(0.55, 0.52, 0.46), st * on);
		col *= 0.78 + 0.3 * vnoise(vec2(q.x * 1.7, dot(wpos, vec3(0.6)))) - 0.12 * smoothstep(0.46, 0.5, abs(fract(q.x / 1.24) - 0.5));
		thin = col * 0.35;
	} else if (kind == 6) {
		float s = fract(q.y / 0.11);
		col *= mix(0.62 + 0.45 * smoothstep(0.0, 0.7, s), 0.88, far);
		col *= 0.8 + 0.25 * vnoise(q * vec2(1.3, 0.5));
		float rust = smoothstep(0.62, 0.9, vnoise(q * vec2(2.3, 0.6) + 3.0) + 0.3 * smoothstep(0.9, 0.0, q.y));
		col = mix(col, vec3(0.16, 0.085, 0.05), rust * 0.45);
		spec = 0.15; rough = 0.5;
		rel.g = 0.5 + (s - 0.45) * 0.55 * (1.0 - far);
		rk = 0.8;
	} else if (kind == 7) {
		rel = texture(via_tex, wpos.xz / 3.2).rgb;
		rk = 0.8;
		col *= clamp(rel.b * 2.0, 0.0, 1.5) * (0.62 + 0.3 * vnoise(wpos.xz * 0.6)) * (0.86 + 0.2 * vnoise(wpos.xz * 0.13 + 4.0));
		col = mix(col, col * vec3(1.08, 0.72, 0.58), step(0.62, hash(floor(wpos.xz / 12.8))) * 0.75);      // đoạn lát gạch đỏ
		rough = mix(0.85, 0.3, wet);
#ifdef PLUS
		rough = mix(rough, 0.1, wet * smoothstep(0.5, 0.75, vnoise(wpos.xz * 0.5)));
#endif
		spec = 0.3 * wet;
	} else if (kind == 8) {
		float s = fract(wpos.y / 0.16);
		float k = sin(q.x * 21.0);
		col *= mix((0.6 + 0.5 * s) * (0.86 + 0.14 * k), 0.85, far) * (0.7 + 0.45 * vnoise(wpos.xz * 0.9));
	} else if (kind == 9) {
		// lá: mảng sáng tối lẫn nhau, trong tán tối, mép ngoài nắng xuyên qua
		float n = vnoise(q * 7.0 + lpos.yz * 2.7);
		float n2 = vnoise(lpos.xz * 1.3 + lpos.y);
		col *= (1.15 + 0.9 * n) * (0.85 + 0.4 * n2);
		col = mix(col, col * vec3(1.25, 1.12, 0.55), smoothstep(0.55, 0.95, n) * 0.6);
#ifdef LITE
		col *= 0.6;
#endif
		occ = COLOR.a * (0.95 + 0.4 * n);
		thin = col * vec3(1.15, 1.2, 0.5) * 0.7 * COLOR.a;
		wrap = 0.35;
#ifndef LITE
		NORMAL = normalize(NORMAL + (vec3(n, vnoise(q * 8.0 + 9.0), n2) - 0.5) * 1.3 * (1.0 - far * 0.6));
#endif
	} else if (kind == 13) {
		// cửa sổ có khung, cánh, rèm nằm lùi sau kính; R chọn kiểu, G B là chỗ trên cửa, A là bề rộng
		float W = max(COLOR.a * 10.0, 0.5);
		vec2 p = vec2(COLOR.g * W, COLOR.b * 1.9);
		int style = int(COLOR.r * 4.0);
		float rn = fract(COLOR.r * 4.0);
		float cols = max(2.0, floor(W / 0.62 + 0.5));
		float pw = W / cols;
		float pi = floor(p.x / pw);
		vec2 f = vec2(fract(p.x / pw) * pw, p.y > 1.42 ? p.y - 1.42 : p.y);
		vec2 sz = vec2(pw, p.y > 1.42 ? 0.48 : 1.42);
		vec2 e = min(f, sz - f);
		float ed = min(e.x, e.y);
		vec3 fc = style == 0 ? vec3(0.34, 0.35, 0.36) : (style == 1 ? mix(vec3(0.10, 0.20, 0.15), vec3(0.22, 0.12, 0.07), step(0.5, rn)) : (style == 2 ? mix(vec3(0.14, 0.24, 0.2), vec3(0.3, 0.2, 0.12), step(0.6, rn)) : vec3(0.62, 0.61, 0.56)));
		float fw = style == 0 ? 0.03 : 0.055;
		float fr = 1.0 - smoothstep(fw - 0.008 - far * 0.02, fw + 0.008 + far * 0.02, ed);
		vec3 dw = normalize(wpos - CAMERA_POSITION_WORLD);
		vec3 ux = vec3(wnrm.z, 0.0, -wnrm.x);
		vec3 dv = vec3(dot(dw, ux), dw.y, max(-dot(dw, wnrm), 0.12));
		bool shut_pane = (style == 2 && p.y < 1.42) || (style == 1 && hash(vec2(pi, rn * 91.0)) < 0.3 && p.y < 1.42);
		if (shut_pane) {
			float sl = fract(p.y / 0.075);
			col = mix(fc * (0.5 + 0.65 * sl) * (0.9 + 0.2 * vnoise(q * vec2(9.0, 1.2))), fc * 1.1, fr);
			glow = 0.0;
		} else {
			// rèm ở sau kính 18 cm, rồi tới căn phòng tối
			vec2 rp = p + dv.xy / dv.z * 0.18;
			float open_c = mix(0.12, 0.95, hash(vec2(rn * 77.0, 3.0)));
			float side = abs(rp.x / W - 0.5) * 2.0;
			float cur = smoothstep(open_c, open_c + 0.03, side) * step(0.02, rp.x) * step(rp.x, W - 0.02);
			float fold = 0.72 + 0.28 * sin(rp.x * 46.0 + sin(rp.x * 13.0) * 2.0);
			vec3 cc = mix(vec3(0.58, 0.50, 0.38), mix(vec3(0.5, 0.26, 0.2), vec3(0.34, 0.42, 0.42), step(0.5, fract(rn * 7.0))), step(0.55, fract(rn * 13.0)));
			vec2 bp = p + dv.xy / dv.z * 2.2;
			vec3 room = mix(vec3(0.055, 0.05, 0.045), vec3(0.12, 0.105, 0.085), smoothstep(2.6, 0.2, abs(bp.y - 1.0))) * (0.8 + 0.4 * hash(floor(bp / 0.9)));
			col = mix(mix(room, cc * fold * 0.55, cur), fc, fr);
			col *= 0.6 + 0.4 * smoothstep(0.0, 0.16, 1.9 - p.y);      // bóng mép trên
			emi = mix(vec3(1.0, 0.78, 0.48) * (0.45 + 0.5 * smoothstep(0.0, 2.2, bp.y)), cc * fold * vec3(1.5, 1.2, 0.8), cur) * (1.0 - fr);
			rough = 0.15; spec = 0.4 * (1.0 - fr);
			vec3 rf = reflect(dw, wnrm);
			float fre = 0.09 + 0.7 * pow(1.0 - clamp(-dot(dw, wnrm), 0.0, 1.0), 4.0);
			// soi bóng dãy nhà bên kia rồi tới trời; mỗi cánh kính nghiêng một chút
			float hz = rf.y + (hash(vec2(pi, rn * 31.0)) - 0.5) * 0.12 + vnoise(q * 1.1) * 0.05 - 0.62 + wpos.y * 0.03;
			rim = mix(g_bounce * 0.35, mix(g_hor, g_zen, clamp(rf.y, 0.0, 1.0)), smoothstep(-0.03, 0.03, hz)) * fre * (1.0 - fr);
		}
	} else if (kind == 14) {
		// sơn xe, kim loại mạ: lớp bóng phản chiếu trời và mặt đường
		vec3 r = reflect(-normalize(CAMERA_POSITION_WORLD - wpos), normalize(wnrm));
		float f = 0.05 + 0.75 * pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 4.0);
		rim = mix(g_bounce * 0.5, mix(g_hor, g_zen, clamp(r.y * 1.3, 0.0, 1.0)), smoothstep(-0.06, 0.10, r.y)) * f;
		rough = 0.22; spec = 0.9;
		occ = COLOR.a;
	} else if (kind >= 10) {
		// người: da mịn ửng ấm chỗ khuất, vải nhám có nếp, tóc óng theo sợi
		float nv = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
		occ = COLOR.a;
		if (kind == 10) {
			wrap = 0.45;
			thin = col * vec3(0.5, 0.12, 0.06) * 0.35;
			rim = vec3(1.0, 0.62, 0.45) * pow(1.0 - nv, 3.0) * 0.10;
			spec = 0.28; rough = 0.58;
		} else if (kind == 11) {
			wrap = 0.25;
#ifndef LITE
			float cl = clamp(1.0 - length(VERTEX) / 9.0, 0.0, 1.0);
			vec2 wv = vec2(lpos.x + lpos.z, lpos.y) * 260.0;
			col *= 1.0 - 0.10 * cl * (sin(wv.x) * sin(wv.y) * 0.5 + 0.5);
			float f1 = vnoise(vec2(lpos.x * 9.0 + lpos.z * 7.0, lpos.y * 17.0));
			float f2 = vnoise(vec2(lpos.z * 11.0 - lpos.x * 6.0 + 4.0, lpos.y * 13.0));
			NORMAL = normalize(NORMAL + (vec3(f1, f2, f1 * f2) - 0.45) * 0.34 * (1.0 - far));
			col *= 0.9 + 0.2 * f1;
#endif
			rim = col * pow(1.0 - nv, 2.5) * 0.55;       // lông vải bắt sáng ở mép
		} else {
			wrap = 0.2;
			float st = 0.5 + 0.5 * sin((lpos.x * 1.7 + lpos.z) * 210.0 + sin(lpos.y * 40.0));
			col *= 0.88 + 0.24 * st;
			rim = (col + 0.02) * pow(1.0 - nv, 2.0) * 0.35;
			spec = 0.05; rough = 0.55;
		}
	} else {
		float t = texture(wall_tex, (flat_up ? wpos.xz : (abs(wnrm.x) > 0.5 ? wpos.zy : wpos.xy)) * 0.25).r;
		col *= mix(1.0, 0.6 + t * 0.8, wall_tex_amount);
		rough = mix(0.8, 0.35, wet);
		// xe, người, đồ vật (không có vân tường): sơn hơi bóng
		spec = wall_tex_amount < 0.01 ? 0.25 : 0.0;
	}
#ifdef PLUS
	if (kind == 4) { rough = 0.08; spec = 0.7; }
#endif
	if (has_tex * rk > 0.0) {
#ifndef LITE
		vec2 nt = (rel.rg * 2.0 - 1.0) * rk * (1.0 - far * 0.7);
		vec3 tu = flat_up ? vec3(1.0, 0.0, 0.0) : vec3(-wnrm.z, 0.0, wnrm.x);
		vec3 tv = flat_up ? vec3(0.0, 0.0, -1.0) : vec3(0.0, -1.0, 0.0);
		NORMAL = normalize((VIEW_MATRIX * vec4(normalize(wnrm + tu * nt.x + tv * nt.y), 0.0)).xyz);
#endif
	}
	ALBEDO = col * (1.0 - glow * night * 0.6);
	ROUGHNESS = rough;
	SPECULAR = spec;
	v_wrap = wrap;
	v_thin = thin;
	vec3 wn = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec2 hs = house_shade(wpos, wnrm, flat_up && wpos.y < 0.5);
	v_sun = hs.x;
	vec3 amb = air_light(wn, hs.y) * occ;
	FOG = air_fog(wpos, CAMERA_POSITION_WORLD);
	// đèn đường và đèn cửa hàng hắt lên phần thấp của phố
	float lamp = night * exp(-max(wpos.y - 1.2, 0.0) / 3.2);
#ifdef PLUS
	vec3 street = col * vec3(1.0, 0.76, 0.5) * 0.27 * lamp;
#else
	vec3 street = col * vec3(1.0, 0.76, 0.5) * 0.4 * lamp;
#endif
	EMISSION = (ALBEDO * amb + rim * (kind == 4 || kind == 13 || kind == 14 ? vec3(1.0) : amb) + thin * amb * 0.3) + street * (1.0 - g) + emi * shopfront + emi * glow * night * (kind == 4 || kind == 13 ? 1.3 : 2.2);
}

void light() {
	float att = ATTENUATION * (LIGHT_IS_DIRECTIONAL ? v_sun : 1.0);
	float nl = dot(NORMAL, LIGHT);
	float d = max((nl + v_wrap) / (1.0 + v_wrap), 0.0);
	DIFFUSE_LIGHT += LIGHT_COLOR * att * d / PI;
	DIFFUSE_LIGHT += v_thin / max(ALBEDO, vec3(0.02)) * LIGHT_COLOR * att * max(-nl, 0.0) / PI;
	if (SPECULAR_AMOUNT > 0.01 && nl > 0.0) {
		vec3 h = normalize(VIEW + LIGHT);
		float a = max(ROUGHNESS * ROUGHNESS, 0.02);
		float nh = max(dot(NORMAL, h), 0.0);
		float k = nh * nh * (a * a - 1.0) + 1.0;
		SPECULAR_LIGHT += LIGHT_COLOR * att * nl * SPECULAR_AMOUNT * min(a * a / (PI * k * k), 12.0) * 0.08;
	}
}

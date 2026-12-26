shader_type canvas_item;
// F1/F.1-2 角色统一外描边 + 柔和顶部轮廓光（单 pass，WebGL2 / Compatibility 兼容）。
// 仅挂在精灵节点上，不作用到血条与名牌；严格保住原图本体颜色，不产生内部青色噪点。

uniform bool enabled = true;
uniform vec4 outline_color : source_color = vec4(0.051, 0.047, 0.055, 1.0);
uniform float outline_px = 1.5;
uniform vec4 rim_color : source_color = vec4(0.83, 0.98, 0.94, 1.0);
uniform float rim_strength = 0.15;

varying vec4 v_modulate;

void vertex() {
	v_modulate = COLOR;
}

void fragment() {
	vec4 tex = texture(TEXTURE, UV);
	if (!enabled || v_modulate.a <= 0.001) {
		COLOR = tex * v_modulate;
	} else {
		vec2 px = TEXTURE_PIXEL_SIZE * outline_px;
		float a_u = texture(TEXTURE, UV + vec2(0.0, -px.y)).a;
		float a_d = texture(TEXTURE, UV + vec2(0.0, px.y)).a;
		float a_l = texture(TEXTURE, UV + vec2(-px.x, 0.0)).a;
		float a_r = texture(TEXTURE, UV + vec2(px.x, 0.0)).a;
		float a_ul = texture(TEXTURE, UV + vec2(-px.x, -px.y)).a;
		float a_ur = texture(TEXTURE, UV + vec2(px.x, -px.y)).a;
		float a_dl = texture(TEXTURE, UV + vec2(-px.x, px.y)).a;
		float a_dr = texture(TEXTURE, UV + vec2(px.x, px.y)).a;

		if (tex.a < 0.12) {
			float neighbor_max = max(max(max(a_u, a_d), max(a_l, a_r)), max(max(a_ul, a_ur), max(a_dl, a_dr)));
			if (neighbor_max > 0.25) {
				COLOR = vec4(outline_color.rgb, outline_color.a * v_modulate.a);
			} else {
				COLOR = vec4(0.0);
			}
		} else {
			// 仅在实体顶部外缘（上方透明且下方有实心主体）叠加很淡的轮廓光，避免细腿/暗色 Boss 出现内部噪点。
			float top_edge = (1.0 - step(0.25, a_u)) * step(0.50, a_d);
			float luma = dot(tex.rgb, vec3(0.299, 0.587, 0.114));
			float rim = top_edge * rim_strength * (0.28 + 0.72 * smoothstep(0.08, 0.55, luma));
			vec3 lit_rgb = mix(tex.rgb, rim_color.rgb, clamp(rim, 0.0, 0.25));
			COLOR = vec4(lit_rgb, tex.a) * v_modulate;
		}
	}
}

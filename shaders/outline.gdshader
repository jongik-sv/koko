shader_type canvas_item;
// 내 캐릭터 테두리 (2026-12-08, 사용자: "내 캐릭이 잘 안보여. 테두리를 쳐서 잘 보이게 해줘").
// 그림 밖 1텍셀에 진한 테두리, 그 바깥 1텍셀에 옅은 빛. 색은 modulate(직업 색·피격 깜빡임)와 상관없이 그대로.
uniform vec4 line_color : source_color = vec4(1.0, 0.95, 0.75, 1.0);
uniform float body_lift = 1.0;
uniform vec4 glow_color : source_color = vec4(1.0, 0.85, 0.4, 0.35);

// 그림 칸 밖은 0 (TEXTURE 는 함수 인자로 넘길 수 없어 칸 안인지만 따로 잰다)
float inb(vec2 uv) {
	return (uv.x < 0.0 || uv.y < 0.0 || uv.x > 1.0 || uv.y > 1.0) ? 0.0 : 1.0;
}

void fragment() {
	vec4 c = COLOR;
	if (c.a >= 0.2) {
		// 몸: 어두운 옷도 바닥과 구분되게 조금 밝힌다
		c.rgb = c.rgb * (1.0 + 0.5 * body_lift) + vec3(0.1, 0.1, 0.13) * body_lift;
	}
	if (c.a < 0.2) {
		vec2 px = TEXTURE_PIXEL_SIZE;
		float n = 0.0;
		n = max(n, texture(TEXTURE, UV + vec2(px.x, 0.0)).a * inb(UV + vec2(px.x, 0.0)));
		n = max(n, texture(TEXTURE, UV - vec2(px.x, 0.0)).a * inb(UV - vec2(px.x, 0.0)));
		n = max(n, texture(TEXTURE, UV + vec2(0.0, px.y)).a * inb(UV + vec2(0.0, px.y)));
		n = max(n, texture(TEXTURE, UV - vec2(0.0, px.y)).a * inb(UV - vec2(0.0, px.y)));
		n = max(n, texture(TEXTURE, UV + px).a * inb(UV + px));
		n = max(n, texture(TEXTURE, UV - px).a * inb(UV - px));
		n = max(n, texture(TEXTURE, UV + vec2(px.x, -px.y)).a * inb(UV + vec2(px.x, -px.y)));
		n = max(n, texture(TEXTURE, UV + vec2(-px.x, px.y)).a * inb(UV + vec2(-px.x, px.y)));
		if (n > 0.4) {
			c = line_color;
		} else {
			float g = 0.0;
			g = max(g, texture(TEXTURE, UV + vec2(px.x * 2.0, 0.0)).a * inb(UV + vec2(px.x * 2.0, 0.0)));
			g = max(g, texture(TEXTURE, UV - vec2(px.x * 2.0, 0.0)).a * inb(UV - vec2(px.x * 2.0, 0.0)));
			g = max(g, texture(TEXTURE, UV + vec2(0.0, px.y * 2.0)).a * inb(UV + vec2(0.0, px.y * 2.0)));
			g = max(g, texture(TEXTURE, UV - vec2(0.0, px.y * 2.0)).a * inb(UV - vec2(0.0, px.y * 2.0)));
			if (g > 0.4) c = glow_color;
		}
	}
	COLOR = c;
}

shader_type canvas_item;

uniform vec4 rim_color : source_color = vec4(0.75, 0.6, 0.95, 0.95);
uniform vec4 fill_color : source_color = vec4(0.12, 0.05, 0.18, 0.3);
uniform vec2 size = vec2(32.0, 32.0);
uniform float rim_width = 2.0;
uniform float speed : hint_range(0.0, 10.0) = 1.6;
uniform float flash : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	vec2 edge = (1.0 - abs(p)) * size * 0.5;
	float d = min(edge.x, edge.y);
	float angle = atan(p.y, p.x);

	float rim = step(d, rim_width);
	float shine_arc = smoothstep(0.55, 1.0, sin(angle * 2.0 - TIME * speed)) * step(d, rim_width * 2.0);
	vec2 dot_pos = (UV - vec2(0.0)) * size;
	float shine_dot = step(abs(dot_pos.x - rim_width * 2.5), 1.0) * step(abs(dot_pos.y - rim_width * 2.5), 1.0);

	vec4 color = fill_color;
	color = mix(color, rim_color, rim);
	color = mix(color, vec4(1.0, 1.0, 1.0, 0.95), clamp(shine_arc * 0.7 + shine_dot + flash, 0.0, 1.0));
	COLOR = color;
}

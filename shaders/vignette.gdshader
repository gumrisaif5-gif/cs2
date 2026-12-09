shader_type canvas_item;

// Damage / low-health vignette used by the HUD.
// `damage` flashes red when hit, `low_health` pulses when HP is low.

uniform float damage : hint_range(0.0, 1.0) = 0.0;
uniform float low_health : hint_range(0.0, 1.0) = 0.0;
uniform float enabled : hint_range(0.0, 1.0) = 1.0;
uniform vec4 edge_color : source_color = vec4(0.42, 0.01, 0.01, 1.0);
uniform float base_darkness : hint_range(0.0, 1.0) = 0.22;

void fragment() {
	if (enabled < 0.5) {
		COLOR = vec4(0.0);
	} else {
		vec2 centered = UV - vec2(0.5);
		centered.x *= 1.15;
		float d = length(centered) * 1.62;
		float edge = smoothstep(0.42, 1.15, d);
		float pulse = 0.72 + 0.28 * sin(TIME * 4.2);
		float alpha = edge * base_darkness;
		alpha += edge * low_health * 0.48 * pulse;
		alpha += damage * smoothstep(0.06, 0.95, d) * 0.85;
		vec3 col = mix(vec3(0.0), edge_color.rgb, clamp(damage * 1.4 + low_health * 0.65, 0.0, 1.0));
		COLOR = vec4(col, clamp(alpha, 0.0, 0.92));
	}
}

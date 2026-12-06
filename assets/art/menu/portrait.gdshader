shader_type canvas_item;

uniform sampler2D silhouette : filter_linear, repeat_disable;
uniform sampler2D next_pose : source_color, filter_linear, repeat_disable;
uniform sampler2D next_silhouette : filter_linear, repeat_disable;
uniform float transition : hint_range(0.0, 1.0);

void fragment() {
	float current_alpha = texture(silhouette, UV).r;
	float next_alpha = texture(next_silhouette, UV).r;
	float alpha = mix(current_alpha, next_alpha, transition);
	vec3 rgb = mix(COLOR.rgb * current_alpha, texture(next_pose, UV).rgb * next_alpha, transition);
	COLOR = vec4(rgb / max(alpha, 0.0001), alpha);
}

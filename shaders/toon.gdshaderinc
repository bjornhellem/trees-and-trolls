void light() {
	float d = dot(NORMAL, LIGHT);
	DIFFUSE_LIGHT += smoothstep(-0.25, 0.9, d) * ATTENUATION * LIGHT_COLOR / PI;
}

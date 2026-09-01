shader_type sky;
render_mode use_quarter_res_pass, disable_fog;

uniform vec4 sky_top : source_color = vec4(0.28, 0.52, 0.86, 1.0);
uniform vec4 sky_horizon : source_color = vec4(0.72, 0.86, 0.96, 1.0);
uniform vec4 sky_ground : source_color = vec4(0.62, 0.76, 0.88, 1.0);
uniform vec3 sun_dir = vec3(0.28, 0.82, 0.40);
uniform vec4 sun_color : source_color = vec4(1.0, 0.94, 0.78, 1.0);
uniform float sun_energy = 1.0;
uniform vec3 moon_dir = vec3(-0.22, 0.72, -0.42);
uniform float moon_energy = 0.0;
uniform float cloud_time = 0.0;
uniform float cloud_amount : hint_range(0.0, 1.0) = 0.0;
uniform float cloud_opacity : hint_range(0.0, 1.0) = 0.38;
uniform float cloud_scale : hint_range(0.12, 1.2) = 0.34;

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash12(i);
	float b = hash12(i + vec2(1.0, 0.0));
	float c = hash12(i + vec2(0.0, 1.0));
	float d = hash12(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

float fbm(vec2 p) {
	float v = value_noise(p) * 0.58;
	v += value_noise(p * 2.02 + vec2(17.1, 9.4)) * 0.28;
	v += value_noise(p * 3.87 + vec2(5.8, 21.6)) * 0.14;
	return v;
}

vec3 sky_base(vec3 dir) {
	float h = dir.y;
	float to_zenith = smoothstep(-0.28, 0.72, h);
	float atmos = 1.0 - smoothstep(0.0, 0.62, abs(h));
	vec3 col = mix(sky_ground.rgb, sky_top.rgb, to_zenith);
	col = mix(col, sky_horizon.rgb, atmos * 0.62);
	return col;
}

float cloud_coverage(vec3 dir) {
	float up = dir.y;
	float vis = smoothstep(0.035, 0.22, up) * (1.0 - smoothstep(0.78, 0.99, up) * 0.35);
	if (vis <= 0.001) {
		return 0.0;
	}
	vec2 uv = dir.xz / (up * 0.55 + 0.28);
	uv *= cloud_scale;
	uv += vec2(cloud_time * 0.011, cloud_time * 0.0034);
	float n = fbm(uv);
	float n2 = fbm(uv * 0.48 + vec2(23.0, 11.0));
	float shape = smoothstep(0.46, 0.64, n * 0.62 + n2 * 0.38);
	return shape * vis;
}

vec3 add_sun(vec3 col, vec3 dir) {
	vec3 sdir = sun_dir;
	if (dot(sdir, sdir) < 0.0001) {
		return col;
	}
	sdir = normalize(sdir);
	float nd = max(dot(dir, sdir), 0.0);
	float above = smoothstep(-0.04, 0.10, sdir.y);
	float energy = sun_energy * above;
	if (energy <= 0.001) {
		return col;
	}
	vec3 scol = sun_color.rgb;
	col += scol * (pow(nd, 240.0) * 1.55 * energy);
	col += scol * (pow(nd, 16.0) * 0.32 * energy);
	col += mix(scol, sky_horizon.rgb, 0.4) * (pow(nd, 4.0) * 0.10 * energy);
	return col;
}

vec3 add_moon(vec3 col, vec3 dir) {
	if (moon_energy <= 0.001) {
		return col;
	}
	vec3 mdir = moon_dir;
	if (dot(mdir, mdir) < 0.0001) {
		return col;
	}
	mdir = normalize(mdir);
	float nd = max(dot(dir, mdir), 0.0);
	float above = smoothstep(-0.02, 0.08, mdir.y);
	col += vec3(0.78, 0.86, 1.0) * (pow(nd, 280.0) * 0.55 * moon_energy * above);
	col += vec3(0.62, 0.74, 0.96) * (pow(nd, 22.0) * 0.08 * moon_energy * above);
	return col;
}

void sky() {
	if (AT_QUARTER_RES_PASS) {
		float c = 0.0;
		if (cloud_amount > 0.001 && !AT_CUBEMAP_PASS) {
			c = cloud_coverage(EYEDIR) * cloud_amount;
		}
		COLOR = vec3(c);
		ALPHA = c;
	} else {
		vec3 col = sky_base(EYEDIR);
		col = add_sun(col, EYEDIR);
		col = add_moon(col, EYEDIR);
		if (!AT_CUBEMAP_PASS) {
			float c = QUARTER_RES_COLOR.a * cloud_opacity;
			vec3 cloud_col = mix(vec3(0.96, 0.97, 0.99), sky_horizon.rgb, 0.28);
			col = mix(col, mix(col, cloud_col, 0.82), c);
		}
		COLOR = col;
	}
}

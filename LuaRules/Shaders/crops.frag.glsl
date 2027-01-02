#version 420
#extension GL_ARB_uniform_buffer_object : require
#extension GL_ARB_shading_language_420pack: require

// Standing corn: LuaRules/Gadgets/gfx_crops.lua

//__ENGINEUNIFORMBUFFERDEFS__

uniform sampler2D picture;
uniform sampler2DShadow shadowTex;
uniform float shadows;  // 1 if there are any

in vec2 uv;
in vec3 tint;
in vec4 shadowAt;
in float upright;
out vec4 colour;

void main() {
	vec4 c = texture(picture, uv);
	// its edge stays as wide as it was however far off it is, or the crop would thin out with distance
	float edge = (c.a - 0.38) / max(fwidth(c.a), 0.02) + 0.5;
	if (edge < 0.5) discard;
	float sun = 1.0;
	if (shadows > 0.5) sun = texture(shadowTex, vec3(shadowAt.xy, shadowAt.z - 0.0004));
	sun = mix(1.0, sun, shadowDensity.y);
	float open = mix(0.34, 1.0, smoothstep(0.0, 0.85, upright)); // dark among the stalks
	vec3 light = sunAmbientModel.rgb * open + sunDiffuseModel.rgb * sun * open * (0.45 + 0.55 * clamp(sunDir.y, 0.0, 1.0));
	colour = vec4(c.rgb * tint * min(light, vec3(1.35)), 1.0);
	float fog = clamp((fogParams.y - 1.0 / gl_FragCoord.w) * fogParams.w, 0.0, 1.0);
	colour.rgb = mix(fogColor.rgb, colour.rgb, fog);
}

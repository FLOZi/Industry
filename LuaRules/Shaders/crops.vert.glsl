#version 420
#extension GL_ARB_uniform_buffer_object : require
#extension GL_ARB_shading_language_420pack: require

// Standing corn: LuaRules/Gadgets/gfx_crops.lua. A patch of cards (LuaRules/Includes/cropmesh.lua) for every few elmos of each row.

layout (location = 0) in vec4 foot;    // x, z of its card in the patch; and from there to this corner
layout (location = 1) in vec3 tip;     // how high, of the crop's height; u, v
layout (location = 2) in vec2 card;    // 0 stands, 1 is a top; a number of its own
layout (location = 3) in vec4 patchAt; // x, z of its middle in the world; the way the row goes, as a direction
layout (location = 4) in vec4 patchIs; // how wide (less than 0: nothing was sown there) and how long; from where to where along it (-0.5 to 0.5) the folk have worked

//__ENGINEUNIFORMBUFFERDEFS__

uniform sampler2D heightTex;
uniform vec4 crop;      // which row of the picture; how high it stands when ripe; growth 0 to 1; (spare)
uniform vec2 looks;     // what is where they have worked, and what where they have not: 0 nothing, 1 stubble, 2 the crop
uniform float folk[48]; // who is in it, sixteen at most: x, z, and how near they part it (0: nobody). Not vec3s: the engine can't send those as an array

out vec2 uv;
out vec3 tint;
out vec4 shadowAt;
out float upright;      // how high, 0 to 1, for the dark between the stalks

const float CELL = 0.25;
const float CELL_HIGH = 12.0; // elmos: how high a cell of the picture is

float Ground(vec2 xz) {
	vec2 at = clamp(xz, vec2(8.0), mapSize.xy - 8.0); // (half a square in, so that it is right at the corners of them)
	return textureLod(heightTex, mix(0.5 / vec2(textureSize(heightTex, 0)), 1.0 - 0.5 / vec2(textureSize(heightTex, 0)), at / mapSize.xy), 0.0).x;
}

void main() {
	vec2 along = patchAt.zw, across = vec2(along.y, -along.x);
	// each patch is the same one, but turned about in one of four ways, so that it isn't seen to be
	vec2 about = vec2(fract(sin(dot(patchAt.xy, vec2(12.99, 78.23))) * 437.5) < 0.5 ? -1.0 : 1.0, fract(sin(dot(patchAt.xy, vec2(39.35, 11.14))) * 437.5) < 0.5 ? -1.0 : 1.0);
	vec2 at = foot.xy * about, reach = foot.zw * about;
	vec2 base = patchAt.xy + across * at.x * abs(patchIs.x) + along * at.y * patchIs.y;
	float chance = fract(card.y + dot(base, vec2(0.0731, 0.0397)));
	bool worked = at.y >= patchIs.z && at.y < patchIs.w;
	float look = patchIs.x < 0.0 ? 1.0 : worked ? looks.x : looks.y;
	float grown = clamp(crop.z + (chance - 0.5) * 0.12 * step(0.02, crop.z) * step(crop.z, 0.97), 0.0, 1.0); // not all at once

	// which picture, and how high of a cell
	float column = 0.0, line = crop.x, high = 0.0;
	tint = vec3(1.0);
	float ripe = smoothstep(0.62, 0.98, grown);
	if (look > 1.5) {
		if (grown < 0.5) { high = mix(0.05, 1.05, smoothstep(0.0, 0.5, grown)); tint = mix(vec3(0.95, 1.12, 0.8), vec3(1.0), smoothstep(0.0, 0.4, grown)); }
		else if (grown < 0.84) { column = 1.0; high = mix(0.78, 1.0, smoothstep(0.5, 0.62, grown)); tint = mix(vec3(1.0), vec3(1.45, 1.18, 0.95), ripe); }
		else { column = 2.0; high = 1.0; tint = mix(vec3(0.84, 0.98, 0.78), vec3(1.0), smoothstep(0.84, 0.99, grown)); }
		if (card.x > 0.5) {
			if (column < 0.5) high = 0.0; // (no ears yet)
			column = crop.x * 2.0 + max(column - 1.0, 0.0); line = 2.0;
		}
	} else if (look > 0.5 && card.x < 0.5) { column = 3.0; high = 1.0; }
	high *= 0.93 + 0.14 * chance;
	if (card.x > 0.5 && look < 1.5) high = 0.0;

	// stubble and young corn stand in the lines they were drilled in; then it closes up
	float lines = card.x > 0.5 ? 0.0 : look > 1.5 ? 1.0 - smoothstep(0.12, 0.42, grown) : 1.0;
	float line8 = (floor(at.x * 8.0) + 0.5) / 8.0;
	at.x = mix(at.x, line8, lines);
	reach = mix(reach, vec2(reach.x * 0.06, (tip.y - 0.5) * 12.0), lines);
	// no card hangs far over the side of its patch, which may be the edge of the field
	vec2 size = vec2(abs(patchIs.x), patchIs.y), limit = 0.5 * size + (card.x > 0.5 ? 4.0 : 2.5);
	vec2 place = clamp(at * size + reach, -limit, limit);
	vec2 corner = patchAt.xy + (across * place.x + along * place.y);
	float up = tip.x * high * CELL_HIGH;
	if (card.x > 0.5) up *= crop.y / CELL_HIGH;

	// the wind: gusts that run over the field, and a tremble
	float blow = clamp(windInfo.w / 12.0, 0.25, 1.6);
	vec2 downwind = normalize(windInfo.xz + vec2(0.001));
	float t = timeInfo.z;
	float gust = sin(dot(base, downwind) * 0.035 - t * 1.5) * 0.6 + sin(dot(base, vec2(0.021, -0.016)) - t * 0.9) * 0.4;
	float bend = look > 1.5 ? tip.x * tip.x * high : 0.0;
	corner += downwind * bend * blow * (0.55 + 0.75 * gust + 0.14 * sin(t * 5.3 + chance * 40.0));
	// those who walk in it part it
	for (int i = 0; i < 16; i++) {
		vec2 away = base - vec2(folk[i * 3], folk[i * 3 + 1]); float near = folk[i * 3 + 2], far = length(away);
		if (far < near) { float push = 1.0 - far / near; corner += away / max(far, 0.1) * push * 3.2 * bend; up *= 1.0 - 0.38 * push * bend; }
	}

	float ground = Ground(base);
	vec4 world = vec4(corner.x, ground + up - 0.15 + step(0.5, card.x) * 0.15, corner.y, 1.0);
	uv = (vec2(column, line) + vec2(mix(0.004, 0.996, tip.y), 1.0 - mix(0.006, 0.996, tip.z))) * CELL;
	upright = card.x > 0.5 ? 1.0 : tip.x * 12.0 / crop.y;
	if (column > 2.5) upright = 0.45 + 2.2 * tip.x;                       // (light gets to what is short)
	else if (column < 0.5) upright = mix(0.75, 0.3, high) + tip.x * 1.3;
	tint *= 0.92 + 0.16 * chance + 0.07 * gust * bend;                    // (it pales where the wind lays it over)
	shadowAt = shadowView * vec4(world.x, world.y, world.z, 1.0);
	shadowAt.xy += 0.5;
	gl_Position = cameraViewProj * world;
	if (high <= 0.0) gl_Position = vec4(2.0, 2.0, 2.0, 1.0); // not there
}

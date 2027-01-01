// The passage to a copy of a hunt and back. From the player outwards, a square grows from the middle of each tile and
// shows the scene as a blueprint: blue, with everything outlined. Once all is covered the squares shrink again, the
// farthest first.
uniform float u_Time;
uniform vec2 u_MapCenterCoord; // the player
uniform vec2 u_MapTiles; // tiles drawn across and down
uniform sampler2D u_Tex0;
varying vec2 v_TexCoord;

// seconds; the passage lasts what instance.lua says
const float PER_TILE = 0.085; // between a tile and the next one
const float GROW = 0.26; // of one square
const float BACK = 1.40; // when the farthest one starts to shrink
const float FARTHEST = 10.0; // tiles from the player to the corner of the view
const float PIXEL = 1.0 / 32.0; // of a tile

float noise(vec2 at)
{
    return fract(sin(dot(at, vec2(12.9898, 78.233))) * 43758.5453);
}

float light(vec2 at)
{
    return dot(texture2D(u_Tex0, at).rgb, vec3(0.299, 0.587, 0.114));
}

void main()
{
    vec4 scene = texture2D(u_Tex0, v_TexCoord);
    vec2 place = v_TexCoord * u_MapTiles;
    vec2 tile = floor(place);
    vec2 inside = abs(place - tile - 0.5) * 2.0; // 0 in the middle of the tile, 1 at its sides
    float side = max(inside.x, inside.y);

    // not a perfect circle: each tile is a little early or late
    float away = length(tile + 0.5 - u_MapCenterCoord * u_MapTiles) + noise(tile) * 1.5 - 0.5;
    away = clamp(away, 0.0, FARTHEST);
    float come = (u_Time - away * PER_TILE) / GROW;
    float leave = (u_Time - BACK - (FARTHEST - away) * PER_TILE) / GROW;
    float size = smoothstep(0.0, 1.0, come) * (1.0 - smoothstep(0.0, 1.0, leave));

    // the blueprint
    vec2 texel = PIXEL / u_MapTiles;
    float here = dot(scene.rgb, vec3(0.299, 0.587, 0.114));
    float left = light(v_TexCoord - vec2(texel.x, 0.0));
    float right = light(v_TexCoord + vec2(texel.x, 0.0));
    float down = light(v_TexCoord - vec2(0.0, texel.y));
    float up = light(v_TexCoord + vec2(0.0, texel.y));
    float edge = length(vec2(right - left, up - down));
    vec3 plan = mix(vec3(0.06, 0.19, 0.38), vec3(0.24, 0.55, 0.86), clamp(here * 1.2, 0.0, 1.0));
    plan = mix(plan, vec3(0.70, 0.96, 1.0), smoothstep(0.04, 0.42, edge) * 0.92);

    // lines of the grid: bright where the wave passes, faint while the tile is covered
    float wave = smoothstep(-0.9, 0.0, come) * (1.0 - smoothstep(0.9, 2.2, come));
    wave = max(wave, smoothstep(-0.4, 0.3, leave) * (1.0 - smoothstep(0.9, 1.7, leave)));
    float grid = step(1.0 - 2.0 * PIXEL, side);
    float rim = step(size - 4.0 * PIXEL, side) * step(0.02, size) * (1.0 - step(0.999, size));

    float covered = step(side, size) * step(0.001, size);
    vec3 color = mix(scene.rgb, plan, covered);
    color = mix(color, vec3(0.62, 0.93, 1.0), covered * rim * 0.85);
    color = mix(color, vec3(0.45, 0.80, 1.0), grid * max(wave * 0.75, covered * 0.16));
    color += vec3(0.05, 0.16, 0.26) * covered * wave;
    gl_FragColor = vec4(color, scene.a);
}

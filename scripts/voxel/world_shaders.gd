extends RefCounted
## Shaders do terreno: iluminação por vértice (céu / tocha / sombra), cor de bioma e água.
## Cor do vértice: R = luz do céu, G = luz de bloco, B = sombra de face x oclusão, A = bioma/16 (ou opacidade).

# Limite de 1 texel por célula. Níveis menores misturariam materiais vizinhos.
const SAMPLE_CODE := """
uniform sampler2D atlas : source_color, filter_nearest_mipmap, repeat_disable;

uniform vec3 haze_color = vec3(0.63, 0.79, 0.95);

vec3 aerial(vec3 col, float dist) {
    float transmission = exp(-max(dist - 36.0, 0.0) * 0.0018);
    return mix(haze_color, col, transmission);
}

float tile_lod(vec2 pixel_uv) {
    vec2 dx = dFdx(pixel_uv);
    vec2 dy = dFdy(pixel_uv);
    float footprint = max(dot(dx, dx), dot(dy, dy));
    return clamp(0.5 * log2(max(1.0, footprint)) - 0.20, 0.0, 5.0);
}
"""

const BIOME_CODE := """
vec3 biome_tint(int id) {
    if (id == 1) { return vec3(0.80, 0.95, 0.72); }
    if (id == 2) { return vec3(0.62, 0.84, 0.55); }
    if (id == 3) { return vec3(1.35, 1.05, 0.62); }
    if (id == 4) { return vec3(0.85, 0.98, 0.85); }
    if (id == 5) { return vec3(0.78, 0.96, 1.00); }
    if (id == 6) { return vec3(1.26, 1.02, 0.74); }
    if (id == 9) { return vec3(1.06, 1.12, 0.86); }
    if (id == 10) { return vec3(0.58, 0.79, 0.78); }
    if (id == 11) { return vec3(1.15, 0.93, 0.74); }
    if (id == 12) { return vec3(0.91, 0.96, 1.05); }
    return vec3(1.0);
}

"""

const Atlas = preload("res://scripts/voxel/texture_atlas.gd")
const OPAQUE_HEADER := "shader_type spatial;\nrender_mode unshaded, cull_back;\n" + SAMPLE_CODE + BIOME_CODE
const LEAF_CODE := """
uniform bool transparent_leaves = false;

bool leaf_tile(int tile) {
    return tile == %d || tile == %d || tile == %d || tile == %d || tile == %d;
}

// Grupos de 2 x 2 texels presos à face. Fechar o recorte antes do relevo
// simplificado evita cintilação e mantém a silhueta das copas distantes.
float leaf_pattern(vec2 local_uv) {
    vec2 p = floor(local_uv * 16.0);
    return fract(dot(p, vec2(0.347, 0.573)) + 0.119 * p.x * p.y);
}
"""
const LEAF_TILES := [Atlas.LEAVES, Atlas.LEAVES_PINE, Atlas.MAPLE_AMBER, Atlas.MAPLE_SCARLET, Atlas.CHERRY_LEAVES]
const OPAQUE_CODE := OPAQUE_HEADER + (LEAF_CODE % LEAF_TILES) + """
uniform vec4 portable = vec4(0.0);
uniform float daylight = 1.0;
uniform float ambient_min = 0.22;
uniform int visual_style = 1;
uniform vec3 sky_tint = vec3(1.0, 1.0, 1.0);

void fragment() {
    vec4 tex = textureLod(atlas, UV, tile_lod(UV * vec2(textureSize(atlas, 0))));
    if (tex.a < 0.5) {
        discard;
    }
    float distance_to_eye = length(VERTEX);
    if (transparent_leaves && distance_to_eye < 28.0) {
        vec2 tiles = UV * vec2(16.0, 32.0);
        int tile = int(tiles.y) * 16 + int(tiles.x);
        if (leaf_tile(tile)) {
            float weight = 1.0 - smoothstep(12.0, 28.0, distance_to_eye);
            float pattern = leaf_pattern(fract(tiles));
            if (pattern < 0.19 * weight) {
                discard;
            }
            tex.rgb *= mix(vec3(1.0), vec3(1.10, 1.08, 0.98), weight * step(0.80, pattern));
        }
    }
    int tid = int(COLOR.a * 16.0 + 0.5);
    vec3 sky = vec3(COLOR.r * daylight) * sky_tint;
    float lamp = COLOR.g;
    if (portable.w > 0.0) {
        vec3 torch_offset = (INV_VIEW_MATRIX * vec4(VERTEX,1.0)).xyz - portable.xyz;
        lamp = max(lamp, 1.0 - length(torch_offset)*0.1);
    }
    vec3 blk = vec3(lamp) * vec3(1.0, 0.80, 0.55);
    vec3 lit = max(max(sky, blk), vec3(ambient_min));
    vec3 col = tex.rgb * biome_tint(tid) * lit * mix(0.20, 1.0, COLOR.b);
    if (visual_style == 0) {
        col = tex.rgb * mix(vec3(0.42),vec3(1.0),clamp(COLOR.r * daylight + lamp,0.0,1.0));
    } else if (visual_style == 2) {
        vec3 warm = vec3(1.08,1.02,0.92);
        vec3 cool = vec3(0.84,0.93,1.10);
        col = pow(max(col,vec3(0.0)),vec3(0.91)) * mix(cool,warm,clamp(COLOR.r * daylight,0.0,1.0));
    }
    ALBEDO = aerial(col, distance_to_eye);
}
"""

const TRANS_HEADER := "shader_type spatial;\nrender_mode unshaded, blend_mix, depth_draw_never, cull_disabled;\n"
const TRANS_CODE := TRANS_HEADER + SAMPLE_CODE + """
uniform bool animate_water = true;
uniform vec4 portable = vec4(0.0);
uniform float daylight = 1.0;
uniform float ambient_min = 0.22;
uniform int visual_style = 1;
uniform vec3 sky_tint = vec3(1.0, 1.0, 1.0);

void fragment() {
    vec4 tex = textureLod(atlas, UV, tile_lod(UV * vec2(512.0,1024.0)));
    vec3 sky = vec3(COLOR.r * daylight) * sky_tint;
    float lamp = COLOR.g;
    if (portable.w > 0.0) {
        vec3 torch_offset = (INV_VIEW_MATRIX * vec4(VERTEX,1.0)).xyz - portable.xyz;
        lamp = max(lamp, 1.0 - length(torch_offset)*0.1);
    }
    vec3 blk = vec3(lamp) * vec3(1.0, 0.80, 0.55);
    vec3 lit = max(max(sky, blk), vec3(ambient_min));
    vec3 col = tex.rgb * lit * mix(0.20, 1.0, COLOR.b);
    if (animate_water && visual_style > 0 && COLOR.a < 0.7) {
        vec3 wp = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
        float w = 0.5 + 0.5 * sin(TIME * 1.6 + wp.x * 1.7 + wp.z * 1.3);
        col *= 0.88 + 0.22 * w;
    }
    if (visual_style == 0) {
        col = tex.rgb * mix(vec3(0.42),vec3(1.0),clamp(COLOR.r * daylight + lamp,0.0,1.0));
    } else if (visual_style == 2) {
        vec3 warm = vec3(1.08,1.02,0.92);
        vec3 cool = vec3(0.84,0.93,1.10);
        col = pow(max(col,vec3(0.0)),vec3(0.91)) * mix(cool,warm,clamp(COLOR.r * daylight,0.0,1.0));
    }
    ALBEDO = aerial(col, length(VERTEX));
    ALPHA = tex.a * COLOR.a;
}
"""


static func make_material(transparent: bool, atlas: Texture2D) -> ShaderMaterial:
    var sh := Shader.new()
    sh.code = TRANS_CODE if transparent else OPAQUE_CODE
    var m := ShaderMaterial.new()
    m.shader = sh
    m.set_shader_parameter("atlas", atlas)
    return m

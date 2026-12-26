extends RefCounted
## Shaders do terreno: iluminação por vértice (céu / tocha / sombra), cor de bioma e água.
## Cor do vértice: R = luz do céu, G = luz de bloco, B = sombra de face x oclusão, A = bioma/16 (ou opacidade).

# Limite de 1 texel por célula. Níveis menores misturariam materiais vizinhos.
const SAMPLE_CODE := """
uniform sampler2D atlas : source_color, filter_nearest_mipmap, repeat_disable;

uniform bool living_world = false;
uniform vec3 living_sun = vec3(0.61,0.37,-0.70);
uniform vec3 haze_color = vec3(0.63, 0.79, 0.95);

vec3 aerial(vec3 col, float dist) {
    float transmission = exp(-max(dist - 36.0, 0.0) * 0.0018);
    return mix(haze_color, col, transmission);
}

// As cores do material web são sRGB. O Forward+ entrega a textura em linear.
vec3 display_color(vec3 value) {
    return OUTPUT_IS_SRGB ? value : sqrt(max(value,vec3(0.0)));
}

vec3 scene_color(vec3 value) {
    return OUTPUT_IS_SRGB ? value : value*value;
}

float hash2(vec2 v) {
    vec3 p = fract(v.xyx*vec3(.1031,.11369,.13787));
    p += dot(p,p.yzx+19.19);
    return fract((p.x+p.y)*p.z);
}

vec3 living_air(vec3 color, vec3 ray, float depth, float day) {
    float dist = max(.01,length(ray));
    float warm = pow(max(0.,dot(ray/dist,living_sun)),5.)*day;
    vec3 haze = mix(haze_color,vec3(1.,.87,.70),warm*.68);
    haze = mix(haze,vec3(.076,.075,.115),depth);
    // Voar acima de Y 256 continua permitindo enxergar o chão.
    float range_fog = length(vec3(ray.x,clamp(ray.y,-96.,96.),ray.z));
    float fog = mix(smoothstep(48.,248.,range_fog),smoothstep(10.,83.,dist),depth);
    return scene_color(mix(color,haze,fog));
}

float tile_lod(vec2 pixel_uv) {
    vec2 dx = dFdx(pixel_uv);
    vec2 dy = dFdy(pixel_uv);
    float footprint = max(dot(dx, dx), dot(dy, dy));
    float cell_px = float(textureSize(atlas, 0).x) / 16.0;
    return clamp(0.5 * log2(max(1.0, footprint)) - 0.20, 0.0, log2(cell_px));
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
uniform bool demo_fill = false;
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
            float pattern = living_world ? hash2(floor(fract(tiles)*16.)) : leaf_pattern(fract(tiles));
            if (pattern < (living_world ? .095 : .19) * weight) {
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
    if (living_world && visual_style > 0) {
        vec3 ray = mat3(INV_VIEW_MATRIX)*VERTEX;
        vec3 wp = CAMERA_POSITION_WORLD+ray;
        float depth = 1.-smoothstep(38.,60.,CAMERA_POSITION_WORLD.y);
        vec2 tiles = floor(UV*vec2(16.,32.));
        int tile = int(tiles.y)*16+int(tiles.x);
        vec3 base = display_color(tex.rgb);
        if (leaf_tile(tile) || tile == 0) {
            float variation = sin(wp.x*.36+wp.z*.23)*.05+cos(wp.z*.4-wp.x*.29)*.04;
            base *= vec3(1.08+variation,1.08+variation,.91);
            if (tile == 185) {
                base = mix(base,vec3(1.,.68,.79),.19)+vec3(.13,.07,.095)+variation*.55;
            }
        }
        float day = clamp((daylight-.14)/.86,0.,1.);
        // A luz de apresentação fica isolada das fontes físicas e da simulação.
        vec3 light = mix(vec3(.27,.36,.58),vec3(1.09,1.025,.96),day)*COLOR.r;
        float fill = demo_fill ? (1.-smoothstep(1.,14.,distance_to_eye))*(.36+.64*max(depth,1.-day)) : 0.;
        light = max(light,vec3(.12,.13,.18)+vec3(.076,.09,.11)*depth+vec3(.89,.66,.41)*fill);
        float glow = 1.-smoothstep(0.,55.,100.*(1.-lamp)*(1.-lamp));
        light += vec3(1.,.54,.19)*glow*mix(.96,.41,day*(1.-depth));
        col = pow(max(vec3(0.),base*light*mix(.36,1.,COLOR.b)),vec3(.93));
        if (tile == 28) { col = max(col,base); }
        if ((tile >= 10 && tile <= 14) || tile == 41 || tile == 42) {
            float peak = max(max(base.r,base.g),base.b);
            float facet = max(smoothstep(.59,.89,peak),smoothstep(.115,.32,peak-min(base.r,min(base.g,base.b))));
            col = max(col,base*(.18+.41*facet));
        } else if (tile >= 43 && tile <= 47) {
            float cap = (tile == 47 || tile == 44) ? smoothstep(.46,.80,base.g) : 0.;
            col = max(col,base*(.36+.56*cap));
        }
        ALBEDO = living_air(col,ray,depth,day);
    } else {
        ALBEDO = aerial(col, distance_to_eye);
    }
}
"""

const TRANS_HEADER := "shader_type spatial;\nrender_mode unshaded, blend_mix, depth_draw_never, cull_disabled;\n"
# A superfície simplificada e o chunk pronto usam a mesma paleta, fase
# de onda e cintilação. O horizonte não lê texturas da própria tela.
const LAKE_LIGHT := """
uniform bool animate_water = true;

vec3 lake_surface(vec3 wp, vec3 direction, vec2 px, float t, float day, float fresnel, out float ripple) {
    ripple = sin(px.x*1.26+t*1.2+sin(px.y*.9))*sin(px.y*3.3-t*.87);
    float waves = hash2(floor(vec2(px.x*1.6,px.y*4.)+ripple*.32));
    float flash = pow(max(0.,dot(reflect(direction,vec3(0.,1.,0.)),living_sun)),18.);
    vec3 col = mix(vec3(.04,.72,.69),vec3(.06,.41,.69),.5+.34*sin(wp.z*.11+wp.x*.04)+.14*cos(wp.x*.14-wp.z*.09));
    col = mix(col,haze_color,.09+.45*fresnel)+ripple*.024+waves*.023;
    col += vec3(1.,.97,.85)*smoothstep(.92-.23*flash,1.,waves)*smoothstep(.32,.89,ripple)*(.39+flash);
    return col*mix(vec3(.18,.29,.47),vec3(1.),day);
}

vec3 reflected_sky(float altitude, float day) {
    return mix(haze_color,vec3(.24,.55,.90)*mix(.15,1.,day),smoothstep(.0,.75,altitude));
}
"""

const REFLECT_CODE := """
#ifdef WATER_REFLECTIONS
uniform sampler2D water_screen : hint_screen_texture, filter_linear, repeat_disable;
uniform sampler2D water_depth : hint_depth_texture, filter_nearest, repeat_disable;

// Ambos os motores usam Z invertido. O limite distante em NDC é -1 no
// WebGL/OpenGL e 0 no Vulkan. Só refletimos a cena opaca já desenhada.
vec3 water_trace(vec3 start, vec3 rd, mat4 proj, mat4 inv_proj, vec3 sky_color, float far_limit) {
    float last = 0.0;
    float limit = 0.22;
    float stride = 0.22;
    bool crossing = false;
    vec2 point = vec2(0.);
    float behind = 0.;
    int refine = 0;
    for (int i=0; i<23; i++) {
        float step_at = crossing ? (last + limit)*.5 : limit;
        vec3 pos = start+rd*step_at;
        if (pos.z>-.08) break;
        vec4 clip = proj * vec4(pos,1.);
        vec2 st = clip.xy/clip.w*.5+.5;
        if (min(st.x,st.y)<=.001 || max(st.x,st.y)>=.999) break;
        float d = textureLod(water_depth,st,0.).r;
        float ndc = mix(far_limit,1.,d);
        float view_z = inv_proj[3].z/(inv_proj[2].w*ndc+inv_proj[3].w);
        float gap = view_z-pos.z;
        if (d>.000001 && gap>0.) {
            crossing = true;
            limit = step_at;
            point = st;
            behind = gap;
        } else {
            last = step_at;
            if (!crossing) {
                stride *= 1.27;
                limit += stride;
            }
        }
        if (crossing && ++refine>=5) {
            float edge = min(min(point.x,1.-point.x),min(point.y,1.-point.y));
            float weight = smoothstep(.0,.065,edge)*(1.-smoothstep(.28,1.1+.04*limit,behind));
            weight *= 1.-smoothstep(40.,72.,limit);
            return mix(sky_color,display_color(textureLod(water_screen,point,0.).rgb),weight);
        }
    }
    return sky_color;
}
#endif
"""

const TRANS_CODE := TRANS_HEADER + SAMPLE_CODE + LAKE_LIGHT + REFLECT_CODE + """
uniform vec4 portable = vec4(0.0);
uniform float daylight = 1.0;
uniform float ambient_min = 0.22;
uniform int visual_style = 1;
uniform vec3 sky_tint = vec3(1.0, 1.0, 1.0);

void fragment() {
    // U negativo identifica um retângulo de água. Calcular as derivadas
    // antes de repetir o tile para não criar emendas nos mipmaps.
    vec2 size_px = vec2(textureSize(atlas,0));
    float cell = size_px.x / 16.0;
    vec2 face_uv = vec2(-UV.x-1.0,UV.y);
    vec2 pixels = UV.x < 0.0 ? face_uv * (cell - 1.0) : UV * size_px;
    vec2 sample_uv = UV.x < 0.0 ? (vec2(11.0,1.0)*cell + vec2(0.5) + fract(face_uv)*(cell-1.0)) / size_px : UV;
    vec4 tex = textureLod(atlas, sample_uv, tile_lod(pixels));
    vec3 sky = vec3(COLOR.r * daylight) * sky_tint;
    float lamp = COLOR.g;
    if (portable.w > 0.0) {
        vec3 torch_offset = (INV_VIEW_MATRIX * vec4(VERTEX,1.0)).xyz - portable.xyz;
        lamp = max(lamp, 1.0 - length(torch_offset)*0.1);
    }
    vec3 blk = vec3(lamp) * vec3(1.0, 0.80, 0.55);
    vec3 lit = max(max(sky, blk), vec3(ambient_min));
    vec3 col = tex.rgb * lit * mix(0.20, 1.0, COLOR.b);
    if (!living_world && animate_water && visual_style > 0 && COLOR.a < 0.7) {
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
    if (living_world && visual_style > 0 && COLOR.a < .7) {
        vec3 ray = mat3(INV_VIEW_MATRIX)*VERTEX;
        vec3 direction = normalize(ray);
        vec3 wp = CAMERA_POSITION_WORLD+ray;
        float t = animate_water ? TIME : 0.;
        vec2 px = floor(wp.xz*12.)/12.;
        float ripple;
        float fresnel = pow(1.-abs(direction.y),3.);
        float day = clamp((daylight-.14)/.86,0.,1.);
        col = lake_surface(wp,direction,px,t,day,fresnel,ripple);
#ifdef WATER_REFLECTIONS
        vec3 face = cross(dFdx(wp),dFdy(wp));
        if (direction.y<-.001 && abs(face.y)>abs(face.x)+abs(face.z)) {
            // As ondas são discretas de perto e somem com a distância.
            float dist = length(ray);
            float swell = (1.-smoothstep(10.,75.,dist))*.015;
            vec3 normal = normalize(vec3(swell*ripple,1.,swell*sin(px.x*2.+t*.95+px.y*.89)));
            vec3 mirror = reflect(direction,normal);
            vec3 horizon = reflected_sky(mirror.y,day);
            vec3 reflected = horizon;
            if (dist<100. && mirror.y>.001) {
                vec3 reflected_view = mat3(VIEW_MATRIX)*mirror;
                vec3 hit = water_trace(VERTEX,reflected_view,PROJECTION_MATRIX,INV_PROJECTION_MATRIX,horizon,CLIP_SPACE_FAR);
                reflected = mix(hit,horizon,smoothstep(68.,100.,dist));
            }
            float glow = pow(max(0.,dot(mirror,living_sun)),220.)*day;
            float amount = (.16+.66*fresnel)*smoothstep(.05,.55,COLOR.r);
            col = mix(col,reflected,amount)+vec3(1.,.84,.58)*glow*.65;
        }
#endif
        ALBEDO = living_air(col,ray,0.,day);
        ALPHA = .78+.14*fresnel;
    }
}
"""


static func water_shader(reflections: bool) -> String:
    return "#define WATER_REFLECTIONS\n" + TRANS_CODE if reflections else TRANS_CODE


static func make_material(transparent: bool, atlas: Texture2D) -> ShaderMaterial:
    var sh := Shader.new()
    sh.code = TRANS_CODE if transparent else OPAQUE_CODE
    var m := ShaderMaterial.new()
    m.shader = sh
    m.set_shader_parameter("atlas", atlas)
    return m

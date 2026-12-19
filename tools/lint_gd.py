#!/usr/bin/env python3
"""Verificador estático (aproximado) dos scripts GDScript do projeto.
NÃO substitui o parser da Godot: procura classes de erro comuns sem precisar do motor:
  - tabulações / indentação inconsistente, delimitadores desbalanceados
  - caminhos preload()/cenas inexistentes
  - acesso a constantes/funções estáticas inexistentes em scripts importados (Const.X)
  - métodos/variáveis inexistentes nos autoloads (Settings., SaveManager., Game., Sfx.)
  - chamadas a funções do mesmo arquivo com número de argumentos incorreto
  - `:=` com valor de tipo Variant (erro de inferência na Godot)
  - identificadores minúsculos não declarados (erros de digitação)
Uso: python3 tools/lint_gd.py"""
import os, re, sys
from functools import lru_cache

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
KEYWORDS = set("""if elif else for while match break continue pass return class class_name extends is as in not and or
var const func static enum signal await assert breakpoint preload self super true false null PI TAU INF NAN void
when yield""".split())
BUILTIN_FUNCS = set("""angle_difference abs absf absi acos asin atan atan2 bezier_derivative bezier_interpolate bytes_to_var ceil ceilf ceili clamp
clampf clampi cos cosh cubic_interpolate db_to_linear deg_to_rad ease error_string exp floor floorf floori fmod fposmod hash
instance_from_id inverse_lerp is_equal_approx is_finite is_inf is_instance_id_valid is_instance_valid is_nan is_same
is_zero_approx lerp lerp_angle lerpf linear_to_db log max maxf maxi min minf mini move_toward nearest_po2 pingpong posmod pow
print print_rich printerr prints push_error push_warning rad_to_deg randf randf_range randfn randi randi_range randomize remap
round roundf roundi seed sign signf signi sin sinh smoothstep snapped snappedf snappedi sqrt step_decimals str str_to_var tan
tanh to_string typeof var_to_str weakref wrap wrapf wrapi range len load int float bool""".split())
# membros herdados (Node, Node3D, Control, CharacterBody3D, Object...) usados sem prefixo
INHERITED = set("""tr is_node_ready get_node_or_null top_level multiplayer get set custom_aabb global_rotation get_path
new call canceled confirmed transient exclusive dialog_hide_on_ok draw_colored_polygon draw_polyline
visibility_changed has_meta has_method rpc_id set_notify_transform to_local to_global get_ok_button get_cancel_button
set_physics_process get_instance_id global_basis is_queued_for_deletion add_theme_stylebox_override set_anchors_and_offsets_preset get_global_mouse_position draw_style_box
name position rotation scale visible global_position global_transform transform basis size theme
mouse_filter custom_minimum_size modulate texture velocity add_child remove_child queue_free get_tree get_viewport get_parent
get_child get_children get_child_count connect disconnect emit_signal is_inside_tree set_process get_window get_script
call_deferred set_anchors_preset anchor_left anchor_right anchor_top anchor_bottom offset_left offset_right offset_top
offset_bottom size_flags_horizontal size_flags_vertical focus_mode tooltip_text queue_redraw draw_rect draw_line
get_local_mouse_position accept_event grab_focus process_mode rotate_y look_at position_x layer visible_changed
horizontal_alignment vertical_alignment autowrap_mode text pressed toggled gui_input input_event is_visible_in_tree
set_input_as_handled create_tween show hide mesh material_override cast_shadow min_value max_value step value
columns button_pressed selected editable placeholder_text max_length title dialog_text ok_button_text cancel_button_text
popup_centered register_text_enter select_all stretch_mode expand_mode texture_filter color fov near far current
auto_accept_quit paused mouse_mode bus_count get_name owner set_deferred modulate_a rotation_degrees
horizontal_scroll_mode show_percentage disabled flat alignment anchors_preset z_index clip_contents""".split())
AUTOLOAD_FILES = {
    "Settings": "scripts/core/settings_manager.gd", "SaveManager": "scripts/core/save_manager.gd",
    "Game": "scripts/core/game_manager.gd", "Sfx": "scripts/audio/audio_manager.gd",
}
OBJECT_METHODS = set("get_instance_id call_deferred connect emit_signal get_tree is_connected get set call has_method queue_free get_window get_viewport add_child".split())
VARIANT_FUNCS = ("max", "min", "clamp", "abs", "lerp", "sign", "snapped", "wrap", "pingpong", "remap")

errors, warnings = [], []
def err(f, ln, msg): errors.append("%s:%d: %s" % (f, ln, msg))
def warn(f, ln, msg): warnings.append("%s:%d: %s" % (f, ln, msg))


def strip_code(src):
    out, i, n = [], 0, len(src)
    while i < n:
        c = src[i]
        if src.startswith('"""', i):
            j = src.find('"""', i + 3); j = n if j < 0 else j + 3
            out.append('""' + "\n" * src[i:j].count("\n")); i = j; continue
        if c == "#":
            j = src.find("\n", i); i = n if j < 0 else j; continue
        if c in "\"'":
            q, j = c, i + 1
            while j < n and src[j] != q:
                if src[j] == "\\": j += 1
                j += 1
            out.append('""'); i = j + 1; continue
        out.append(c); i += 1
    return "".join(out)


def signatures(src, pattern):
    """Respeita vírgulas em Dictionary[K,V] e parênteses em valores padrão."""
    for match in re.finditer(pattern, src, re.M):
        args = call_args(src, match.end() - 1)
        if args is not None:
            yield match, split_args(args)


@lru_cache(maxsize=None)
def top_level_decls(path):
    """Declarações do script e das bases, da ancestral à mais específica."""
    d = {"const": set(), "static": set(), "var": set(), "func": {}, "signal": set()}
    seen, sources = set(), []
    while path not in seen and os.path.isfile(path):
        seen.add(path)
        with open(path, encoding="utf-8") as stream:
            raw = stream.read()
        sources.append(raw)
        parent = re.search(r'^extends\s+"res://([^"]+)"', raw, re.M)
        if not parent:
            break
        path = os.path.normpath(os.path.join(ROOT, parent.group(1)))
    src = strip_code("\n".join(reversed(sources)))
    for m in re.finditer(r"^(?:enum|class)\s+(\w+)", src, re.M): d["const"].add(m.group(1))
    for m in re.finditer(r"^const\s+(\w+)", src, re.M): d["const"].add(m.group(1))
    for m in re.finditer(r"^static\s+var\s+(\w+)", src, re.M): d["static"].add(m.group(1))
    for m in re.finditer(r"^var\s+(\w+)", src, re.M): d["var"].add(m.group(1))
    for m in re.finditer(r"^signal\s+(\w+)", src, re.M): d["signal"].add(m.group(1))
    for m, params in signatures(src, r"^(?:@abstract\s+)?(static\s+)?func\s+(\w+)\s*\("):
        req = sum(1 for p in params if "=" not in p)
        d["func"][m.group(2)] = (req, len(params), bool(m.group(1)))
        if m.group(1): d["static"].add(m.group(2))
    for m in re.finditer(r"^enum\s+\w*\s*\{([^}]*)\}", src, re.M):
        for v in re.findall(r"(\w+)", m.group(1)): d["const"].add(v)
    return d


def balanced(src, f):
    stack, line = [], 1
    pairs = {")": "(", "]": "[", "}": "{"}
    for c in src:
        if c == "\n": line += 1
        elif c in "([{": stack.append((c, line))
        elif c in ")]}":
            if not stack or stack[-1][0] != pairs[c]:
                err(f, line, "delimitador '%s' sem par" % c); return
            stack.pop()
    if stack: err(f, stack[-1][1], "delimitador '%s' não fechado" % stack[-1][0])


def split_args(s):
    depth, cur, args = 0, "", []
    for c in s:
        if c in "([{": depth += 1
        elif c in ")]}": depth -= 1
        if c == "," and depth == 0: args.append(cur); cur = ""
        else: cur += c
    if cur.strip(): args.append(cur)
    return args


def call_args(src, pos):
    """texto dentro dos parênteses que começam em src[pos]=='('"""
    depth, i = 0, pos
    while i < len(src):
        if src[i] in "([{": depth += 1
        elif src[i] in ")]}":
            depth -= 1
            if depth == 0: return src[pos + 1:i]
        i += 1
    return None


def depth_after(line, depth):
    for c in line:
        if c in "([{": depth += 1
        elif c in ")]}": depth -= 1
    return depth


def typed_index(declaration):
    """Só descarta o aviso quando o elemento tem tipo conhecido."""
    if re.match(r"(?:String|Packed\w+Array)\b", declaration):
        return True
    for container, count in (("Array", 1), ("Dictionary", 2)):
        if declaration.startswith(container + "["):
            types = split_args(call_args(declaration, len(container)) or "")
            return len(types) == count and types[-1].strip() != "Variant"
    return False


def indexed_warnings(lines):
    """Separa membros e variáveis locais, inclusive parâmetros em várias linhas."""
    members, local = {}, {}
    method_indent = -1
    signature = ""
    for i, line in enumerate(lines, 1):
        if line.startswith("class "):
            members.clear()
            local.clear()
            method_indent = -1
        method = re.match(r"^(\s*)(?:static\s+)?func\s+\w+\s*\(", line)
        if method:
            local.clear()
            method_indent = len(method[1])
            signature = line[method.end()-1:]
        elif signature:
            signature += " " + line
        if signature:
            args = call_args(signature, 0)
            if args is not None:
                for arg in split_args(args):
                    name, _, kind = arg.partition(":")
                    local[name.strip()] = typed_index(kind.strip())
                signature = ""
            continue
        var = re.match(r"^(\s*)(?:static\s+)?var\s+(\w+)\b(.*)", line)
        if not var:
            continue
        indent, name, tail = var.groups()
        scope = local if 0 <= method_indent < len(indent) else members
        annotation = re.match(r"\s*:\s*(\w+.*)", tail)
        scope[name] = bool((annotation and typed_index(annotation[1]))
                           or re.match(r"\s*:=\s*Packed\w+Array\(", tail)
                           or re.match(r"\s*:=\s*.+\.split\([^)]*\)\s*$", tail))
        value = re.match(r"\s*:=\s*([a-z_]\w*)\[", tail)
        if value and not local.get(value[1], members.get(value[1])):
            yield i


def lint_file(path):
    rel = os.path.relpath(path, ROOT)
    raw = open(path, encoding="utf-8").read()
    if "\t" in raw: err(rel, 1, "contém tabulação (use 4 espaços)")
    src = strip_code(raw)
    lines = src.split("\n")
    balanced(src, rel)
    # indentação por blocos (linhas dentro de delimitadores abertos são ignoradas)
    depth, stack, prev_opens, cont = 0, [0], False, False
    for i, l in enumerate(lines, 1):
        if not l.strip():
            continue
        ind = len(l) - len(l.lstrip(" "))
        if depth == 0 and not cont:
            if prev_opens:
                if ind != stack[-1] + 4: err(rel, i, "indentação inesperada (esperado %d, achou %d)" % (stack[-1] + 4, ind))
                else: stack.append(ind)
            else:
                if ind > stack[-1]: err(rel, i, "indentação sem bloco aberto (%d)" % ind)
                else:
                    while len(stack) > 1 and stack[-1] > ind: stack.pop()
                    if stack[-1] != ind: err(rel, i, "desindentação não corresponde a nenhum bloco (%d)" % ind)
        depth = depth_after(l, depth)
        prev_opens = depth == 0 and l.rstrip().endswith(":")
        cont = l.rstrip().endswith("\\")
    base_script = re.search(r'^extends\s+"res://([^"]+)"', raw, re.M)
    if not base_script and not re.search(r"^extends\s+\w+", src, re.M): warn(rel, 1, "sem 'extends' (usa RefCounted por padrão)")
    if re.search(r"^class_name\b", src, re.M): err(rel, 1, "class_name não é usado neste projeto (evita dependência do cache de classes)")

    # constantes de preload
    consts_pre = {}
    for m in re.finditer(r'^const\s+(\w+)\s*(?::=|=)\s*preload\("([^"]+)"\)', raw, re.M):
        target = m.group(2)
        ln = raw[:m.start()].count("\n") + 1
        tp = os.path.join(ROOT, target.replace("res://", ""))
        if not os.path.exists(tp): err(rel, ln, "preload inexistente: %s" % target)
        else: consts_pre[m.group(1)] = tp
    mine = top_level_decls(path)
    if base_script and not os.path.isfile(os.path.join(ROOT, base_script.group(1))):
        err(rel, 1, "script base inexistente: %s" % base_script.group(1))
    # acesso Const.membro e Const.func(...)
    for m in re.finditer(r"(?<![\w.])([A-Z]\w*)\.(\w+)(\s*\()?", src):
        cname, member, paren = m.group(1), m.group(2), m.group(3)
        ln = src[:m.start()].count("\n") + 1
        if cname in consts_pre:
            d = top_level_decls(consts_pre[cname])
            if member == "new": continue
            known = d["const"] | d["static"] | set(d["func"].keys()) | d["var"] | d["signal"]
            if member not in known:
                err(rel, ln, "%s.%s não existe em %s" % (cname, member, os.path.relpath(consts_pre[cname], ROOT)))
            elif paren and member in d["func"]:
                args = call_args(src, m.end() - 1)
                if args is not None:
                    n = len(split_args(args)); req, mx, _ = d["func"][member]
                    if n < req or n > mx: err(rel, ln, "%s.%s espera %d..%d argumentos, recebeu %d" % (cname, member, req, mx, n))
        elif cname in AUTOLOAD_FILES:
            d = top_level_decls(os.path.join(ROOT, AUTOLOAD_FILES[cname]))
            known = d["const"] | d["static"] | set(d["func"].keys()) | d["var"] | d["signal"] | OBJECT_METHODS
            if member not in known:
                err(rel, ln, "autoload %s não tem '%s'" % (cname, member))
            elif paren and member in d["func"]:
                args = call_args(src, m.end() - 1)
                if args is not None:
                    n = len(split_args(args)); req, mx, _ = d["func"][member]
                    if n < req or n > mx: err(rel, ln, "%s.%s espera %d..%d argumentos, recebeu %d" % (cname, member, req, mx, n))
    # chamadas a funções do mesmo arquivo: aridade
    for m in re.finditer(r"(?<![\w.])(\w+)\s*\(", src):
        name = m.group(1)
        if name in mine["func"] and name not in KEYWORDS:
            ln = src[:m.start()].count("\n") + 1
            before = src[max(0, m.start() - 12):m.start()]
            if re.search(r"func\s+$", before) or re.search(r"static\s+func\s+$", before): continue
            args = call_args(src, m.end() - 1)
            if args is None: continue
            n = len(split_args(args)); req, mx, _ = mine["func"][name]
            if n < req or n > mx: err(rel, ln, "%s() espera %d..%d argumentos, recebeu %d" % (name, req, mx, n))
    # := com Variant
    untyped = set(indexed_warnings(lines))
    for i, l in enumerate(lines, 1):
        m = re.search(r"\bvar\s+\w+\s*:=\s*(.+)$", l)
        if not m: continue
        rhs = m.group(1).strip()
        if re.match(r"(%s)\(" % "|".join(VARIANT_FUNCS), rhs):
            err(rel, i, "':=' com função que retorna Variant (%s...)" % rhs.split("(")[0])
        # Um get usado como argumento não é o tipo da expressão externa.
        elif i in untyped or re.match(r"[\w.]+\.(?:get|pop_\w+)\(", rhs):
            warn(rel, i, "':=' com possível Variant: %s" % rhs[:60])
    # identificadores minúsculos não declarados
    declared = set(mine["var"]) | set(mine["func"].keys()) | mine["signal"] | mine["const"] | mine["static"]
    # Métodos de classes internas não fazem parte da API do script externo.
    for m in re.finditer(r"^ +(?:static +)?func +(\w+)", src, re.M): declared.add(m.group(1))
    for m in re.finditer(r"\b(?:var|const|for|signal)\s+(\w+)", src): declared.add(m.group(1))
    for m in re.finditer(r"^class\s+\w+\s+extends\s+(\w+)", src, re.M):
        if m.group(1) in consts_pre:
            parent = top_level_decls(consts_pre[m.group(1)])
            for members in parent.values():
                declared.update(members)
    for _, params in signatures(src, r"\b(?:func|signal)\s*\w*\s*\("):
        for p in params:
            nm = p.strip().split(":")[0].split("=")[0].strip()
            if nm: declared.add(nm)
    for m in re.finditer(r"\bfor\s+\w+\s*,\s*(\w+)", src): declared.add(m.group(1))
    unknown = {}
    for i, l in enumerate(lines, 1):
        l2 = re.sub(r"^\s*(var|const|static var)\s+\w+", "", l)
        for m in re.finditer(r"(?<![\w.$@])([a-z_]\w*)", l2):
            tok = m.group(1)
            if tok == "_" or tok in KEYWORDS or tok in BUILTIN_FUNCS or tok in declared or tok in INHERITED: continue
            # nome de tipo/propriedade em "x: tipo" ou chave "x:" de dicionário literal é tratado como uso
            unknown.setdefault(tok, i)
    for tok, ln in sorted(unknown.items(), key=lambda kv: kv[1]):
        warn(rel, ln, "identificador não declarado: '%s'" % tok)


def preload_cycles(files):
    graph = {}
    for f in files:
        raw = open(f, encoding="utf-8").read()
        graph[f] = [os.path.normpath(os.path.join(ROOT, m[6:])) for m in re.findall(r'preload\("(res://[^"]+\.gd)"\)', raw)]
    state, stack = {}, []
    def dfs(n):
        state[n] = 1; stack.append(n)
        for m in graph.get(n, []):
            if state.get(m) == 1:
                err(os.path.relpath(n, ROOT), 1, "ciclo de preload: " + " -> ".join(os.path.relpath(x, ROOT) for x in stack[stack.index(m):] + [m]))
            elif m not in state and m in graph: dfs(m)
        stack.pop(); state[n] = 2
    for f in graph:
        if f not in state: dfs(f)


def main():
    top_level_decls.cache_clear()
    errors.clear()
    warnings.clear()
    files = []
    for dp, dn, fn in os.walk(os.path.join(ROOT, "scripts")):
        for f in fn:
            if f.endswith(".gd") and f not in ("atlas_data.gd", "sfx_data.gd"): files.append(os.path.join(dp, f))
    files.sort()
    for f in files: lint_file(f)
    preload_cycles(files)
    # cenas, autoloads e arquivos referenciados
    for fn in os.listdir(os.path.join(ROOT, "scenes")):
        t = open(os.path.join(ROOT, "scenes", fn), encoding="utf-8").read()
        for p in re.findall(r'path="(res://[^"]+)"', t):
            if not os.path.exists(os.path.join(ROOT, p.replace("res://", ""))): err("scenes/" + fn, 1, "recurso inexistente: " + p)
    pj = open(os.path.join(ROOT, "project.godot"), encoding="utf-8").read()
    for p in re.findall(r'"\*?(res://[^"]+)"', pj):
        if not os.path.exists(os.path.join(ROOT, p.replace("res://", ""))): err("project.godot", 1, "recurso inexistente: " + p)
    print("arquivos .gd verificados:", len(files))
    for w in warnings: print("AVISO ", w)
    for e in errors: print("ERRO  ", e)
    print("%d erro(s), %d aviso(s)" % (len(errors), len(warnings)))
    return 1 if errors else 0

if __name__ == "__main__":
    sys.exit(main())

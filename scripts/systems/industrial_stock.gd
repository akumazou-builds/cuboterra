extends RefCounted
## Regras puras para estoques industriais sem metadados: {id:int: quantidade:int}.
## Salve os dicionários diretamente; ao carregar JSON, passe por sanitize().
## Nenhuma operação emite sinais, alcança a cena ou cria pilha parcialmente.

const Ids = preload("res://scripts/core/ids.gd")
const ItemDB = preload("res://scripts/systems/item_database.gd")
const Stack = preload("res://scripts/player/item_stack.gd")

const MAX_PER_TYPE := 16
const MAX_TYPES := 4


static func accepts(id: int) -> bool:
    # Arte e pilhas especiais/únicas nunca passam por um buffer que apagaria
    # identidade ou metadados. Ferramentas e armaduras são vetadas mesmo se
    # o registro de empilhamento delas mudar.
    return ItemDB.is_valid(id) and id not in [Ids.PAINTING, Ids.SHIELD, Ids.PROTECTION_RUNE] \
        and (ItemDB.max_stack(id) > 1 or id in [Ids.BUCKET, Ids.WATER_BUCKET]) and ItemDB.max_durability(id) == 0 \
        and not ItemDB.is_tool_item(id) and ItemDB.armor_piece(id) < 0


static func accepts_stack(stack: Stack) -> bool:
    return stack != null and stack.count > 0 and stack.art.is_empty() and stack.runes.is_empty() and stack.protection == 0 and stack.sharpness == 0 and stack.feather_falling == 0 \
        and stack.durability == 0 and accepts(stack.id)


static func can_put(stock: Dictionary, id: int, count: int = 1) -> bool:
    return count > 0 and accepts(id) and _valid_stock(stock) and _fits(stock, id, count)


static func put(stock: Dictionary, id: int, count: int = 1) -> bool:
    if stock.is_read_only() or not can_put(stock, id, count):
        return false
    stock[id] = int(stock.get(id, 0)) + count
    return true


static func take(stock: Dictionary, id: int, count: int = 1) -> bool:
    if stock.is_read_only() or count <= 0 or not _valid_stock(stock) or int(stock.get(id, 0)) < count:
        return false
    _subtract(stock, id, count)
    return true


## Receita: {"need": {id: quantidade}, "out": id, "count": quantidade}.
## Entrada e saída são buffers independentes; não se aceita produção sem insumos.
static func can_make(input: Dictionary, output: Dictionary, recipe: Dictionary) -> bool:
    if is_same(input, output) or not _valid_stock(input) or not _valid_stock(output):
        return false
    var ingredients: Variant = recipe.get("need")
    var result: Variant = recipe.get("out")
    var count: Variant = recipe.get("count")
    if not (ingredients is Dictionary and result is int and count is int):
        return false
    if ingredients.is_empty() or ingredients.size() > MAX_TYPES or not accepts(result) \
            or count <= 0 or not _fits(output, result, count):
        return false
    for id: Variant in ingredients:
        var needed: Variant = ingredients[id]
        if not (id is int and needed is int) or needed <= 0 or int(input.get(id, 0)) < needed:
            return false
    return true


static func make(input: Dictionary, output: Dictionary, recipe: Dictionary) -> bool:
    if input.is_read_only() or output.is_read_only() or not can_make(input, output, recipe):
        return false
    var ingredients: Dictionary = recipe["need"]
    var result: int = recipe["out"]
    var count: int = recipe["count"]
    # O chamador pode ter referenciado a entrada diretamente na receita. A
    # cópia de até quatro IDs evita apagar chaves enquanto se itera sobre ela.
    for id: int in ingredients.keys():
        _subtract(input, id, ingredients[id])
    output[result] = int(output.get(result, 0)) + count
    return true


## Determinístico, independente da ordem do Dictionary/JSON. Vazio é AIR.
static func first(stock: Dictionary) -> int:
    if not _valid_stock(stock):
        return Ids.AIR
    var chosen := Ids.AIR
    for id: int in stock:
        if chosen == Ids.AIR or id < chosen:
            chosen = id
    return chosen


## Move o menor ID que couber; uma pilha bloqueada não para as outras.
static func move_one(src: Dictionary, dst: Dictionary) -> bool:
    if is_same(src, dst) or src.is_read_only() or dst.is_read_only() \
            or not _valid_stock(src) or not _valid_stock(dst):
        return false
    var chosen := Ids.AIR
    for id: int in src:
        if (chosen == Ids.AIR or id < chosen) and _fits(dst, id, 1):
            chosen = id
    if chosen == Ids.AIR:
        return false
    _subtract(src, chosen, 1)
    dst[chosen] = int(dst.get(chosen, 0)) + 1
    return true


## Normaliza apenas números inteiros: JSON serializa chaves como String e
## alguns leitores devolvem float para o valor. Valores inconsistentes são
## removidos, duplicatas nunca somadas e o limite de tipos não depende da ordem.
static func sanitize(raw: Variant) -> Dictionary:
    var stock: Dictionary[int, int] = {}
    if not raw is Dictionary:
        return stock
    for key: Variant in raw:
        var id := _read_id(key)
        if not accepts(id):
            continue
        var n := _read_count(raw[key], _limit(id))
        if n <= 0:
            continue
        if stock.has(id):
            stock[id] = maxi(stock[id], n)
        elif stock.size() < MAX_TYPES:
            stock[id] = n
        else:
            var last := Ids.AIR
            for kept: int in stock:
                last = maxi(last, kept)
            if id < last:
                stock.erase(last)
                stock[id] = n
    return stock


static func _read_id(value: Variant) -> int:
    if value is int:
        return value
    # JSON só emite a chave decimal canônica, limitada ao índice de item.
    if value is String and value.length() <= 9 and value.is_valid_int():
        var token := int(value)
        if str(token) == value:
            return token
    return Ids.AIR


static func _read_count(value: Variant, limit: int) -> int:
    if value is int:
        return clampi(value, 0, limit)
    if value is float and is_finite(value) and value > 0.0 and value == floorf(value):
        return int(minf(value, float(limit)))
    return 0


static func _limit(id: int) -> int:
    return mini(ItemDB.max_stack(id), MAX_PER_TYPE)


static func _valid_stock(stock: Dictionary) -> bool:
    if stock.size() > MAX_TYPES or (stock.is_typed_key() and stock.get_typed_key_builtin() != TYPE_INT) \
            or (stock.is_typed_value() and stock.get_typed_value_builtin() != TYPE_INT):
        return false
    for id: Variant in stock:
        var count: Variant = stock[id]
        if not (id is int and count is int) or not accepts(id) or count <= 0 or count > _limit(id):
            return false
    return true


static func _fits(stock: Dictionary, id: int, count: int) -> bool:
    return (stock.has(id) or stock.size() < MAX_TYPES) and count <= _limit(id) - int(stock.get(id, 0))


static func _subtract(stock: Dictionary, id: int, count: int) -> void:
    var remaining: int = stock[id] - count
    if remaining == 0:
        stock.erase(id)
    else:
        stock[id] = remaining

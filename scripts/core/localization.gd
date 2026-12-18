extends RefCounted
## Chaves em português preservam textos existentes onde o catálogo ainda não chegou.

const DEFAULT_LOCALE := "en"
const LOCALES := ["en", "es", "pt_BR", "zh_CN"]
const LANGUAGE_NAMES := ["English", "Español", "Português (Brasil)", "简体中文"]
const CATALOG := "res://assets/i18n/front_end.tsv"

static func normalize_locale(value: Variant) -> String:
    return str(value) if value is String and value in LOCALES else DEFAULT_LOCALE


static func register_catalog() -> void:
    var file := FileAccess.open(CATALOG, FileAccess.READ)
    if file == null:
        push_error("Missing Cuboterra front-end translation catalog.")
        return
    var dictionaries: Array[Translation] = []
    for locale in [DEFAULT_LOCALE, "es", "zh_CN"]:
        var dictionary := Translation.new()
        dictionary.locale = locale
        dictionaries.append(dictionary)
    file.get_line()
    while not file.eof_reached():
        var line := file.get_line()
        if line.is_empty():
            continue
        var cells := line.split("\t")
        if cells.size() != 4:
            push_error("Malformed Cuboterra translation row: " + line)
            continue
        for index in dictionaries.size():
            dictionaries[index].add_message(cells[0].c_unescape(), cells[index + 1].c_unescape())
    for dictionary in dictionaries:
        TranslationServer.add_translation(dictionary)

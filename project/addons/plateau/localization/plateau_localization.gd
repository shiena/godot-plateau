## Translate PLATEAU codes in a private set of Godot Translation resources.
## The default locale follows TranslationServer. Overrides affect this instance only.
extends RefCounted

const Codes = preload("plateau_codelist.gd")

var locale := "":
	set(value):
		locale = TranslationServer.standardize_locale(value) if not value.is_empty() else ""

var _translations: Array[Translation] = [
	preload("attributes.ja.translation"),
	preload("attributes.en.translation"),
]

## Later additions take precedence within the same locale.
func add_translation(resource: Translation) -> void:
	_translations.push_front(resource)

## Try a regional translation, then its base language. Keep the source otherwise.
func text(key: String, original: String) -> String:
	var requested := TranslationServer.get_locale() if locale.is_empty() else locale
	var language := requested
	while true:
		for resource in _translations:
			if resource.locale == language:
				var message := String(resource.get_message(key))
				if not message.is_empty():
					return message
		if not "_" in language:
			break
		language = language.rsplit("_", true, 1)[0]
	return original

func code_label(code_space: String, code: String, original := "") -> String:
	var list := code_space.replace("\\", "/").get_file().trim_suffix(".xml")
	var fallback := code if original.is_empty() else original
	if list.is_empty() or code.is_empty():
		return fallback
	return text(list + "/" + code, fallback)

## A single description cannot be paired reliably with multiple raw values.
## For multi-valued fields use codes_for() and translate each code separately.
func attribute_label(fields: Dictionary, attribute: String) -> String:
	var original := str(fields.get(attribute, ""))
	var entries := Codes.codes_for(fields, attribute)
	if entries.size() != 1:
		return original
	return code_label(entries[0].code_space, entries[0].code, original)

## Run after the editor has imported the translation CSV.
extends SceneTree

const Localizer = preload("res://addons/plateau/localization/plateau_localization.gd")

func _init() -> void:
	var original := TranslationServer.get_locale()
	var labels := Localizer.new()
	var fields := {
		"bldg:usage": "宿泊施設",
		"plateau:codes": [{"attribute": "bldg:usage", "code_space": "../../codelists/Building_usage.xml", "code": "403"}]
	}
	TranslationServer.set_locale("en_US")
	var ok := labels.attribute_label(fields, "bldg:usage") == "Accommodation"
	ok = ok and labels.code_label("Road_function.xml", "1") == "National expressway"
	ok = ok and labels.code_label("Road_usage", "1") == "Primary emergency transport route"
	ok = ok and labels.code_label("Building_class", "3002") == "Robust building"
	ok = ok and labels.code_label("TransportationComplex_class", "1040") == "Road"
	ok = ok and labels.code_label("Building_usage", "0403") == "0403"
	ok = ok and labels.code_label("Unknown", "403", "原文") == "原文"
	ok = ok and labels.code_label("Building_usage", "4040", "未登録") == "未登録"
	ok = ok and labels.attribute_label({"bldg:usage": "旧データ"}, "bldg:usage") == "旧データ"
	ok = ok and labels.attribute_label({}, "bldg:usage").is_empty()
	TranslationServer.set_locale("ja_JP")
	ok = ok and labels.attribute_label(fields, "bldg:usage") == "宿泊施設"
	labels.locale = "fr"
	ok = ok and labels.attribute_label(fields, "bldg:usage") == "宿泊施設"
	var custom := Translation.new()
	custom.locale = "en"
	custom.add_message("Building_usage/403", "Hotel")
	custom.add_message("Local/01", "Local facility")
	labels.add_translation(custom)
	labels.locale = "en-GB"
	ok = ok and labels.attribute_label(fields, "bldg:usage") == "Hotel"
	ok = ok and labels.code_label("Local.xml", "01") == "Local facility"
	ok = ok and labels.code_label("Building_usage", "401") == "Office"
	ok = ok and Localizer.new().attribute_label(fields, "bldg:usage") == "宿泊施設"
	fields["plateau:codes"].append({"attribute": "bldg:usage", "code_space": "Building_usage.xml", "code": "401"})
	ok = ok and labels.attribute_label(fields, "bldg:usage") == "宿泊施設"
	TranslationServer.set_locale(original)
	print("localization ok=", ok)
	quit(0 if ok else 1)

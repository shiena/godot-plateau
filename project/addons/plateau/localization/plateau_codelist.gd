## Offline CityGML code lists. No native extension is required for saved attributes.
extends RefCounted

## Keep XML order and leading zeros, including attributes with multiple values.
static func codes_for(fields: Dictionary, attribute: String) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for entry in fields.get("plateau:codes", []):
		if entry.attribute == attribute:
			result.append(entry)
	return result

## Read a local PLATEAU dictionary chosen by the caller. Never fetch codeSpace URLs.
static func read_codelist(path: String) -> Dictionary:
	var xml := XMLParser.new()
	if xml.open(path) != OK:
		return {}
	var labels := {}
	var in_definition := false
	var field := ""
	var code := ""
	var description := ""
	var err := xml.read()
	while err == OK:
		match xml.get_node_type():
			XMLParser.NODE_ELEMENT:
				if not xml.is_empty():
					field = xml.get_node_name()
					if field == "gml:Definition":
						in_definition = true
						code = ""
						description = ""
			XMLParser.NODE_TEXT, XMLParser.NODE_CDATA:
				if in_definition:
					match field:
						"gml:name":
							code += xml.get_node_data()
						"gml:description":
							description += xml.get_node_data()
			XMLParser.NODE_ELEMENT_END:
				field = ""
				if xml.get_node_name() == "gml:Definition":
					in_definition = false
					code = code.strip_edges()
					if not code.is_empty():
						labels[code] = description.strip_edges()
		err = xml.read()
	return labels if err == ERR_FILE_EOF and not in_definition else {}

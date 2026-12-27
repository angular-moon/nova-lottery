extends RefCounted

# A single spreadsheet cell holds the same text as the participant editor.
const MAX_LENGTH := 128

static func parse(text:String) -> Array:
	var tags := []
	for value in text.replace("，", ",").replace("、", ",").replace(";", ",").replace("；", ",").split(",", false):
		var tag := value.strip_edges()
		if tag and tag not in tags:
			tags.append(tag)
	return tags

static func valid(value:Variant) -> bool:
	if not value is Array or value.size() > (MAX_LENGTH + 1) / 2:
		return false
	for tag in value:
		if not tag is String or tag.length() > MAX_LENGTH or tag.strip_escapes() != tag:
			return false
	var text := "、".join(value)
	return text.length() <= MAX_LENGTH and parse(text) == value

# The empty string is a filter for people with no tags, never a stored tag.
static func display(tag:String) -> String:
	if tag.is_empty():
		return "无标签"
	return "标签『无标签』" if tag=="无标签" else tag

static func text(tags:Array) -> String:
	return "、".join(tags.map(display)) if tags else "无标签"

static func scope_text(prize:Dictionary) -> String:
	var tags:Array = prize.get("tags", [])
	if not tags:
		return "所有人"
	var prefix := "满足全部标签 · " if prize.get("match_all", false) else "满足任一标签 · "
	return (prefix if tags.size() > 1 else "") + text(tags)

static func matches(person_tags:Array, selected:Array, match_all:bool) -> bool:
	if selected.is_empty():
		return true
	if person_tags.is_empty():
		return "" in selected and (not match_all or selected.size() == 1)
	if match_all:
		if selected.size() > person_tags.size():
			return false
		for tag in selected:
			if tag not in person_tags:
				return false
		return true
	for tag in person_tags:
		if tag in selected:
			return true
	return false

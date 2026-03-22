## How To Use:
## Plugin scans all .gd files for TODO/DONE comments and lets you manage them inside the Editor.
## Double-click any TODO row to open the file at that line.
## Toggle the checkbox to mark a TODO as done (rewrites "TODO" → "DONE" in the source).
## Toggle again to reopen (rewrites "DONE" → "TODO").


@tool
extends Control

var plugin: EditorPlugin

var _tree: Tree
var _search_field: LineEdit
var _show_done_btn: Button
var _status_label: Label

var _all_todos: Array[Dictionary] = []
var _show_done: bool = true



func _ready() -> void:
	name = "TODOs"
	custom_minimum_size = Vector2(260, 0)
	_build_ui()


# Programmatically construct the UI

func _build_ui() -> void:
	var vbox := VBoxContainer.new()
	vbox.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(vbox)

	# Toolbar
	var toolbar := HBoxContainer.new()
	vbox.add_child(toolbar)

	var refresh_btn := Button.new()
	refresh_btn.text = "Refresh"
	refresh_btn.tooltip_text = "Re-scan all .gd files"
	refresh_btn.pressed.connect(scan)
	toolbar.add_child(refresh_btn)

	_show_done_btn = Button.new()
	_show_done_btn.text = "Hide Done"
	_show_done_btn.toggle_mode = true
	_show_done_btn.tooltip_text = "Toggle visibility of completed TODOs"
	_show_done_btn.toggled.connect(_on_show_done_toggled)
	toolbar.add_child(_show_done_btn)

	# Search
	_search_field = LineEdit.new()
	_search_field.placeholder_text = "Filter…"
	_search_field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_search_field.clear_button_enabled = true
	_search_field.text_changed.connect(_on_search_changed)
	vbox.add_child(_search_field)

	# Tree
	_tree = Tree.new()
	_tree.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_tree.columns = 3
	_tree.column_titles_visible = true
	_tree.set_column_title(0, "Done")       # checkbox
	_tree.set_column_title(1, "Line")
	_tree.set_column_title(2, "Task")
	_tree.set_column_expand(0, false)
	_tree.set_column_custom_minimum_width(0, 28)
	_tree.set_column_expand(1, false)
	_tree.set_column_custom_minimum_width(1, 54)
	_tree.set_column_expand(2, true)
	_tree.hide_root = true
	_tree.allow_rmb_select = true
	_tree.item_edited.connect(_on_item_edited)
	_tree.item_activated.connect(_on_item_activated)
	vbox.add_child(_tree)

	# Status bar
	_status_label = Label.new()
	_status_label.text = "Click Refresh to scan."
	_status_label.add_theme_font_size_override("font_size", 11)
	vbox.add_child(_status_label)


# Scanning logic

func scan() -> void:
	_all_todos.clear()
	_scan_directory("res://")
	_refresh_tree()
	_update_status()


func _scan_directory(path: String) -> void:
	var dir := DirAccess.open(path)
	if not dir:
		return

	dir.list_dir_begin()
	var entry := dir.get_next()
	while entry != "":
		if not entry.begins_with("."):
			var full: String = (path + entry) if path.ends_with("/") else (path + "/" + entry)
			if dir.current_is_dir():
				_scan_directory(full)
			elif entry.ends_with(".gd"):
				_scan_file(full)
		entry = dir.get_next()
	dir.list_dir_end()


func _scan_file(file_path: String) -> void:
	var file := FileAccess.open(file_path, FileAccess.READ)
	if not file:
		return

	var line_num := 1
	while not file.eof_reached():
		var line := file.get_line()
		var hash_idx := line.find("#")
		if hash_idx >= 0:
			var after := line.substr(hash_idx + 1).strip_edges()
			var upper := after.to_upper()
			if upper.begins_with("TODO"):
				_all_todos.append(_make_entry(file_path, line_num, after.substr(4), false))
			elif upper.begins_with("DONE"):
				_all_todos.append(_make_entry(file_path, line_num, after.substr(4), true))
		line_num += 1


func _make_entry(file_path: String, line: int, raw_text: String, done: bool) -> Dictionary:
	var text := raw_text.strip_edges()
	if text.begins_with(":"):
		text = text.substr(1).strip_edges()
	return {
		"file": file_path,
		"line": line,
		"text": text if not text.is_empty() else "(no description)",
		"done": done,
	}


# Tree rendering

func _refresh_tree() -> void:
	_tree.clear()
	var root := _tree.create_item()

	var filter := _search_field.text.to_lower().strip_edges()

	# Group by file, preserving order
	var file_order: Array[String] = []
	var by_file: Dictionary = {}

	for todo in _all_todos:
		if not _show_done and todo.done:
			continue
		if filter != "" and not todo.text.to_lower().contains(filter) \
				and not todo.file.to_lower().contains(filter):
			continue
		var f: String = todo.file
		if not by_file.has(f):
			by_file[f] = []
			file_order.append(f)
		by_file[f].append(todo)

	for file_path in file_order:
		var todos: Array = by_file[file_path]

		# File header row
		var file_item := _tree.create_item(root)
		var short := file_path.replace("res://", "")
		file_item.set_text(0, "")
		file_item.set_text(1, "")
		file_item.set_text(2, short + "  (%d)" % todos.size()  )
		file_item.set_selectable(0, false)
		file_item.set_selectable(1, false)
		file_item.set_selectable(2, false)
		file_item.set_custom_color(2, get_theme_color("accent_color", "Editor") \
				if has_theme_color("accent_color", "Editor") else Color(0.4, 0.7, 1.0))

		# Set up rows
		for todo in todos:
			var item := _tree.create_item(file_item)
			item.set_cell_mode(0, TreeItem.CELL_MODE_CHECK)
			item.set_checked(0, todo.done)
			item.set_editable(0, true)
			item.set_text(1, "L:%d" % todo.line)
			item.set_text(2, todo.text)
			item.set_metadata(0, todo)
			item.set_tooltip_text(2, "Double-click to open  %s:%d" % [short, todo.line])
			if todo.done:
				item.set_custom_color(1, Color(0.5, 0.5, 0.5))
				item.set_custom_color(2, Color(0.5, 0.5, 0.5))

		file_item.set_collapsed(false)


func _update_status() -> void:
	var total := _all_todos.size()
	var done_count := 0
	for t in _all_todos:
		if t.done:
			done_count += 1
	var open_count := total - done_count
	_status_label.text = "%d open  •  %d done" % [open_count, done_count]


# User Interaction

func _on_item_edited() -> void:
	var item := _tree.get_edited()
	if not item:
		return
	var todo = item.get_metadata(0)
	if typeof(todo) != TYPE_DICTIONARY:
		return

	var mark_done: bool = item.is_checked(0)
	_rewrite_todo(todo.file, todo.line, mark_done)

	# Wait a frame so the Tree isn't mutated mid-signal, then refresh
	await get_tree().process_frame
	scan()


func _on_item_activated() -> void:
	var item := _tree.get_selected()
	if not item:
		return
	var todo = item.get_metadata(0)
	if typeof(todo) != TYPE_DICTIONARY:
		return
	_jump_to(todo)


func _on_show_done_toggled(pressed: bool) -> void:
	_show_done = not pressed
	_show_done_btn.text = "Show Done" if pressed else "Hide Done"
	_refresh_tree()


func _on_search_changed(_text: String) -> void:
	_refresh_tree()


# File operations

func _jump_to(todo: Dictionary) -> void:
	var script = load(todo.file)
	if script is Script:
		EditorInterface.edit_script(script, todo.line - 1, 0, true)
	else:
		push_warning("TODO Scanner: could not load script at %s" % todo.file)


func _rewrite_todo(file_path: String, line_num: int, mark_done: bool) -> void:
	var file := FileAccess.open(file_path, FileAccess.READ)
	if not file:
		push_error("TODO Scanner: cannot read %s" % file_path)
		return
	var content := file.get_as_text()
	file.close()

	var lines := content.split("\n")
	if line_num - 1 >= lines.size():
		return

	var target := lines[line_num - 1]
	var upper := target.to_upper()

	if mark_done:
		var idx := upper.find("TODO")
		if idx >= 0:
			lines[line_num - 1] = target.left(idx) + "DONE" + target.substr(idx + 4)
	else:
		var idx := upper.find("DONE")
		if idx >= 0:
			lines[line_num - 1] = target.left(idx) + "TODO" + target.substr(idx + 4)

	var out := FileAccess.open(file_path, FileAccess.WRITE)
	if not out:
		push_error("TODO Scanner: cannot write %s" % file_path)
		return
	out.store_string("\n".join(lines))
	out.close()

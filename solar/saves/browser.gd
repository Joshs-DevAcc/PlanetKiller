extends RefCounted

static func time_label(seconds: float) -> String:
	var minutes := floori(seconds / 60.0)
	if minutes == 0:
		return "%ds" % maxi(0,int(seconds))
	return "%dh %02dm" % [floori(minutes/60.0),minutes%60] if minutes >= 60 else "%dm" % minutes

static func date_label(stamp: int, seconds := false) -> String:
	return Time.get_datetime_string_from_unix_time(stamp,true).left(19 if seconds else 16) + " UTC"

static func details(row: Dictionary) -> String:
	if not row.has("location"):
		return "Save preview unavailable"
	var research := "1 technology" if row.skills == 1 else "%d technologies" % row.skills
	return "%s   ·   %s played   ·   Level %d   ·   %s" % [row.location,time_label(row.seconds),row.level,research]

static func show(ui, library, archived: bool, id: String, current: String) -> void:
	ui._clear("library")
	var page: VBoxContainer = ui._page_parent()
	var top: HBoxContainer = ui._row(page)
	ui._glyph(top,"insignia",42,ui.AMBER)
	ui._txt(top,"Load expedition",38,ui.TEXT,true)
	ui._flex(top)
	ui._cmd(top,"Back","library_back")
	var tabs: HBoxContainer = ui._row(page)
	ui._cmd(tabs,"Active expeditions","library_tab","active",not archived)
	ui._cmd(tabs,"Archive","library_tab","archive",archived)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	page.add_child(scroll)
	var rows: VBoxContainer = ui._stack(scroll,12)
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var entries: Array = library.list_slots(archived)
	if entries.is_empty():
		ui._txt(rows,"Archived expeditions appear here." if archived else "Begin a new expedition to create your first save.",18,ui.MUTED)
	for row in entries:
		var panel: PanelContainer = ui._panel(rows)
		var card: VBoxContainer = ui._stack(panel)
		var head: HBoxContainer = ui._row(card,15)
		var body := str(row.get("location",""))
		ui._glyph(head,"insignia" if body == "Orbital station" else "globe",55,ui.MINT,-.55 + float(absi(body.hash())%80)/100.0)
		var info: VBoxContainer = ui._stack(head,4)
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		ui._txt(info,row.name,24,ui.TEXT,true,true)
		ui._txt(info,details(row),15,ui.MUTED,false,true)
		ui._readout(info,"Last played  " + date_label(row.played),13,ui.MINT)
		if not archived and row.can_resume:
			var resume: Button = ui._cmd(head,"Resume expedition","load_slot",row.id,true,true)
			resume.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var manage: Button = ui._cmd(head,"Manage" if id != row.id else "Close details","library_select",row.id if id != row.id else "",false,true)
		manage.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		if not archived and not row.can_resume:
			ui._txt(card,"Autosave unavailable. Open Manage to browse manual save points.",15,ui.AMBER,false,true)
		if row.id == id:
			ui._rule(card)
			var field := LineEdit.new()
			field.text = row.name
			field.placeholder_text = "Expedition name"
			field.max_length = 60
			var edit: HBoxContainer = ui._row(card)
			field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			edit.add_child(field)
			ui._act(edit,"Rename",func(): ui.command.emit("rename_slot",field.text),false,true)
			var actions: HBoxContainer = ui._row(card)
			ui._cmd(actions,"Restore to active" if archived else "Archive expedition","archive_slot",row.id,false,true)
			var remove: Button = ui._act(actions,"Delete…",func(): _confirm_delete(ui,row),false,true)
			remove.tooltip_text = "Delete this expedition and all of its save points"
			if not archived:
				ui._rule(card)
				ui._txt(card,"Manual save points",17,ui.TEXT,true)
				if id == current:
					ui._cmd(card,"Create save point","checkpoint","",false,true)
				var points: Array = library.points(id)
				if points.is_empty():
					ui._txt(card,"No manual save points yet.",14,ui.MUTED)
				for point in points:
					var label := str(point.get("label",""))
					var caption := "%s   ·   %s   ·   %s played" % [date_label(point.played,true),point.location,time_label(point.seconds)]
					ui._cmd(card,label + "   ·   " + caption if not label.is_empty() else caption,"load_point",point.id,false,true)
	ui._toasts()

static func _confirm_delete(ui,row: Dictionary) -> void:
	var dialog := ConfirmationDialog.new()
	dialog.title = "Delete expedition?"
	dialog.ok_button_text = "Delete permanently"
	dialog.dialog_text = "Delete “%s” and all its manual save points? This cannot be undone." % row.name
	ui.add_child(dialog)
	dialog.confirmed.connect(func(): ui.command.emit("delete_slot",row.id))
	dialog.canceled.connect(dialog.queue_free)
	dialog.close_requested.connect(dialog.queue_free)
	dialog.popup_centered()

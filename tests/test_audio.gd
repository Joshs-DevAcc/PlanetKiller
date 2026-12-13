extends RefCounted

static func drain(root: Window) -> void:
	# The audio mixer releases stopped one-shots asynchronously. Let it finish
	# while the server is still alive, including when the suite exits on a failure.
	var pending: Array[WeakRef] = []
	for voice in root.find_children("*", "AudioStreamPlayer", true, false):
		if voice.playing:
			pending.append(weakref(voice.get_stream_playback()))
		voice.stop()
		voice.stream = null
	var deadline := Time.get_ticks_msec() + 4000
	while not pending.is_empty() and Time.get_ticks_msec() < deadline:
		for i in range(pending.size()-1, -1, -1):
			if not pending[i].get_ref():
				pending.remove_at(i)
		if not pending.is_empty():
			await root.get_tree().process_frame

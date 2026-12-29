extends SceneTree
## 祈禱恢復隊伍時播恢復音效；旅店住宿同樣是 heal，但不播。
##   godot --headless --path godot-project -s res://tests/check_pray_sfx.gd


func _initialize() -> void:
	_run()


func _run() -> void:
	await process_frame
	load("res://scripts/game_flow.gd").new_game()
	var ok := _heals("shea", "pray", true) and _heals("dora", "rest", false)
	root.get_node("SaveManager").delete_save()
	print("=== PRAY_SFX %s ===" % ("OK" if ok else "FAIL"))
	quit(0 if ok else 1)


func _heals(who: String, cmd: String, want_sfx: bool) -> bool:
	var ds: Node = root.get_node("DialogueSystem")
	var member: Dictionary = root.get_node("GameState").party[0]
	member.hp = 1
	ds.open_owner_cmd(who, cmd)
	var early := false
	while ds.is_busy():
		early = early or _playing()
		ds.advance()
	print("%s：HP %s／%s，音效 %s，提早播 %s" % [who, member.hp, member.get("maxhp"), _playing(), early])
	var ok: bool = member.hp > 1 and _playing() == want_sfx and not early
	for p in root.get_node("AudioManager")._sfx_players: p.stop()
	return ok


func _playing() -> bool:
	return root.get_node("AudioManager")._sfx_players.any(func(p): return p.playing and p.stream.resource_path.ends_with("pray_heal.wav"))

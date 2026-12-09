extends SceneTree

func _initialize() -> void:
	var packed: PackedScene = load("res://scenes/main.tscn")
	var game = packed.instantiate()
	root.add_child(game)
	await process_frame
	await process_frame
	game.start_game()
	game.player.global_position = Vector3(0, 1.1, 26)
	game.player._yaw = 0.0
	game.player._pitch = -0.02
	var spots := [Vector3(-5, 1.1, 19), Vector3(5, 1.1, 16), Vector3(0, 1.1, 11), Vector3(-9, 1.1, 24)]
	for i in mini(spots.size(), game.bots.size()):
		game.bots[i].global_position = spots[i]
	await create_timer(1.5).timeout
	var img: Image = root.get_texture().get_image()
	img.save_png("C:/Users/saifg/AppData/Local/Temp/opencode/check.png")
	await create_timer(4.0).timeout
	print("FPS_STEADY=", Engine.get_frames_per_second())
	quit()

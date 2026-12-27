extends Node2D

const VIEW := Vector2(1280.0, 720.0)
const GROUND_Y := 625.0
const INFANTRY_GROUND_Y := 690.0
const TURRET_PIVOT := Vector2(640.0, 660.0)
const TURRET_CENTER := TURRET_PIVOT + Vector2(0, 16)
const DorsalTurret := preload("res://scripts/dorsal_turret.gd")
const ValleyLandscape := preload("res://scripts/valley/valley.gd")
@onready var turret_view: DorsalTurret = $TurretView
const MAX_HEAT := 1.0
const OVERHEAT_LOCK_DURATION := 5.0
const CRATE_GROUND_LIFETIME := 2.0
const LANGUAGES := ["en", "uk", "ru"]
const LANGUAGE_NAMES := ["English", "Українська", "Русский"]
const LANGUAGE_BAR := Rect2(415, 263, 450, 38)
const CUPOLA := preload("res://art/cupola.svg")
const CANOPY := preload("res://art/canopy.svg")
const JUMPER := preload("res://art/jumper.svg")
const SUPPLY_CRATE := preload("res://art/supply.svg")
const REPAIR_CRATE := preload("res://art/repair.svg")
const SCORCH := preload("res://art/scorch.svg")
const MAX_ARMOR := 3
const REPAIR_CHANCE := 0.25
const RADIO_CALL := {-1: preload("res://audio/radio_left.wav"), 1: preload("res://audio/radio_right.wav")}
const MACHINEGUN_LOOP := preload("res://audio/machinegun_loop.wav")
const ROCKET_LAUNCH := preload("res://audio/rocket_launch.wav")
const ROCKET_FLIGHT := preload("res://audio/rocket_flight.ogg")
const ROCKET_IMPACT := preload("res://audio/rocket_impact.wav")
const HELICOPTER_FIRE := preload("res://audio/helicopter_fire.wav")
const METAL_CRASH := preload("res://audio/metal_crash.wav")
const TURRET_MOVE := preload("res://audio/turret_move.ogg")
const MISSILE_ALERT := preload("res://audio/missile_alert.wav")
const GUN_JAM := preload("res://audio/gun_jam.wav")
const GUN_CHARGE := preload("res://audio/gun_charge.wav")
const PERK_AMMO := preload("res://audio/perk_ammo.wav")
const ROTOR_STREAMS := {
	"scout": preload("res://audio/rotor_scout.ogg"),
	"transport": preload("res://audio/rotor_transport.ogg"),
	"gunship": preload("res://audio/rotor_gunship.ogg"),
	"heavy": preload("res://audio/rotor_heavy.ogg"),
}
const ROTOR_PITCH := {"scout": 1.12, "transport": 0.98, "gunship": 0.90, "heavy": 0.79}
const HELICOPTER_ART := {
	"scout": {"body": preload("res://art/heli_scout.svg"), "hub": Vector2(-11, -22), "span": 43.0, "tail": Vector2(-78, -16)},
	"transport": {"body": preload("res://art/heli_transport.svg"), "hub": Vector2(-2, -29), "span": 57.0, "tail": Vector2(-86, -16)},
	"gunship": {"body": preload("res://art/heli_gunship.svg"), "hub": Vector2(-7, -30), "span": 55.0, "tail": Vector2(-85, -18)},
	"heavy": {"body": preload("res://art/heli_heavy.svg"), "hub": Vector2(-49, -38), "span": 43.0},
}
const GUNSHIP_INTERVAL := 18.0
const SCOUT_CHANCE := 0.08
const SCOUT_INTERVAL := 24.0
const CAPTURE_PATH := "res://.qa_temp/preview.png"

var rng := RandomNumberGenerator.new()
var font: Font

var helicopters: Array = []
var troopers: Array = []
var crates: Array[Dictionary] = []
var bullets: Array = []
var rockets: Array = []
var particles: Array = []
var crash_sites: Array[Dictionary] = []
var radio_queue: Array[int] = []
var radio_player := AudioStreamPlayer.new()
@onready var landscape: ValleyLandscape = $ValleyView/Landscape

var playing := false
var paused := false
var game_over := false
const AssaultFinale := preload("res://scripts/assault_finale.gd")
var finale: AssaultFinale
var capture_mode := false
var first_run := true

var aim_point := Vector2(640.0, 250.0)
var aim_dir := Vector2.UP
var fire_cooldown := 0.0
var fire_input_locked := false
var heat := 0.0
var jam_timer := 0.0
var overheat_lock_timer := 0.0
var barrel_side := -1.0
var muzzle_flash := 0.0

var score := 0
var best_score := 0
var best_wave := 0
var previous_best_wave := 0
var intercepted := 0
var records_path := "user://records.cfg"
var settings_path := "user://settings.cfg"
var armor := MAX_ARMOR
var wave := 0
var wave_banner := 0.0
var wave_wait := 0.0
var spawn_pending := 0
var spawn_timer := 0.0
var gunships_in_wave := 0
var next_gunship_time := 0.0
var scout_sent := false
var next_scout_time := 0.0
var elapsed := 0.0
var screen_shake := 0.0
var combo := 0
var combo_timer := 0.0
var message := ""
var message_timer := 0.0

var hit_sound: AudioStreamWAV
var boom_sound: AudioStreamWAV
var alarm_sound: AudioStreamWAV
var machinegun_player: AudioStreamPlayer
var machinegun_hold := 0.0
var rotor_players: Dictionary = {}
var rocket_flight_player: AudioStreamPlayer
var turret_move_player: AudioStreamPlayer
var turret_move_hold := 0.0
var master_volume := 1.0
var sound_muted := false


func _ready() -> void:
	capture_mode = "--capture-preview" in OS.get_cmdline_user_args()
	if capture_mode:
		rng.seed = 17011983
	else:
		rng.randomize()
	font = ThemeDB.fallback_font
	var settings := ConfigFile.new()
	settings.load(settings_path)
	var language: String = str(settings.get_value("interface", "language", ""))
	TranslationServer.set_locale(language if language in LANGUAGES else _default_language())
	master_volume = clampf(float(settings.get_value("audio", "volume", 1.0)), 0.0, 1.0)
	sound_muted = bool(settings.get_value("audio", "muted", false))
	_apply_audio_settings()
	_build_sounds()
	_build_sampled_audio()
	var records := ConfigFile.new()
	if not capture_mode and records.load(records_path) == OK:
		best_wave = maxi(0, int(records.get_value("defense","wave",0)))
		best_score = maxi(0, int(records.get_value("defense","score",0)))
	previous_best_wave = best_wave
	if capture_mode:
		playing = true
		_start_wave()
		_call_capture_later()
	_sync_cursor_visibility()
	queue_redraw()


func _build_sounds() -> void:
	hit_sound = _make_sound(0.11, "hit")
	boom_sound = _make_sound(0.42, "boom")
	alarm_sound = _make_sound(0.22, "alarm")


func _build_sampled_audio() -> void:
	radio_player.volume_db = -4.0
	add_child(radio_player)
	var gun_stream: AudioStreamWAV = MACHINEGUN_LOOP.duplicate()
	gun_stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	gun_stream.loop_begin = 0
	gun_stream.loop_end = int(gun_stream.get_length() * gun_stream.mix_rate)
	machinegun_player = AudioStreamPlayer.new()
	machinegun_player.stream = gun_stream
	machinegun_player.volume_db = -3.0
	add_child(machinegun_player)
	for kind in ROTOR_STREAMS:
		var stream: AudioStreamOggVorbis = ROTOR_STREAMS[kind]
		stream.loop = true
		var player := AudioStreamPlayer.new()
		player.stream = stream
		player.volume_db = -80.0
		player.pitch_scale = ROTOR_PITCH[kind]
		add_child(player)
		player.play()
		rotor_players[kind] = player
	var flight_stream: AudioStreamOggVorbis = ROCKET_FLIGHT.duplicate()
	flight_stream.loop = true
	rocket_flight_player = AudioStreamPlayer.new()
	rocket_flight_player.stream = flight_stream
	rocket_flight_player.volume_db = -8.0
	add_child(rocket_flight_player)
	var movement_stream: AudioStreamOggVorbis = TURRET_MOVE.duplicate()
	movement_stream.loop = true
	turret_move_player = AudioStreamPlayer.new()
	turret_move_player.stream = movement_stream
	turret_move_player.volume_db = -15.0
	add_child(turret_move_player)


func _make_sound(duration: float, kind: String) -> AudioStreamWAV:
	var rate := 22050
	var frames := int(duration * rate)
	var data := PackedByteArray()
	data.resize(frames * 2)
	var local_rng := RandomNumberGenerator.new()
	local_rng.seed = kind.hash()
	for i in range(frames):
		var t := float(i) / float(rate)
		var k := t / duration
		var env := pow(1.0 - k, 2.2)
		var sample := 0.0
		match kind:
			"shot":
				sample = local_rng.randf_range(-1.0, 1.0) * 0.72 + sin(TAU * (105.0 - 40.0 * k) * t) * 0.28
			"hit":
				sample = sin(TAU * (330.0 - 190.0 * k) * t) * 0.48 + local_rng.randf_range(-0.3, 0.3)
			"boom":
				sample = local_rng.randf_range(-1.0, 1.0) * 0.72 + sin(TAU * (68.0 - 30.0 * k) * t) * 0.35
			"alarm":
				sample = sin(TAU * (540.0 + sin(t * 22.0) * 90.0) * t) * 0.5
		var value := int(clamp(sample * env, -1.0, 1.0) * 32767.0)
		data.encode_s16(i * 2, value)
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = rate
	stream.stereo = false
	stream.data = data
	return stream


func _play_sound(stream: AudioStream, volume_db := 0.0, pitch := 1.0) -> void:
	if capture_mode:
		return
	var player := AudioStreamPlayer.new()
	player.stream = stream
	player.volume_db = volume_db
	player.pitch_scale = pitch
	add_child(player)
	player.finished.connect(player.queue_free)
	player.play()


func _call_capture_later() -> void:
	await get_tree().create_timer(0.2).timeout
	_spawn_showcase()
	await get_tree().create_timer(1.25).timeout
	var image := get_viewport().get_texture().get_image()
	var result := image.save_png(CAPTURE_PATH)
	print("CAPTURE_RESULT=", result, " PATH=", ProjectSettings.globalize_path(CAPTURE_PATH))
	get_tree().quit(0 if result == OK else 2)


func _spawn_showcase() -> void:
	# A curated combat tableau used only for visual verification.
	spawn_pending = 0
	_spawn_helicopter("transport", -1, 0, Vector2(900.0, 185.0))
	_spawn_helicopter("scout", 1, 1, Vector2(290.0, 285.0))
	_spawn_helicopter("gunship", -1, 2, Vector2(1060.0, 355.0))
	_spawn_trooper(Vector2(760.0, 255.0), -1)
	_spawn_trooper(Vector2(525.0, 360.0), 1)
	for x in [470.0, 810.0]:
		troopers.append(_make_landed_trooper(x))
	aim_point = Vector2(900.0, 185.0)


# On the first launch the game follows the system language, or English if there is no translation.
static func _default_language(system_language := OS.get_locale_language()) -> String:
	return system_language if system_language in LANGUAGES else "en"


func _select_language(index: int) -> void:
	var language: String = LANGUAGES[index]
	TranslationServer.set_locale(language)
	var settings := ConfigFile.new()
	settings.load(settings_path)
	settings.set_value("interface", "language", language)
	if settings.save(settings_path) != OK:
		push_warning("Could not save the interface language.")
	queue_redraw()


func _apply_audio_settings() -> void:
	var muted := sound_muted or master_volume <= 0.001
	AudioServer.set_bus_mute(0, muted)
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(master_volume, 0.001)))


func _save_audio_settings() -> void:
	var settings := ConfigFile.new()
	settings.load(settings_path)
	settings.set_value("audio", "volume", master_volume)
	settings.set_value("audio", "muted", sound_muted)
	if settings.save(settings_path) != OK:
		push_warning("Could not save audio settings.")


func _toggle_mute() -> void:
	sound_muted = not sound_muted
	_apply_audio_settings()
	_save_audio_settings()
	queue_redraw()


func _adjust_volume(delta_step: float) -> void:
	master_volume = clampf(snappedf(master_volume + delta_step, 0.05), 0.0, 1.0)
	sound_muted = master_volume <= 0.001
	_apply_audio_settings()
	_save_audio_settings()
	queue_redraw()


func _sync_cursor_visibility() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var hide_cursor := playing and not paused and not game_over and finale == null and not capture_mode
	var target_mode := Input.MOUSE_MODE_HIDDEN if hide_cursor else Input.MOUSE_MODE_VISIBLE
	if Input.get_mouse_mode() != target_mode:
		Input.set_mouse_mode(target_mode)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		if playing and not game_over and not paused and not capture_mode:
			paused = true
			_set_sampled_audio_paused(true)
			_sync_cursor_visibility()
			queue_redraw()


func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		aim_point = get_local_mouse_position()
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_M or event.physical_keycode == KEY_M:
			_toggle_mute()
			get_viewport().set_input_as_handled()
			return
		elif event.keycode in [KEY_MINUS, KEY_KP_SUBTRACT, KEY_BRACKETLEFT]:
			_adjust_volume(-0.1)
			get_viewport().set_input_as_handled()
			return
		elif event.keycode in [KEY_EQUAL, KEY_PLUS, KEY_KP_ADD, KEY_BRACKETRIGHT]:
			_adjust_volume(0.1)
			get_viewport().set_input_as_handled()
			return
		elif event.keycode == KEY_ESCAPE:
			if playing and not game_over:
				paused = not paused
				_set_sampled_audio_paused(paused)
				_sync_cursor_visibility()
				queue_redraw()
			else:
				get_tree().quit()
		elif not playing and event.keycode in [KEY_LEFT, KEY_RIGHT]:
			var step := -1 if event.keycode == KEY_LEFT else 1
			_select_language(posmod(LANGUAGES.find(TranslationServer.get_locale()) + step, LANGUAGES.size()))
			get_viewport().set_input_as_handled()
		elif (event.keycode == KEY_P or event.physical_keycode == KEY_P) and playing and not game_over:
			paused = not paused
			_set_sampled_audio_paused(paused)
			_sync_cursor_visibility()
			queue_redraw()
		elif (event.keycode == KEY_Q or event.physical_keycode == KEY_Q) and paused:
			get_tree().quit()
		elif (event.keycode == KEY_R or event.physical_keycode == KEY_R) and (game_over or paused):
			_restart()
		elif (event.keycode == KEY_SPACE or event.keycode == KEY_ENTER) and not playing:
			_begin_game()
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		if not playing:
			var click_pos := get_local_mouse_position()
			if LANGUAGE_BAR.has_point(click_pos):
				_select_language(floori((click_pos.x - LANGUAGE_BAR.position.x) / LANGUAGE_BAR.size.x * LANGUAGES.size()))
				get_viewport().set_input_as_handled()
				return
			_begin_game()


func _begin_game() -> void:
	playing = true
	game_over = false
	first_run = false
	fire_input_locked = true
	_start_wave()
	_sync_cursor_visibility()


func _restart() -> void:
	finale = null
	position = Vector2.ZERO
	scale = Vector2.ONE
	next_gunship_time = 0.0
	next_scout_time = 0.0
	helicopters.clear()
	troopers.clear()
	crates.clear()
	bullets.clear()
	rockets.clear()
	particles.clear()
	crash_sites.clear()
	radio_queue.clear()
	radio_player.stop()
	intercepted = 0
	previous_best_wave = best_wave
	playing = true
	paused = false
	game_over = false
	fire_input_locked = false
	score = 0
	armor = MAX_ARMOR
	wave = 0
	heat = 0.0
	jam_timer = 0.0
	overheat_lock_timer = 0.0
	combo = 0
	elapsed = 0.0
	_start_wave()
	_sync_cursor_visibility()


func _process(delta: float) -> void:
	if paused:
		_set_sampled_audio_paused(true)
		queue_redraw()
		return
	_set_sampled_audio_paused(false)
	landscape.advance(delta)
	if finale != null:
		_update_particles(delta)
		# The remaining aircraft leave the shot while the infantry takes cover.
		for i in range(helicopters.size()-1,-1,-1):
			var aircraft = helicopters[i]
			aircraft.rotor += 23.0*delta
			aircraft.pos.x += aircraft.speed*aircraft.dir*delta
			if aircraft.dying:
				aircraft.vel.y += 240.0*delta
				aircraft.pos.y += aircraft.vel.y*delta
			if aircraft.dying and aircraft.pos.y >= GROUND_Y:
				_mark_crash(aircraft)
			if aircraft.pos.x < -180 or aircraft.pos.x > 1460 or aircraft.pos.y >= GROUND_Y:
				helicopters.remove_at(i)
		_update_troopers(delta)
		_update_rotor_audio(delta)
		finale.advance(self, delta)
		queue_redraw()
		return
	_update_aim(delta)
	_update_particles(delta)
	machinegun_hold = maxf(0.0, machinegun_hold - delta)
	if machinegun_hold <= 0.0 and machinegun_player.playing:
		machinegun_player.stop()
	turret_move_hold = maxf(0.0, turret_move_hold - delta)
	if turret_move_hold <= 0.0 and turret_move_player.playing:
		turret_move_player.stop()
	if rockets.is_empty() and rocket_flight_player.playing:
		rocket_flight_player.stop()
	if not playing or game_over:
		_update_rotor_audio(delta)
		queue_redraw()
		return

	elapsed += delta
	fire_cooldown = maxf(0.0, fire_cooldown - delta)
	muzzle_flash = maxf(0.0, muzzle_flash - delta)
	screen_shake = maxf(0.0, screen_shake - delta * 3.2)
	message_timer = maxf(0.0, message_timer - delta)
	wave_banner = maxf(0.0, wave_banner - delta)
	combo_timer = maxf(0.0, combo_timer - delta)
	overheat_lock_timer = maxf(0.0, overheat_lock_timer - delta)
	if overheat_lock_timer > 0.0:
		heat = 0.0
		jam_timer = 0.0
	if combo_timer <= 0.0:
		combo = 0

	if jam_timer > 0.0:
		jam_timer -= delta
		heat = maxf(0.0, heat - delta * 0.34)
		if jam_timer <= 0.0:
			_play_sound(GUN_CHARGE, -4.0, rng.randf_range(0.96, 1.04))
	else:
		if overheat_lock_timer <= 0.0:
			heat = maxf(0.0, heat - delta * 0.19)
		var wants_fire := Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) or Input.is_key_pressed(KEY_SPACE)
		if fire_input_locked:
			if not wants_fire:
				fire_input_locked = false
			wants_fire = false
		if capture_mode:
			wants_fire = true
			_auto_aim()
		if wants_fire and fire_cooldown <= 0.0:
			_fire()

	_update_wave(delta)
	_update_helicopters(delta)
	_update_troopers(delta)
	_update_crates(delta)
	_update_rockets(delta)
	if game_over:
		queue_redraw()
		return
	_update_bullets(delta)
	_check_assault()
	if not radio_player.playing and not radio_queue.is_empty():
		var side: int = radio_queue.pop_front()
		if _side_count(side) == 3:
			radio_player.stream = RADIO_CALL[side]
			radio_player.play()
	_update_rotor_audio(delta)
	queue_redraw()


func _set_sampled_audio_paused(value: bool) -> void:
	for child in get_children():
		if child is AudioStreamPlayer:
			child.stream_paused = value


func _update_rotor_audio(delta: float) -> void:
	for kind in rotor_players:
		var target_db := -80.0
		for h in helicopters:
			if game_over or h.kind != kind or h.dying:
				continue
			var edge_loss: float = clampf(absf(h.pos.x - VIEW.x * 0.5) / (VIEW.x * 0.5), 0.0, 1.0) * 8.0
			var depth_gain: float = remap(h.scale, 0.62, 1.05, 0.0, 7.0)
			target_db = maxf(target_db, -18.0 + depth_gain - edge_loss)
		var player: AudioStreamPlayer = rotor_players[kind]
		player.volume_db = move_toward(player.volume_db, target_db, delta * 40.0)


func _update_aim(delta: float) -> void:
	var previous_aim := aim_dir
	var target := aim_point
	target.y = minf(target.y, TURRET_PIVOT.y - 55.0)
	var desired := (target - TURRET_PIVOT).normalized()
	if desired.y > -0.08:
		desired.y = -0.08
		desired = desired.normalized()
	# 22% per frame at 60 FPS, scaled so the turret turns equally fast on any display.
	aim_dir = aim_dir.slerp(desired, 1.0 - pow(0.78, delta * 60.0))
	if playing and not game_over and not capture_mode and absf(previous_aim.angle_to(aim_dir)) > 0.048 * delta:
		turret_move_hold = 0.12
		if not turret_move_player.playing:
			turret_move_player.play()


func _auto_aim() -> void:
	var closest_dist := INF
	for h in helicopters:
		if h.dying:
			continue
		var d: float = TURRET_PIVOT.distance_squared_to(h.pos)
		if d < closest_dist:
			closest_dist = d
			aim_point = h.pos


func _start_wave() -> void:
	wave += 1
	if wave > best_wave:
		best_wave = wave
		_save_records()
	crash_sites = crash_sites.filter(func(site): return wave - site.wave < 2)
	gunships_in_wave = 0
	scout_sent = false
	spawn_pending = 5 + wave * 2
	spawn_timer = 0.7
	wave_wait = 0.0
	wave_banner = 2.3
	message = tr("wave_banner") % wave
	message_timer = 2.3


func _update_wave(delta: float) -> void:
	if spawn_pending > 0:
		spawn_timer -= delta
		if spawn_timer <= 0.0:
			var kind := "transport"
			var roll := rng.randf()
			var gunship_chance := minf(0.08 + (wave - 3) * 0.005, 0.12) if wave >= 3 else 0.0
			if roll < gunship_chance:
				var limit := 1 if wave < 7 else 2
				if gunships_in_wave < limit and elapsed >= next_gunship_time and not helicopters.any(func(h): return h.kind == "gunship" and not h.dying):
					kind = "gunship"
					gunships_in_wave += 1
					next_gunship_time = elapsed + GUNSHIP_INTERVAL
			elif wave >= 2 and roll < gunship_chance + SCOUT_CHANCE:
				if not scout_sent and elapsed >= next_scout_time:
					kind = "scout"
					scout_sent = true
					next_scout_time = elapsed + SCOUT_INTERVAL
			elif wave >= 5 and roll > 0.86:
				kind = "heavy"
			var direction := -1 if rng.randf() < 0.5 else 1
			var lane := rng.randi_range(0, 2)
			_spawn_helicopter(kind, direction, lane)
			spawn_pending -= 1
			spawn_timer = maxf(0.55, 1.65 - wave * 0.07) + rng.randf_range(-0.18, 0.25)
	elif helicopters.is_empty() and rockets.is_empty():
		wave_wait += delta
		if wave_wait >= 3.7:
			_start_wave()


func _spawn_helicopter(kind: String, direction: int, lane: int, forced_pos := Vector2.INF) -> void:
	var y_levels := [145.0, 240.0, 338.0]
	var depth_scales := [0.62, 0.82, 1.05]
	var start_x := -130.0 if direction > 0 else 1410.0
	var hp := 4
	var speed := 112.0
	var drops := 1
	match kind:
		"scout":
			hp = 2
			speed = 178.0
		"gunship":
			hp = 6
			speed = 104.0
			drops = 0
		"heavy":
			hp = 8
			speed = 82.0
			drops = 2
	var pos := Vector2(start_x, y_levels[lane] + rng.randf_range(-18.0, 18.0))
	if forced_pos != Vector2.INF:
		pos = forced_pos
	helicopters.append({
		"pos": pos,
		"dir": direction,
		"lane": lane,
		"scale": depth_scales[lane],
		"kind": kind,
		"hp": hp,
		"max_hp": hp,
		"speed": speed * (0.86 + lane * 0.12),
		"drop_timer": rng.randf_range(1.4, 2.7),
		"drops": drops,
		"rotor": rng.randf_range(0.0, TAU),
		"dying": false,
		"vel": Vector2.ZERO,
		"rotation": 0.0,
		"rocket_timer": rng.randf_range(2.4, 4.2),
		"age": 0.0
	})


func _update_helicopters(delta: float) -> void:
	for i in range(helicopters.size() - 1, -1, -1):
		var h = helicopters[i]
		h.age += delta
		h.rotor += delta * (20.0 + h.lane * 4.0)
		if h.dying:
			h.vel.y += 240.0 * delta
			h.pos += h.vel * delta
			h.rotation += delta * h.dir * 1.8
			_emit_smoke(h.pos, 1)
			if h.pos.y >= GROUND_Y - 8.0:
				_mark_crash(h)
				_explode(h.pos, 105.0 * h.scale, 32, false)
				_play_sound(METAL_CRASH, -3.0, rng.randf_range(0.86, 1.03))
				_play_sound(HELICOPTER_FIRE, -7.0, rng.randf_range(0.88, 0.98))
				_kill_troopers_in_radius(h.pos, 105.0 * h.scale)
				# A confirmed kill must never punish the player. The armored
				# emplacement deflects wreckage; only an intact enemy rocket can
				# damage the turret. Crashing helicopters still crush infantry.
				if absf(h.pos.x - TURRET_PIVOT.x) < 105.0:
					screen_shake = maxf(screen_shake, 0.72)
					_show_message(tr("wreck_deflected"), 1.15)
				helicopters.remove_at(i)
			continue

		h.pos.x += h.speed * h.dir * delta
		h.pos.y += sin(h.age * 1.9 + h.lane) * 5.5 * delta
		if h.pos.x < -180.0 or h.pos.x > 1460.0:
			helicopters.remove_at(i)
			continue

		var inside_drop_zone: bool = h.pos.x > 230.0 and h.pos.x < 1050.0
		if h.kind == "gunship":
			h.rocket_timer -= delta
			if inside_drop_zone and h.rocket_timer <= 0.0:
				_spawn_rocket(h.pos, h.scale)
				h.rocket_timer = maxf(1.55, 3.7 - wave * 0.11) + rng.randf_range(-0.3, 0.5)
		elif h.drops > 0:
			h.drop_timer -= delta
			if inside_drop_zone and h.drop_timer <= 0.0:
				var release: Vector2 = h.pos + Vector2(-16.0 * h.dir, 16.0) * h.scale
				if h.kind == "scout":
					var repair := armor < MAX_ARMOR and rng.randf() < REPAIR_CHANCE
					crates.append({"pos": release, "age": 0.0, "rest": 0.0, "repair": repair})
				else:
					_spawn_trooper(release, h.dir)
				h.drops -= 1
				h.drop_timer = rng.randf_range(1.0, 1.75)


func _update_crates(delta: float) -> void:
	for i in range(crates.size() - 1, -1, -1):
		var crate := crates[i]
		crate.age += delta
		if crate.pos.y < INFANTRY_GROUND_Y - 11.0:
			crate.pos.x += sin(crate.age * 1.8) * 10.0 * delta
			crate.pos.y = minf(crate.pos.y + 57.0 * delta, INFANTRY_GROUND_Y - 11.0)
		else:
			crate.rest += delta
			if crate.rest >= CRATE_GROUND_LIFETIME:
				crates.remove_at(i)


func _open_crate(crate: Dictionary) -> void:
	if crate.repair:
		armor = mini(MAX_ARMOR, armor + 1)
		_emit_sparks(crate.pos, 16, Color("#ffce68"))
		_show_message(tr("armor_restored"), 1.8)
	else:
		heat = 0.0
		jam_timer = 0.0
		overheat_lock_timer = OVERHEAT_LOCK_DURATION
		_emit_sparks(crate.pos, 16, Color("#71e7e0"))
		_show_message(tr("cooling_active"), 1.8)
	_play_sound(PERK_AMMO, -4.0, rng.randf_range(0.96, 1.04))


func _spawn_trooper(pos: Vector2, drift: int) -> void:
	troopers.append({
		"pos": pos,
		"vel": Vector2(drift * rng.randf_range(-9.0, 12.0), 35.0),
		"age": 0.0,
		"alive": true,
		"chute": false,
		"chute_cut": false,
		"landed": false,
		"side": 0,
		"rank": 0,
		"phase": rng.randf_range(0.0, TAU),
		"fall_spin": 0.0
	})


func _make_landed_trooper(x: float) -> Dictionary:
	var side := -1 if x < TURRET_PIVOT.x else 1
	return {
		"pos": Vector2(x, INFANTRY_GROUND_Y - 13.0), "vel": Vector2.ZERO, "age": 2.0,
		"alive": true, "chute": false, "chute_cut": false, "landed": true, "side": side,
		"rank": 0, "phase": rng.randf_range(0.0, TAU), "fall_spin": 0.0
	}


func _update_troopers(delta: float) -> void:
	for i in range(troopers.size() - 1, -1, -1):
		var t = troopers[i]
		if t.get("in_finale", false):
			continue
		t.age += delta
		t.phase += delta * 5.0
		if t.landed:
			if not t.alive:
				troopers.remove_at(i)
				continue
			var stop_x: float = TURRET_PIVOT.x + t.side * (76.0 + t.rank * 19.0)
			var dx: float = stop_x - t.pos.x
			if absf(dx) > 3.0:
				t.pos.x += signf(dx) * minf(absf(dx), 34.0 * delta)
			continue

		if t.alive and not t.chute and not t.chute_cut and t.age > 0.34 and t.pos.y < GROUND_Y - 95.0:
			t.chute = true
			t.vel.y = minf(t.vel.y, 58.0)
		if t.chute and t.alive:
			t.vel.y = move_toward(t.vel.y, 66.0, 105.0 * delta)
			t.vel.x += sin(t.phase * 0.45) * 2.0 * delta
		else:
			t.vel.y += 310.0 * delta
			t.fall_spin += delta * 5.0
		t.pos += t.vel * delta
		if t.pos.y >= INFANTRY_GROUND_Y - 11.0:
			t.pos.y = INFANTRY_GROUND_Y - 11.0
			if t.alive and t.chute:
				t.chute = false
				t.landed = true
				t.side = -1 if t.pos.x < TURRET_PIVOT.x else 1
				_compact_flank_ranks(t.side)
				if _side_count(t.side) == 3 and finale == null and not capture_mode and not radio_queue.has(t.side):
					radio_queue.append(t.side)
				_emit_dust(t.pos, 6)
			else:
				_impact_body(t.pos)
				troopers.remove_at(i)


func _compact_flank_ranks(side: int) -> void:
	var flank: Array = []
	for t in troopers:
		if t.landed and t.alive and t.side == side:
			flank.append(t)
	flank.sort_custom(func(a, b): return absf(a.pos.x - TURRET_PIVOT.x) < absf(b.pos.x - TURRET_PIVOT.x))
	for idx in flank.size():
		flank[idx].rank = idx + 1


func _side_count(side: int) -> int:
	var count := 0
	for t in troopers:
		if t.landed and t.alive and t.side == side:
			count += 1
	return count


func _check_assault() -> void:
	if game_over or finale != null:
		return
	var left := []
	var right := []
	for t in troopers:
		if t.landed and t.alive:
			var squad: Array = left if t.side < 0 else right
			squad.append(t)
			if squad.size() == 4:
				finale = AssaultFinale.new(squad, t.side, Vector2(TURRET_PIVOT.x, INFANTRY_GROUND_Y))
				radio_queue.clear()
				radio_player.stop()
				machinegun_player.stop()
				turret_move_player.stop()
				rocket_flight_player.stop()
				muzzle_flash = 0.0
				screen_shake = 0.0
				bullets.clear()
				rockets.clear()
				crates.clear()
				_sync_cursor_visibility()
				return


func _spawn_rocket(pos: Vector2, scale: float) -> void:
	var target := TURRET_PIVOT + Vector2(rng.randf_range(-45.0, 45.0), 6.0)
	var dir := (target - pos).normalized()
	rockets.append({"pos": pos, "vel": dir * (185.0 + wave * 7.0), "rot": dir.angle(), "scale": scale})
	_show_message(tr("rocket_alert"), 1.0)
	_play_sound(MISSILE_ALERT, -3.0, 1.0)
	_play_sound(ROCKET_LAUNCH, -5.0, rng.randf_range(0.96, 1.04))
	if not capture_mode and not rocket_flight_player.playing:
		rocket_flight_player.play()


func _update_rockets(delta: float) -> void:
	for i in range(rockets.size() - 1, -1, -1):
		var r = rockets[i]
		r.pos += r.vel * delta
		_emit_rocket_smoke(r.pos)
		if r.pos.y >= GROUND_Y - 4.0:
			_explode(r.pos, 72.0, 20, false)
			_play_sound(ROCKET_IMPACT, -2.0, rng.randf_range(0.94, 1.05))
			if absf(r.pos.x - TURRET_PIVOT.x) < 95.0:
				_damage_turret(tr("rocket_hit"))
			rockets.remove_at(i)
		elif r.pos.x < -60.0 or r.pos.x > 1340.0:
			rockets.remove_at(i)


func _fire() -> void:
	fire_cooldown = 0.085
	if overheat_lock_timer <= 0.0:
		heat += 0.047
	barrel_side *= -1.0
	muzzle_flash = 0.055
	turret_view.pose(aim_dir, barrel_side, muzzle_flash, heat)
	var muzzle := TURRET_CENTER + turret_view.tip(barrel_side)
	var spread := rng.randf_range(-0.012, 0.012) * (1.0 + heat * 1.7)
	var sight := TURRET_PIVOT + aim_dir * maxf(130.0, aim_point.distance_to(TURRET_PIVOT))
	var dir := muzzle.direction_to(sight).rotated(spread)
	bullets.append({"pos": muzzle, "prev": muzzle, "vel": dir * 1020.0, "life": 1.2, "side": barrel_side})
	_emit_muzzle(muzzle, dir)
	if not capture_mode:
		machinegun_hold = 0.14
		if not machinegun_player.playing:
			machinegun_player.pitch_scale = rng.randf_range(0.96, 1.04)
			machinegun_player.play()
	if heat >= MAX_HEAT and overheat_lock_timer <= 0.0:
		heat = MAX_HEAT
		jam_timer = 1.35
		machinegun_hold = 0.0
		machinegun_player.stop()
		_play_sound(GUN_JAM, -3.0, rng.randf_range(0.96, 1.04))
		_show_message(tr("jammed"), 1.35)


func _update_bullets(delta: float) -> void:
	for i in range(bullets.size() - 1, -1, -1):
		var b = bullets[i]
		b.prev = b.pos
		b.pos += b.vel * delta
		b.life -= delta
		var consumed := false

		for j in range(rockets.size() - 1, -1, -1):
			if _segment_near(b.prev, b.pos, rockets[j].pos, 13.0):
				var hit_pos: Vector2 = rockets[j].pos
				rockets.remove_at(j)
				intercepted += 1
				_explode(hit_pos, 42.0, 12, false)
				_play_sound(ROCKET_IMPACT, -8.0, rng.randf_range(1.08, 1.18))
				_register_score(80)
				consumed = true
				break
		if consumed:
			bullets.remove_at(i)
			continue

		for h in helicopters:
			if h.dying:
				continue
			var radius: float = 39.0 * h.scale
			if _segment_near(b.prev, b.pos, h.pos, radius):
				h.hp -= 1
				_emit_sparks(b.pos, 8)
				_play_sound(hit_sound, -8.0, rng.randf_range(0.85, 1.12))
				if h.hp <= 0:
					_down_helicopter(h)
				else:
					_register_score(20)
				consumed = true
				break
		if consumed:
			bullets.remove_at(i)
			continue

		for j in range(crates.size() - 1, -1, -1):
			var crate := crates[j]
			if _segment_near(b.prev, b.pos, crate.pos, 12.0):
				_open_crate(crate)
				crates.remove_at(j)
				consumed = true
				break
		if consumed:
			bullets.remove_at(i)
			continue

		for t in troopers:
			if not t.alive:
				continue
			# The guns cannot depress far enough to rake the foreground path.
			# Landed troops are removed by falling bodies and helicopter wreckage.
			if t.landed:
				continue
			var canopy := _canopy_center(t.pos, t.phase)
			var stretch := Vector2(1.0, 1.85)
			if t.chute and _segment_near((b.prev - canopy) * stretch, (b.pos - canopy) * stretch, Vector2.ZERO, 24.0):
				t.chute = false
				t.chute_cut = true
				t.vel.y = maxf(t.vel.y, 90.0)
				_emit_cloth(canopy)
				_register_score(25)
				consumed = true
				break
			if _segment_near(b.prev, b.pos, t.pos, 10.0):
				t.alive = false
				t.chute = false
				t.vel += b.vel.normalized() * 95.0
				_register_score(55 if not t.landed else 70)
				_emit_sparks(t.pos, 5, Color(0.66, 0.16, 0.09))
				consumed = true
				break
		if consumed:
			bullets.remove_at(i)
			continue

		if b.life <= 0.0 or b.pos.x < -30.0 or b.pos.x > 1310.0 or b.pos.y < -30.0:
			bullets.remove_at(i)


func _segment_near(a: Vector2, b: Vector2, p: Vector2, radius: float) -> bool:
	var ab := b - a
	var len_sq := ab.length_squared()
	if len_sq <= 0.001:
		return a.distance_squared_to(p) <= radius * radius
	var q := clampf((p - a).dot(ab) / len_sq, 0.0, 1.0)
	return (a + ab * q).distance_squared_to(p) <= radius * radius


func _down_helicopter(h: Dictionary) -> void:
	h.dying = true
	h.vel = Vector2(h.dir * h.speed * 0.42, -30.0)
	h.rotation = 0.0
	h.drops = 0
	_register_score(130 if h.kind == "scout" else (240 if h.kind == "gunship" else 180))
	_explode(h.pos, 34.0 * h.scale, 15, false)
	_play_sound(HELICOPTER_FIRE, -3.0, rng.randf_range(0.94, 1.06))
	screen_shake = maxf(screen_shake, 0.45)


func _register_score(base: int) -> void:
	combo += 1
	combo_timer = 2.1
	var multiplier := 1.0 + minf(combo - 1, 8) * 0.12
	score += int(base * multiplier)
	best_score = maxi(best_score, score)


func _damage_turret(reason: String) -> void:
	if game_over:
		return
	armor -= 1
	screen_shake = 1.0
	_show_message(reason, 1.7)
	_play_sound(alarm_sound, -3.0, 0.72)
	if armor <= 0:
		_end_game(tr("turret_destroyed"))


func _end_game(reason: String) -> void:
	_finish_defense(reason)
	_explode(TURRET_PIVOT, 125.0, 44)
	_play_sound(boom_sound, -1.0, 0.72)


func _finish_defense(reason: String) -> void:
	game_over = true
	message = reason
	message_timer = 999.0
	radio_player.stop()
	radio_queue.clear()
	# Rockets freeze in place on the result screen, so their loop must end here.
	rocket_flight_player.stop()
	_save_records()
	_sync_cursor_visibility()


func _save_records() -> void:
	if capture_mode:
		return
	var records := ConfigFile.new()
	records.load(records_path)
	records.set_value("defense","wave",maxi(best_wave, int(records.get_value("defense","wave",0))))
	records.set_value("defense","score",maxi(best_score, int(records.get_value("defense","score",0))))
	if records.save(records_path) != OK:
		push_warning("Не удалось сохранить рекорд обороны.")


func _exit_tree() -> void:
	if DisplayServer.get_name() != "headless":
		Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	if playing and not game_over:
		_save_records()


func _show_message(text: String, duration: float) -> void:
	message = text
	message_timer = duration


func _kill_troopers_in_radius(pos: Vector2, radius: float) -> void:
	var touched_left := false
	var touched_right := false
	for t in troopers:
		if t.alive and t.pos.distance_to(pos) <= radius:
			if t.landed:
				if t.side < 0:
					touched_left = true
				else:
					touched_right = true
			t.alive = false
			t.chute = false
			t.landed = false
			t.vel = (t.pos - pos).normalized() * 150.0 + Vector2.UP * 95.0
			_register_score(45)
	if touched_left:
		_compact_flank_ranks(-1)
	if touched_right:
		_compact_flank_ranks(1)


func _impact_body(pos: Vector2) -> void:
	_emit_dust(pos, 10)
	var touched_left := false
	var touched_right := false
	for t in troopers:
		if t.landed and t.alive and t.pos.distance_to(pos) < 29.0:
			if t.side < 0:
				touched_left = true
			else:
				touched_right = true
			t.alive = false
			_register_score(85)
	if touched_left:
		_compact_flank_ranks(-1)
	if touched_right:
		_compact_flank_ranks(1)


func _explode(pos: Vector2, radius: float, count: int, play_procedural_sound := true) -> void:
	for i in range(count):
		var angle := rng.randf_range(0.0, TAU)
		var speed := rng.randf_range(radius * 0.5, radius * 2.1)
		var color: Color = [Color(1.0, 0.75, 0.22), Color(0.95, 0.27, 0.08), Color(0.2, 0.18, 0.17)][rng.randi_range(0, 2)]
		particles.append({"pos": pos, "vel": Vector2.from_angle(angle) * speed, "life": rng.randf_range(0.28, 0.8), "max": 0.8, "size": rng.randf_range(2.0, 8.0), "color": color, "gravity": 105.0})
	if play_procedural_sound:
		_play_sound(boom_sound, -5.0, rng.randf_range(0.78, 1.08))


func _emit_sparks(pos: Vector2, count: int, color := Color(1.0, 0.72, 0.25)) -> void:
	for i in range(count):
		particles.append({"pos": pos, "vel": Vector2.from_angle(rng.randf_range(0.0, TAU)) * rng.randf_range(40.0, 150.0), "life": rng.randf_range(0.12, 0.34), "max": 0.34, "size": rng.randf_range(1.2, 3.0), "color": color, "gravity": 130.0})


func _emit_smoke(pos: Vector2, count: int) -> void:
	for i in range(count):
		particles.append({"pos": pos + Vector2(rng.randf_range(-6.0, 6.0), rng.randf_range(-4.0, 4.0)), "vel": Vector2(rng.randf_range(-12.0, 12.0), rng.randf_range(-30.0, -12.0)), "life": rng.randf_range(0.45, 0.9), "max": 0.9, "size": rng.randf_range(4.0, 9.0), "color": Color(0.13, 0.14, 0.15, 0.7), "gravity": -8.0})


func _emit_rocket_smoke(pos: Vector2) -> void:
	if rng.randf() < 0.55:
		particles.append({"pos": pos, "vel": Vector2(rng.randf_range(-8.0, 8.0), rng.randf_range(-8.0, 8.0)), "life": 0.35, "max": 0.35, "size": 4.0, "color": Color(0.55, 0.52, 0.46, 0.55), "gravity": -5.0})


func _emit_dust(pos: Vector2, count: int) -> void:
	for i in range(count):
		particles.append({"pos": pos, "vel": Vector2(rng.randf_range(-45.0, 45.0), rng.randf_range(-40.0, -8.0)), "life": rng.randf_range(0.25, 0.55), "max": 0.55, "size": rng.randf_range(2.0, 6.0), "color": Color(0.56, 0.48, 0.33, 0.6), "gravity": 45.0})


func _emit_cloth(pos: Vector2) -> void:
	for i in range(7):
		particles.append({"pos": pos, "vel": Vector2(rng.randf_range(-65.0, 65.0), rng.randf_range(-20.0, 55.0)), "life": rng.randf_range(0.35, 0.75), "max": 0.75, "size": rng.randf_range(2.0, 5.0), "color": Color(0.77, 0.73, 0.57), "gravity": 70.0})


func _emit_muzzle(pos: Vector2, dir: Vector2) -> void:
	for i in range(4):
		particles.append({"pos": pos, "vel": dir.rotated(rng.randf_range(-0.35, 0.35)) * rng.randf_range(90.0, 180.0), "life": 0.09, "max": 0.09, "size": rng.randf_range(2.0, 4.0), "color": Color(1.0, 0.82, 0.3), "gravity": 0.0})


func _update_particles(delta: float) -> void:
	for i in range(particles.size() - 1, -1, -1):
		var p = particles[i]
		p.life -= delta
		if p.life <= 0.0:
			particles.remove_at(i)
			continue
		p.vel.y += p.gravity * delta
		p.pos += p.vel * delta


func _mark_crash(aircraft: Dictionary) -> void:
	if aircraft.pos.x < -40.0 or aircraft.pos.x > VIEW.x + 40.0:
		return
	var camera := landscape.camera
	var panel: TextureRect = $Valley
	var point := Vector2(aircraft.pos.x, GROUND_Y + 2.0)
	var pixel := (point + Vector2(8, 8)) * VIEW / panel.size
	var direction := camera.project_ray_normal(pixel)
	var origin := camera.project_ray_origin(pixel)
	# Keep each mark on the shore as the valley camera drifts past it.
	var anchor := origin + direction * ((0.1 - origin.y) / direction.y)
	crash_sites.append({"anchor": anchor, "scale": aircraft.scale, "wave": wave, "time": landscape.clock_time})


func _draw_crash_sites() -> void:
	var panel: TextureRect = $Valley
	for site in crash_sites:
		var pixel := landscape.camera.unproject_position(site.anchor)
		var p := pixel * panel.size / VIEW - Vector2(8, 8)
		var size := Vector2(80, 15) * float(site.scale)
		var soot := 0.88 if site.wave == wave else 0.52
		draw_texture_rect(SCORCH, Rect2(p - size * 0.5, size), false, Color(1,1,1,soot))
		var age: float = landscape.clock_time - site.time
		if age >= 5.0:
			continue
		for i in range(9):
			var t := age - i * 0.26
			if t < 0.0 or t >= 2.8:
				continue
			var drift := Vector2(sin(site.anchor.x+i*3.0+t)*3.0+t*t*2.5, -t*13.0)
			draw_circle(p + drift*float(site.scale), (2.5+t*2.8)*float(site.scale), Color(.18,.16,.14,.33*(1.-t/2.8)))


func _draw() -> void:
	var shake := Vector2.ZERO
	if screen_shake > 0.0:
		shake = Vector2(rng.randf_range(-5.0, 5.0), rng.randf_range(-3.0, 3.0)) * screen_shake
	draw_set_transform(shake)
	$Valley.position = shake - Vector2(8, 8)
	_draw_crash_sites()
	for crate in crates:
		if crate.rest == 0.0:
			_draw_parachute(crate.pos, crate.age * 2.0, Color("#ffdc72") if crate.repair else Color("#ffad68"), 0.82)
		draw_texture(REPAIR_CRATE if crate.repair else SUPPLY_CRATE, crate.pos - Vector2(13, 12))
	for t in troopers:
		if not t.get("in_finale", false):
			_draw_trooper(t)
	if finale:
		finale.draw_people(self)
	for h in helicopters:
		_draw_helicopter(h)
	for r in rockets:
		_draw_rocket(r)
	for b in bullets:
		draw_line(b.prev, b.pos, Color(1.0, 0.88, 0.42, 0.92), 2.0)
	for p in particles:
		var alpha: float = clampf(p.life / p.max, 0.0, 1.0)
		var c: Color = p.color
		c.a *= alpha
		draw_circle(p.pos, p.size * (0.55 + (1.0 - alpha) * 0.65), c)
	if finale and finale.time >= AssaultFinale.BLAST:
		finale.draw_wreck(self)
	else:
		_draw_turret()
	draw_set_transform(Vector2.ZERO)
	if finale and not game_over:
		finale.draw_props(self)
		if paused:
			draw_string(font, Vector2(390,575), tr("pause"), HORIZONTAL_ALIGNMENT_CENTER, 500, 26, Color.WHITE)
		return
	_draw_ui()


func _draw_helicopter(h: Dictionary) -> void:
	var scale_factor: float = h.scale
	draw_set_transform(h.pos, h.rotation, Vector2(h.dir * scale_factor, scale_factor))
	var art: Dictionary = HELICOPTER_ART[h.kind]
	draw_texture(art.body, Vector2(-104, -48))
	var phase: float = h.rotor
	_draw_main_rotor(art.hub, art.span, phase)
	if h.kind == "heavy":
		_draw_main_rotor(Vector2(27, -31), 43.0, -phase + 1.4)
	else:
		var tail: Vector2 = art.tail
		for blade in range(3):
			var tip := Vector2.from_angle(phase * 1.8 + TAU * blade / 3.0) * 9.0
			draw_line(tail, tail + tip, Color("#424e4c"), 2.3)
			draw_line(tail + tip * 0.72, tail + tip, Color("#b7ad91"), 1.6)
		draw_circle(tail, 2.1, Color("#888c7a"))
	if h.hp < h.max_hp and not h.dying:
		var drift := fposmod(float(h.age) * 12.0, 6.0)
		for i in range(3):
			var offset := drift + 6.0 * i
			draw_circle(Vector2(-20 - offset, -15 - offset * 0.48), 3.0 + offset * 0.2, Color(0.12, 0.13, 0.13, 0.5 - offset * 0.024))
	draw_set_transform(Vector2.ZERO)


func _draw_main_rotor(hub: Vector2, span: float, phase: float) -> void:
	draw_line(hub - Vector2(span, 0), hub + Vector2(span, 0), Color(0.22, 0.26, 0.26, 0.28), 2.0)
	for blade in range(3):
		var angle := phase + blade * TAU / 3.0
		var tip := Vector2(cos(angle) * span, sin(angle) * 2.5)
		draw_line(hub, hub + tip, Color("#394342"), 2.0)
		draw_line(hub + tip * 0.88, hub + tip, Color("#a49d83"), 1.6)
	draw_circle(hub, 2.2, Color("#878b7f"))


func _canopy_center(pos: Vector2, phase: float) -> Vector2:
	return pos + Vector2(3.0 * sin(phase * 0.55), -39.0)


func _draw_parachute(pos: Vector2, phase: float, tint := Color.WHITE, span := 1.0) -> void:
	var center := _canopy_center(pos, phase)
	var size := Vector2(50, 26) * span
	for x in [-23, -16, -6, 6, 16, 23]:
		var edge := center + Vector2(x, 10) * span
		draw_line(edge, pos + Vector2(signi(x) * 5, -6), Color("#ccc9ae"), 1.0, true)
	draw_texture_rect(CANOPY, Rect2(center - size * 0.5, size), false, tint)


func _draw_trooper(t: Dictionary) -> void:
	if t.chute:
		_draw_parachute(t.pos, t.phase)
	var facing := 1.0
	var stride := 0.0
	if t.landed:
		facing = -float(t.side)
		var goal: float = TURRET_PIVOT.x + t.side * (76.0 + t.rank * 19.0)
		if absf(goal - t.pos.x) > 3.0:
			stride = sin(t.phase * 1.9) * 4.0
	var rotation_angle := 0.0
	if not t.alive or t.get("chute_cut", false):
		rotation_angle = t.fall_spin
	draw_set_transform(t.pos, rotation_angle, Vector2(facing, 1))
	for side: int in [-1, 1]:
		var step_x := stride * side
		var boot := Vector2(side * 3.5 + step_x, 11.0 - maxf(0.0, step_x * 0.52))
		if t.chute:
			boot += Vector2(side, -2.0 + side)
		draw_line(Vector2(side * 2.5, 3), boot, Color("#47503f"), 3.7)
		draw_line(boot - Vector2(1, 0), boot + Vector2(2.4, 0), Color("#273431"), 2.8)
	draw_texture(JUMPER, Vector2(-10, -15))
	for side: int in [-1, 1]:
		var hand := Vector2(side * 6, -8 if t.chute else 1)
		draw_line(Vector2(side * 4, -3), hand, Color("#687455"), 3.2)
		draw_circle(hand, 1.4, Color("#c3a180"))
	if t.landed and t.alive:
		draw_line(Vector2(1, 1), Vector2(11, -1), Color("#303938"), 2)
	draw_set_transform(Vector2.ZERO)


func _draw_rocket(r: Dictionary) -> void:
	draw_set_transform(r.pos, r.rot, Vector2(r.scale, r.scale))
	draw_colored_polygon(PackedVector2Array([Vector2(13.0, 0.0), Vector2(-8.0, -4.0), Vector2(-12.0, 0.0), Vector2(-8.0, 4.0)]), Color("#d6d0bd"))
	draw_colored_polygon(PackedVector2Array([Vector2(-8.0, -4.0), Vector2(-16.0, -8.0), Vector2(-13.0, 0.0)]), Color("#963f2d"))
	draw_circle(Vector2(-14.0, 0.0), 4.0, Color(1.0, 0.55, 0.16))
	draw_set_transform(Vector2.ZERO)


func _draw_turret() -> void:
	draw_set_transform(Vector2.ZERO)
	draw_texture(CUPOLA, TURRET_PIVOT - Vector2(90, 63))
	turret_view.pose(aim_dir, barrel_side, muzzle_flash, heat)
	draw_texture(turret_view.get_texture(), TURRET_CENTER - turret_view.FRAME_SIZE * 0.5)
	if muzzle_flash > 0.0:
		var muzzle := TURRET_CENTER + turret_view.tip(barrel_side)
		draw_set_transform(muzzle, aim_dir.angle())
		draw_colored_polygon(PackedVector2Array([Vector2(0,-2), Vector2(8,-5), Vector2(6,-2), Vector2(24,0), Vector2(7,3), Vector2(9,5), Vector2(0,2)]), Color("#ffbf56"))
		draw_line(Vector2.ZERO, Vector2(15,0), Color("#fff1ad"), 2.5)
		draw_set_transform(Vector2.ZERO)


func _draw_ui() -> void:
	var left_count := 0
	var right_count := 0
	for t in troopers:
		if t.landed and t.alive:
			if t.side < 0:
				left_count += 1
			else:
				right_count += 1
	# top translucent HUD strip
	draw_rect(Rect2(0.0, 0.0, VIEW.x, 72.0), Color(0.025, 0.04, 0.055, 0.76))
	draw_string(font, Vector2(28.0, 34.0), tr("score") % score, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 20, Color("#e4d9b0"))
	draw_string(font, Vector2(28.0, 58.0), tr("wave") % wave, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 16, Color("#9eaa98"))
	draw_string(font, Vector2(1040.0, 34.0), tr("armor"), HORIZONTAL_ALIGNMENT_LEFT, -1.0, 16, Color("#9eaa98"))
	for i in range(MAX_ARMOR):
		var c := Color("#b85b3f") if i < armor else Color(0.2, 0.22, 0.21, 0.7)
		draw_rect(Rect2(1110.0 + i * 38.0, 19.0, 28.0, 16.0), c)
	var heat_locked := overheat_lock_timer > 0.0
	var heat_label := tr("lock") % overheat_lock_timer if heat_locked else tr("heat")
	draw_string(font, Vector2(1040.0, 59.0), heat_label, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 14, Color("#88e7df") if heat_locked else Color("#9eaa98"))
	draw_rect(Rect2(1125.0, 47.0, 104.0, 12.0), Color(0.08, 0.1, 0.1, 0.9))
	var heat_fill := overheat_lock_timer / OVERHEAT_LOCK_DURATION if heat_locked else heat
	var heat_color := Color("#55d8d2") if heat_locked else (Color("#d6aa4f") if heat < 0.78 else Color("#db4b32"))
	draw_rect(Rect2(1127.0, 49.0, 100.0 * heat_fill, 8.0), heat_color)
	# assault counters live near the ground and point inward.
	draw_rect(Rect2(42, INFANTRY_GROUND_Y-62, 168, 24), Color(.05,.08,.09,.69))
	draw_rect(Rect2(1077, INFANTRY_GROUND_Y-62, 118, 24), Color(.05,.08,.09,.69))
	draw_string(font, Vector2(50.0, INFANTRY_GROUND_Y - 44.0), tr("left_flank") % left_count, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 16, Color("#d4c79d"))
	draw_string(font, Vector2(1085.0, INFANTRY_GROUND_Y - 44.0), tr("right_flank") % right_count, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 16, Color("#d4c79d"))
	if combo >= 2 and combo_timer > 0.0:
		draw_string(font, Vector2(540.0, 98.0), tr("streak") % combo, HORIZONTAL_ALIGNMENT_CENTER, 200.0, 21, Color("#f0bb52"))
	if message_timer > 0.0 and playing and not game_over:
		draw_string(font, Vector2(390.0, 134.0), message, HORIZONTAL_ALIGNMENT_CENTER, 500.0, 23, Color("#f1d6a0"))
	if playing and not game_over and wave_banner > 0.0 and previous_best_wave > 0 and wave == previous_best_wave + 1:
		draw_string(font, Vector2(390, 50), tr("record") % wave, HORIZONTAL_ALIGNMENT_CENTER, 500, 22, Color("#ffda83"))
	if not playing:
		_draw_title_panel()
	elif paused:
		draw_rect(Rect2(0.0, 0.0, VIEW.x, VIEW.y), Color(0.0, 0.0, 0.0, 0.56))
		draw_string(font, Vector2(390.0, 325.0), tr("pause"), HORIZONTAL_ALIGNMENT_CENTER, 500.0, 42, Color.WHITE)
		var vol_text := tr("sound_muted") if (sound_muted or master_volume <= 0.001) else "%d%%" % roundi(master_volume * 100.0)
		draw_string(font, Vector2(240.0, 372.0), tr("sound_status") % vol_text, HORIZONTAL_ALIGNMENT_CENTER, 800.0, 19, Color("#e4d6aa"))
		draw_string(font, Vector2(200.0, 410.0), tr("pause_controls"), HORIZONTAL_ALIGNMENT_CENTER, 880.0, 18, Color("#c3c8b6"))
	elif game_over:
		draw_rect(Rect2(0.0, 0.0, VIEW.x, VIEW.y), Color(0.08, 0.015, 0.01, 0.58))
		draw_string(font, Vector2(140.0, 280.0), message, HORIZONTAL_ALIGNMENT_CENTER, 1000.0, 38, Color("#f0c4a3"))
		draw_string(font, Vector2(390.0, 334.0), tr("final_score") % [score, best_score], HORIZONTAL_ALIGNMENT_CENTER, 500.0, 22, Color("#e1d4b4"))
		draw_string(font, Vector2(220, 374), tr("final_stats") % [wave, intercepted, best_wave], HORIZONTAL_ALIGNMENT_CENTER, 840, 21, Color("#e1d4b4"))
		draw_string(font, Vector2(390.0, 431.0), tr("restart"), HORIZONTAL_ALIGNMENT_CENTER, 500.0, 20, Color("#aeb8a7"))
	# crosshair
	if playing and not paused and not game_over:
		var c := Color(0.93, 0.79, 0.48, 0.8)
		draw_arc(aim_point, 12.0, 0.0, TAU, 20, c, 1.5)
		draw_line(aim_point + Vector2(-19.0, 0.0), aim_point + Vector2(-7.0, 0.0), c, 1.5)
		draw_line(aim_point + Vector2(19.0, 0.0), aim_point + Vector2(7.0, 0.0), c, 1.5)
		draw_line(aim_point + Vector2(0.0, -19.0), aim_point + Vector2(0.0, -7.0), c, 1.5)
		draw_line(aim_point + Vector2(0.0, 19.0), aim_point + Vector2(0.0, 7.0), c, 1.5)


func _draw_title_panel() -> void:
	draw_rect(Rect2(240.0, 132.0, 800.0, 401.0), Color(0.025, 0.04, 0.045, 0.88))
	draw_rect(Rect2(248.0, 140.0, 784.0, 385.0), Color(0.16, 0.19, 0.17, 0.25), false, 2.0)
	draw_string(font, Vector2(290.0, 211.0), "SKY TURRET", HORIZONTAL_ALIGNMENT_CENTER, 700.0, 54, Color("#e4d6aa"))
	draw_string(font, Vector2(290.0, 247.0), "ROTORFALL", HORIZONTAL_ALIGNMENT_CENTER, 700.0, 21, Color("#a4583f"))
	var width := LANGUAGE_BAR.size.x / LANGUAGES.size()
	for i in LANGUAGES.size():
		var tab := Rect2(LANGUAGE_BAR.position + Vector2(i * width, 0), Vector2(width, LANGUAGE_BAR.size.y))
		var selected: bool = LANGUAGES[i] == TranslationServer.get_locale()
		draw_rect(tab, Color("#555541") if selected else Color("#28312e"))
		if selected:
			draw_rect(Rect2(tab.position + Vector2(0, tab.size.y - 2), Vector2(width, 2)), Color("#e0c37c"))
		draw_string(font, tab.position + Vector2(0, 25), LANGUAGE_NAMES[i], HORIZONTAL_ALIGNMENT_CENTER, width, 18, Color("#f0dfb4") if selected else Color("#c3c8b6"))
	draw_string(font, Vector2(260, 347), tr("briefing"), HORIZONTAL_ALIGNMENT_CENTER, 760, 18, Color("#c3c8b6"))
	draw_string(font, Vector2(260, 381), tr("tactics"), HORIZONTAL_ALIGNMENT_CENTER, 760, 18, Color("#c3c8b6"))
	draw_string(font, Vector2(260, 431), tr("controls"), HORIZONTAL_ALIGNMENT_CENTER, 760, 19, Color("#e0c37c"))
	draw_string(font, Vector2(260, 487), tr("start"), HORIZONTAL_ALIGNMENT_CENTER, 760, 22, Color("#f0dfb4"))

class_name AudioManagerV2
extends Node

signal settings_changed(bgm_muted: bool, sfx_muted: bool, bgm_volume: float, sfx_volume: float)

const DEFAULT_SETTINGS_PATH: String = "user://audio_settings_v2.cfg"
const SFX_POOL_SIZE: int = 12
const BGM_BASE_GAIN: float = 0.52
const SFX_BASE_GAIN: float = 0.88
const SILENT_DB: float = -80.0

# C-major pentatonic scale steps (C, D, E, G, A, C+, D+, E+) for joyous rising combo hits
const PENTATONIC_SEMITONES: Array[int] = [0, 2, 4, 7, 9, 12, 14, 16]
const PENTATONIC_HIGH_CAP: Array[int] = [12, 14, 16, 19]

const BGM_PATHS: Dictionary = {
	"prep": "res://assets/audio/bgm_prep.ogg",
	"battle": "res://assets/audio/bgm_battle.ogg",
}

const SFX_PATHS: Dictionary = {
	"wood_place": "res://assets/audio/sfx_wood_place.ogg",
	"rotate_click": "res://assets/audio/sfx_rotate_click.wav",
	"fusion_link": "res://assets/audio/sfx_fusion_link.wav",
	"fusion_legend": "res://assets/audio/sfx_fusion_legend.wav",
	"combo_hit": "res://assets/audio/sfx_combo_hit.ogg",
	"crit_hammer": "res://assets/audio/sfx_crit_hammer.ogg",
	"customer_warn": "res://assets/audio/sfx_customer_warn.ogg",
	"shield_block": "res://assets/audio/sfx_shield_block.ogg",
	"shield_break": "res://assets/audio/sfx_shield_break.ogg",
	"coin": "res://assets/audio/sfx_coin.ogg",
	"victory": "res://assets/audio/sfx_victory.ogg",
	"defeat": "res://assets/audio/sfx_defeat.ogg",
	"pouch_expand": "res://assets/audio/sfx_pouch_expand.ogg",
	"ui_click": "res://assets/audio/sfx_ui_click.wav",
	"error": "res://assets/audio/sfx_error.wav",
}

const SFX_EXTRA_VARIANTS: Dictionary = {
	"wood_place": ["res://assets/audio/sfx_wood_place_2.ogg"],
	"coin": ["res://assets/audio/sfx_coin_2.ogg"],
	"combo_hit": ["res://assets/audio/sfx_combo_hit_2.ogg", "res://assets/audio/sfx_combo_hit_3.ogg"],
	"crit_hammer": ["res://assets/audio/sfx_crit_hammer_2.ogg"],
}

const SFX_COOLDOWN_MSEC: Dictionary = {
	"combo_hit": 42,
	"crit_hammer": 55,
	"coin": 55,
	"customer_warn": 180,
	"shield_block": 65,
	"shield_break": 120,
	"wood_place": 35,
	"rotate_click": 30,
	"ui_click": 28,
	"error": 120,
}

var settings_path: String = DEFAULT_SETTINGS_PATH
var bgm_muted: bool = false
var sfx_muted: bool = false
var bgm_volume: float = 0.78
var sfx_volume: float = 0.90

var _bgm_streams: Dictionary = {} # String -> AudioStream
var _sfx_streams: Dictionary = {} # String -> Array[AudioStream]
var _bgm_players: Array[AudioStreamPlayer] = []
var _sfx_players: Array[AudioStreamPlayer] = []
var _sfx_cursor: int = 0

var _active_bgm_idx: int = 0
var _current_bgm_key: String = ""
var _bgm_weights: Array[float] = [0.0, 0.0]
var _fade_active: bool = false
var _fade_elapsed: float = 0.0
var _fade_duration: float = 0.55
var _fade_from_idx: int = -1
var _fade_to_idx: int = 0

var _last_play_msec: Dictionary = {} # String -> int
var _initialized: bool = false


func _ready() -> void:
	ensure_initialized()


func ensure_initialized() -> void:
	if _initialized:
		return
	_initialized = true
	_load_all_streams()
	_build_players()
	load_settings()
	_apply_bgm_volumes()


func _load_all_streams() -> void:
	for key_v: Variant in BGM_PATHS.keys():
		var key: String = str(key_v)
		var path: String = str(BGM_PATHS[key])
		if ResourceLoader.exists(path):
			var res: Resource = ResourceLoader.load(path)
			var stream: AudioStream = res as AudioStream
			if stream != null:
				if stream is AudioStreamOggVorbis:
					(stream as AudioStreamOggVorbis).loop = true
				_bgm_streams[key] = stream

	for key_v: Variant in SFX_PATHS.keys():
		var key: String = str(key_v)
		var variants: Array[AudioStream] = []
		var paths_to_load: Array[String] = [str(SFX_PATHS[key])]
		if SFX_EXTRA_VARIANTS.has(key):
			var extras: Array = SFX_EXTRA_VARIANTS[key] as Array
			for ep: Variant in extras:
				paths_to_load.append(str(ep))
		for p: String in paths_to_load:
			if ResourceLoader.exists(p):
				var res: Resource = ResourceLoader.load(p)
				var stream: AudioStream = res as AudioStream
				if stream != null:
					variants.append(stream)
		if not variants.is_empty():
			_sfx_streams[key] = variants


func _build_players() -> void:
	_bgm_players.clear()
	for i: int in range(2):
		var p := AudioStreamPlayer.new()
		p.name = "BgmPlayer_%d" % i
		p.volume_db = SILENT_DB
		add_child(p)
		_bgm_players.append(p)

	_sfx_players.clear()
	for i: int in range(SFX_POOL_SIZE):
		var sp := AudioStreamPlayer.new()
		sp.name = "SfxPlayer_%d" % i
		sp.volume_db = SILENT_DB
		add_child(sp)
		_sfx_players.append(sp)


func _process(delta: float) -> void:
	if not _fade_active:
		return
	_fade_elapsed += delta
	var t: float = clampf(_fade_elapsed / maxf(0.05, _fade_duration), 0.0, 1.0)
	# Equal-power smooth crossfade so total perceived loudness stays steady
	var smooth_t: float = t * t * (3.0 - 2.0 * t)
	var in_w: float = sin(smooth_t * PI * 0.5)
	var out_w: float = cos(smooth_t * PI * 0.5)

	if _fade_to_idx >= 0 and _fade_to_idx < _bgm_weights.size():
		_bgm_weights[_fade_to_idx] = in_w
	if _fade_from_idx >= 0 and _fade_from_idx < _bgm_weights.size() and _fade_from_idx != _fade_to_idx:
		_bgm_weights[_fade_from_idx] = out_w

	_apply_bgm_volumes()

	if t >= 1.0:
		_fade_active = false
		if _fade_from_idx >= 0 and _fade_from_idx < _bgm_players.size() and _fade_from_idx != _fade_to_idx:
			_bgm_weights[_fade_from_idx] = 0.0
			_bgm_players[_fade_from_idx].stop()
		if _fade_to_idx >= 0 and _fade_to_idx < _bgm_weights.size():
			_bgm_weights[_fade_to_idx] = 1.0
		_apply_bgm_volumes()


# --- BGM Playback & Beat-Locked Crossfade ---

func play_bgm(track_key: String, fade_sec: float = 0.55, sync_beat: bool = true) -> void:
	ensure_initialized()
	if not _bgm_streams.has(track_key):
		return
	var stream: AudioStream = _bgm_streams[track_key] as AudioStream
	if stream == null:
		return

	if _current_bgm_key == track_key and _bgm_players[_active_bgm_idx].playing:
		return

	var prev_idx: int = _active_bgm_idx
	var prev_player: AudioStreamPlayer = _bgm_players[prev_idx]
	var prev_playing: bool = prev_player.playing and not _current_bgm_key.is_empty()

	var next_idx: int = (1 - prev_idx) if prev_playing else prev_idx
	var next_player: AudioStreamPlayer = _bgm_players[next_idx]

	var start_pos: float = 0.0
	if sync_beat and prev_playing:
		var stream_len: float = stream.get_length()
		if stream_len > 0.5:
			start_pos = fposmod(prev_player.get_playback_position(), stream_len)

	next_player.stream = stream
	next_player.pitch_scale = 1.0
	_active_bgm_idx = next_idx
	_current_bgm_key = track_key

	if fade_sec <= 0.02 or not prev_playing:
		if prev_playing and prev_idx != next_idx:
			prev_player.stop()
			_bgm_weights[prev_idx] = 0.0
		_bgm_weights[next_idx] = 1.0
		_fade_active = false
		_apply_bgm_volumes()
		if next_player.is_inside_tree():
			next_player.play(start_pos)
	else:
		_fade_from_idx = prev_idx
		_fade_to_idx = next_idx
		_fade_duration = maxf(0.08, fade_sec)
		_fade_elapsed = 0.0
		_fade_active = true
		_bgm_weights[next_idx] = 0.001
		_apply_bgm_volumes()
		if next_player.is_inside_tree():
			next_player.play(start_pos)


func play_prep_bgm(fade_sec: float = 0.60) -> void:
	play_bgm("prep", fade_sec, false)


func play_battle_bgm(fade_sec: float = 0.45) -> void:
	play_bgm("battle", fade_sec, false)


func stop_bgm(fade_sec: float = 0.35) -> void:
	ensure_initialized()
	if _bgm_players.is_empty():
		return
	_current_bgm_key = ""
	if fade_sec <= 0.02:
		_fade_active = false
		for i: int in range(_bgm_players.size()):
			_bgm_players[i].stop()
			_bgm_weights[i] = 0.0
	else:
		_fade_from_idx = _active_bgm_idx
		_fade_to_idx = -1
		_fade_duration = maxf(0.08, fade_sec)
		_fade_elapsed = 0.0
		_fade_active = true


func get_current_bgm_key() -> String:
	return _current_bgm_key


func _apply_bgm_volumes() -> void:
	for i: int in range(_bgm_players.size()):
		var p: AudioStreamPlayer = _bgm_players[i]
		var w: float = _bgm_weights[i]
		if bgm_muted or bgm_volume <= 0.001 or w <= 0.001:
			p.volume_db = SILENT_DB
		else:
			var lin: float = clampf(bgm_volume * BGM_BASE_GAIN * w, 0.0001, 1.0)
			p.volume_db = linear_to_db(lin)


# --- SFX Pool & Semantic Game Sound API ---

static func get_pentatonic_pitch(combo_index: int) -> float:
	var idx: int = maxi(0, combo_index)
	var semitones: int = 0
	if idx < PENTATONIC_SEMITONES.size():
		semitones = PENTATONIC_SEMITONES[idx]
	else:
		var high_idx: int = (idx - PENTATONIC_SEMITONES.size()) % PENTATONIC_HIGH_CAP.size()
		semitones = PENTATONIC_HIGH_CAP[high_idx]
	return pow(2.0, float(semitones) / 12.0)


func play_sfx(sfx_key: String, gain_scale: float = 1.0, pitch_scale: float = 1.0, pitch_jitter: float = 0.0) -> bool:
	ensure_initialized()
	if sfx_muted or sfx_volume <= 0.001:
		return false
	if not _sfx_streams.has(sfx_key):
		return false

	var now_ms: int = Time.get_ticks_msec()
	var cd_ms: int = int(SFX_COOLDOWN_MSEC.get(sfx_key, 0))
	if cd_ms > 0 and _last_play_msec.has(sfx_key):
		var prev_ms: int = int(_last_play_msec[sfx_key])
		if now_ms - prev_ms < cd_ms:
			return false
	_last_play_msec[sfx_key] = now_ms

	var pool_list: Array = _sfx_streams[sfx_key] as Array
	if pool_list.is_empty() or _sfx_players.is_empty():
		return false
	var stream: AudioStream = pool_list[randi() % pool_list.size()] as AudioStream
	if stream == null:
		return false

	var player: AudioStreamPlayer = _pick_sfx_player()
	var final_pitch: float = pitch_scale
	if pitch_jitter > 0.0:
		final_pitch *= randf_range(1.0 - pitch_jitter, 1.0 + pitch_jitter)

	var lin: float = clampf(sfx_volume * SFX_BASE_GAIN * gain_scale, 0.0001, 1.2)
	player.stream = stream
	player.pitch_scale = clampf(final_pitch, 0.5, 2.6)
	player.volume_db = linear_to_db(lin)
	if player.is_inside_tree():
		player.play()
	return true


func _pick_sfx_player() -> AudioStreamPlayer:
	for i: int in range(_sfx_players.size()):
		var idx: int = (_sfx_cursor + i) % _sfx_players.size()
		if not _sfx_players[idx].playing:
			_sfx_cursor = (idx + 1) % _sfx_players.size()
			return _sfx_players[idx]
	var fallback: AudioStreamPlayer = _sfx_players[_sfx_cursor]
	_sfx_cursor = (_sfx_cursor + 1) % _sfx_players.size()
	return fallback


func play_wood_place() -> void:
	play_sfx("wood_place", 0.96, 1.0, 0.04)


func play_rotate_click() -> void:
	play_sfx("rotate_click", 0.90, 1.0, 0.03)


func play_fusion_link() -> void:
	play_sfx("fusion_link", 0.95, 1.0, 0.015)


func play_fusion_legend() -> void:
	play_sfx("fusion_legend", 1.05, 1.0, 0.0)


func play_combo_hit(combo_count: int) -> void:
	# Organic recorded Foley impact with subtle rising energy (avoids harsh high-pitched synth beeps!)
	var energy: float = clampf(float(maxi(0, combo_count - 1)) / 18.0, 0.0, 1.0)
	var pitch: float = lerpf(0.95, 1.24, energy)
	play_sfx("combo_hit", 0.90, pitch, 0.05)


func play_crit_hammer(combo_count: int = 1) -> void:
	var pitch: float = lerpf(0.94, 1.08, clampf(float(combo_count) / 14.0, 0.0, 1.0))
	play_sfx("crit_hammer", 1.05, pitch, 0.04)


func play_customer_warn() -> void:
	play_sfx("customer_warn", 0.92, 1.0, 0.02)


func play_shield_block() -> void:
	play_sfx("shield_block", 0.90, 1.0, 0.03)


func play_shield_break() -> void:
	play_sfx("shield_break", 1.00, 1.0, 0.02)


func play_coin() -> void:
	play_sfx("coin", 0.92, 1.0, 0.04)


func play_victory() -> void:
	play_sfx("victory", 1.02, 1.0, 0.0)


func play_defeat() -> void:
	play_sfx("defeat", 0.96, 1.0, 0.0)


func play_pouch_expand() -> void:
	play_sfx("pouch_expand", 0.98, 1.0, 0.02)


func play_ui_click() -> void:
	play_sfx("ui_click", 0.78, 1.0, 0.03)


func play_error() -> void:
	play_sfx("error", 0.86, 1.0, 0.02)


# --- Independent BGM / SFX Controls & Persistence ---

func set_bgm_muted(muted: bool, persist: bool = true) -> void:
	bgm_muted = muted
	_apply_bgm_volumes()
	if persist:
		save_settings()
	settings_changed.emit(bgm_muted, sfx_muted, bgm_volume, sfx_volume)


func set_sfx_muted(muted: bool, persist: bool = true) -> void:
	sfx_muted = muted
	if persist:
		save_settings()
	settings_changed.emit(bgm_muted, sfx_muted, bgm_volume, sfx_volume)


func toggle_bgm_muted() -> bool:
	set_bgm_muted(not bgm_muted, true)
	return bgm_muted


func toggle_sfx_muted() -> bool:
	set_sfx_muted(not sfx_muted, true)
	return sfx_muted


func set_bgm_volume(vol: float, persist: bool = true) -> void:
	bgm_volume = clampf(vol, 0.0, 1.0)
	_apply_bgm_volumes()
	if persist:
		save_settings()
	settings_changed.emit(bgm_muted, sfx_muted, bgm_volume, sfx_volume)


func set_sfx_volume(vol: float, persist: bool = true) -> void:
	sfx_volume = clampf(vol, 0.0, 1.0)
	if persist:
		save_settings()
	settings_changed.emit(bgm_muted, sfx_muted, bgm_volume, sfx_volume)


func save_settings(path_override: String = "") -> Error:
	var target: String = settings_path if path_override.is_empty() else path_override
	var cfg := ConfigFile.new()
	cfg.set_value("audio", "bgm_muted", bgm_muted)
	cfg.set_value("audio", "sfx_muted", sfx_muted)
	cfg.set_value("audio", "bgm_volume", bgm_volume)
	cfg.set_value("audio", "sfx_volume", sfx_volume)
	return cfg.save(target)


func load_settings(path_override: String = "") -> Error:
	var target: String = settings_path if path_override.is_empty() else path_override
	var cfg := ConfigFile.new()
	var err: Error = cfg.load(target)
	if err != OK:
		return err
	var raw_bgm_m: Variant = cfg.get_value("audio", "bgm_muted", bgm_muted)
	var raw_sfx_m: Variant = cfg.get_value("audio", "sfx_muted", sfx_muted)
	var raw_bgm_v: Variant = cfg.get_value("audio", "bgm_volume", bgm_volume)
	var raw_sfx_v: Variant = cfg.get_value("audio", "sfx_volume", sfx_volume)
	bgm_muted = bool(raw_bgm_m)
	sfx_muted = bool(raw_sfx_m)
	bgm_volume = clampf(float(raw_bgm_v), 0.0, 1.0)
	sfx_volume = clampf(float(raw_sfx_v), 0.0, 1.0)
	_apply_bgm_volumes()
	settings_changed.emit(bgm_muted, sfx_muted, bgm_volume, sfx_volume)
	return OK


static func get_all_audio_paths() -> Array[String]:
	var paths: Array[String] = []
	for p_v: Variant in BGM_PATHS.values():
		paths.append(str(p_v))
	for p_v: Variant in SFX_PATHS.values():
		paths.append(str(p_v))
	return paths

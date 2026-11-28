extends Node
## Analytics (autoload "Analytics"): an independent interface for gameplay events. Nothing leaves the device:
## events go to a small local ring buffer (user://analytics.jsonl, newest 3000) and local counters that allow
## D1/D3/D7/D30 retention, session length, runs per session, depth, card popularity, death reasons, tutorial
## completion and ad interaction to be computed on this device (summary()). A remote provider can be attached later
## with set_provider(callable) — only after the privacy policy, Data safety form and consent flow are updated.
## No personal data: no advertising ID, no account, no device identifiers, no free text.

const LOG_PATH := "user://analytics.jsonl"
const STATE_PATH := "user://analytics_state.json"
const MAX_LINES := 3000
const EVENTS := ["session_start", "session_end", "run_start", "run_end", "depth_reached", "death_reason", "upgrade_selected",
	"evolution_unlocked", "boss_encountered", "boss_defeated", "tutorial_completed", "daily_quest_completed", "ad_offered",
	"ad_completed", "revive_used", "purchase_completed", "game_error"]

var enabled := true
var provider := Callable()        # func(event: String, params: Dictionary) for a future remote SDK
var state := {}
var session_t0 := 0
var session_runs := 0
var _buffer: PackedStringArray = []
var _dirty := false

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if G.get_meta("test", false):
		enabled = false
	_load_state()
	if FileAccess.file_exists(LOG_PATH):
		var txt := FileAccess.get_file_as_string(LOG_PATH)
		_buffer = txt.split("\n", false)
		if _buffer.size() > MAX_LINES:
			_buffer = _buffer.slice(_buffer.size() - MAX_LINES)
	start_session()

func set_provider(cb: Callable) -> void:
	provider = cb

func today() -> String:
	return Time.get_date_string_from_system()

func _load_state() -> void:
	state = {}
	if FileAccess.file_exists(STATE_PATH):
		var d = JSON.parse_string(FileAccess.get_file_as_string(STATE_PATH))
		if d is Dictionary:
			state = d
	if not state.has("first_day"):
		state["first_day"] = today()
	for k in ["days", "sessions", "session_secs", "runs", "depth_sum", "cards", "deaths", "ads_offered", "ads_completed",
			"tutorial_done", "quests_done", "bosses", "evolutions", "purchases", "errors"]:
		if not state.has(k):
			state[k] = [] if k == "days" else ({} if k in ["cards", "deaths"] else 0)

func _save_state() -> void:
	if not enabled or G.test_no_save:
		return
	var f := FileAccess.open(STATE_PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(state))

func start_session() -> void:
	session_t0 = Time.get_ticks_msec()
	session_runs = 0
	var d := today()
	var days: Array = state.days
	if not days.has(d):
		days.append(d)
		if days.size() > 120:
			days.remove_at(0)
	state.sessions = int(state.sessions) + 1
	event("session_start", {})

func end_session() -> void:
	var secs := (Time.get_ticks_msec() - session_t0) / 1000
	state.session_secs = int(state.session_secs) + secs
	event("session_end", {"secs": secs, "runs": session_runs})
	flush()

func event(name: String, params: Dictionary = {}) -> void:
	## Records one event. Unknown names are still recorded but flagged (keeps the schema honest in tests).
	match name:
		"run_start":
			session_runs += 1
			state.runs = int(state.runs) + 1
		"run_end":
			state.depth_sum = int(state.depth_sum) + int(params.get("depth", 0))
		"upgrade_selected":
			var c: Dictionary = state.cards
			var id := String(params.get("id", ""))
			c[id] = int(c.get(id, 0)) + 1
		"death_reason":
			var dr: Dictionary = state.deaths
			var why := String(params.get("reason", "line"))
			dr[why] = int(dr.get(why, 0)) + 1
		"ad_offered":
			state.ads_offered = int(state.ads_offered) + 1
		"ad_completed":
			state.ads_completed = int(state.ads_completed) + 1
		"tutorial_completed":
			state.tutorial_done = 1
		"daily_quest_completed":
			state.quests_done = int(state.quests_done) + 1
		"boss_defeated":
			state.bosses = int(state.bosses) + 1
		"evolution_unlocked":
			state.evolutions = int(state.evolutions) + 1
		"purchase_completed":
			state.purchases = int(state.purchases) + 1
		"game_error":
			state.errors = int(state.errors) + 1
	var rec := {"e": name, "t": int(Time.get_unix_time_from_system()), "p": params}
	if not EVENTS.has(name):
		rec["unknown"] = true
	_buffer.append(JSON.stringify(rec))
	if _buffer.size() > MAX_LINES:
		_buffer = _buffer.slice(_buffer.size() - MAX_LINES)
	_dirty = true
	if provider.is_valid():
		provider.call(name, params)

func flush() -> void:
	if not enabled or not _dirty or G.test_no_save:
		return
	_dirty = false
	var f := FileAccess.open(LOG_PATH, FileAccess.WRITE)
	if f:
		f.store_string("\n".join(_buffer))
	_save_state()

func retention(day_n: int) -> bool:
	## Was the game opened again `day_n` days after the first day (D1/D3/D7/D30 for this device)?
	var first := Time.get_unix_time_from_datetime_string(String(state.first_day) + "T00:00:00")
	var want := Time.get_date_string_from_unix_time(first + day_n * 86400)
	return Array(state.days).has(want)

func summary() -> Dictionary:
	var runs := maxi(1, int(state.runs))
	return {
		"first_day": state.first_day, "active_days": Array(state.days).size(),
		"d1": retention(1), "d3": retention(3), "d7": retention(7), "d30": retention(30),
		"sessions": state.sessions, "avg_session_secs": int(state.session_secs) / maxi(1, int(state.sessions)),
		"runs": state.runs, "runs_per_session": float(state.runs) / maxf(1.0, float(state.sessions)),
		"avg_depth": float(state.depth_sum) / float(runs), "cards": state.cards, "deaths": state.deaths,
		"tutorial_done": state.tutorial_done, "ads_offered": state.ads_offered, "ads_completed": state.ads_completed,
		"quests_done": state.quests_done, "bosses": state.bosses, "evolutions": state.evolutions,
	}

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_WM_CLOSE_REQUEST:
		end_session()
	elif what == NOTIFICATION_APPLICATION_RESUMED:
		start_session()

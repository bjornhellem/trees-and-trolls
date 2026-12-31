extends Node
## Fighter data, saved settings and command line options.
const PROTOCOL := 6
const MAX_PLAYERS := 4
const MODES := ["Free-for-all", "Trees vs Trolls", "Duel", "Every fighter"]
const PATH := "user://settings.cfg"

var fighters: Array = []
var args := {}
var player_name := "Player"
var fighter := 0
var mode := 0
var camp := 0             # trolls or trees, in "Every fighter"
var size := 4
var map := 0              # 0 is a new one every match
var sens := 1.0
var last_ip := ""
var volume := 0.8
var shake := 0.6          # 0 turns every camera movement off
var sway := 1.0           # head movement: bob, leaning and landing. 0 is off
var stick := 1.0
var rumble := true
var news := true          # look for a new version when the game starts
var gfx := 3              # the graphics slider, see gfx.gd
var fps_show := false
var fps_max := 120        # 40, 60 or 120
var pad := false          # the last input came from a controller

func _ready() -> void:
	fighters = JSON.parse_string(FileAccess.get_file_as_string("res://data/fighters.json"))
	for a in OS.get_cmdline_user_args():
		var s := a.trim_prefix("--")
		args[s.get_slice("=", 0)] = s.get_slice("=", 1) if "=" in s else "1"
	var c := ConfigFile.new()
	if not headless(): gfx = Gfx.guess()
	if not args.has("fresh") and c.load(PATH) == OK:
		player_name = clean(str(c.get_value("g", "name", player_name)), 16)
		fighter = clampi(int(c.get_value("g", "fighter", 0)), 0, fighters.size() - 1)
		mode = clampi(int(c.get_value("g", "mode", 0)), 0, MODES.size() - 1)
		camp = clampi(int(c.get_value("g", "camp", 0)), 0, 1)
		size = clampi(int(c.get_value("g", "size", 4)), 2, MAX_PLAYERS)
		map = pick(int(c.get_value("g", "map", 0)))
		sens = clampf(float(c.get_value("g", "sens", 1.0)), 0.1, 4.0)
		last_ip = str(c.get_value("g", "ip", ""))
		volume = clampf(float(c.get_value("g", "volume", volume)), 0, 1)
		shake = clampf(float(c.get_value("g", "shake", shake)), 0, 1)
		sway = clampf(float(c.get_value("g", "sway", sway)), 0, 1)
		stick = clampf(float(c.get_value("g", "stick", stick)), 0.2, 3)
		rumble = bool(c.get_value("g", "rumble", true))
		gfx = clampi(int(c.get_value("g", "gfx", Gfx.guess())), 0, 4)
		fps_show = bool(c.get_value("g", "fps", false))
		fps_max = int(c.get_value("g", "limit", 120))
		if fps_max not in [40, 60, 120]: fps_max = 120
		news = bool(c.get_value("g", "news", true))
	if args.has("name"): player_name = clean(args.name, 16)
	if args.has("fighter"): fighter = clampi(int(args.fighter), 0, fighters.size() - 1)
	if args.has("mode"): mode = clampi(int(args.mode), 0, MODES.size() - 1)
	if args.has("camp"): camp = clampi(int(args.camp), 0, 1)
	if args.has("map"): map = pick(int(args.map))
	if args.has("plain"): gfx = 0
	if args.has("gfx"): gfx = clampi(int(args.gfx), 0, 4)
	Gfx.pace()
	Gfx.use.call_deferred(gfx, get_tree())
	if args.has("size"): size = clampi(int(args.size), 2, MAX_PLAYERS)

func pick(m: int) -> int:
	return m if m in Arena.PICK else 0

func save() -> void:
	if args.has("fresh"):
		return
	var c := ConfigFile.new()
	for kv in [["name", player_name], ["fighter", fighter], ["mode", mode], ["camp", camp], ["size", size], ["map", map], ["sens", sens], ["ip", last_ip],
			["volume", volume], ["shake", shake], ["sway", sway], ["stick", stick], ["rumble", rumble], ["gfx", gfx], ["fps", fps_show], ["limit", fps_max], ["news", news]]:
		c.set_value("g", kv[0], kv[1])
	c.save(PATH)

func headless() -> bool:
	return DisplayServer.get_name() == "headless"

## Names come from other computers: drop control characters and limit the length.
static func clean(s: String, n: int) -> String:
	var out := ""
	for ch in s:
		if ch.unicode_at(0) >= 32 and ch.unicode_at(0) != 127:
			out += ch
	out = out.strip_edges().left(n)
	return out if out != "" else "Player"

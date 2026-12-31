extends Node
## Updates the game from inside the game: finds the newest release on GitHub, downloads it, checks it, puts it in
## place of this one and starts it. What happens is written to user://update.log.
const REPO := "bjornhellem/trees-and-trolls"
const PAGE := "https://github.com/%s/releases/latest" % REPO
const FOLDER := ".trees-and-trolls-update"      # beside the Mac app while it is being replaced
const FRESH := ".new.exe"                       # beside the Windows game while it is being replaced
signal changed
var busy := false
var found := {}            # version, url, size, sha, notes: set when there is something newer
var said := ""             # what to tell the player
var checked := false
var http: HTTPRequest = null

func _ready() -> void:
	process_mode = PROCESS_MODE_ALWAYS
	if Cfg.args.has("updated"): clean_up()

func version() -> String:
	return "0.0.0" if Cfg.args.has("update-test") else str(ProjectSettings.get_setting("application/config/version"))

## Only the built game can replace itself.
func possible() -> bool:
	return OS.has_feature("template") and OS.get_name() in ["macOS", "Windows"]

func tell(s: String) -> void:
	said = s
	if s != "": note(s)
	changed.emit()

func note(s: String) -> void:
	print("update: ", s)
	var old := FileAccess.get_file_as_string("user://update.log") if FileAccess.file_exists("user://update.log") else ""
	var f := FileAccess.open("user://update.log", FileAccess.WRITE)
	if f: f.store_string(old.right(8000) + "%s  %s\n" % [Time.get_datetime_string_from_system(), s])

# --- finding a new version ----------------------------------------------------
static func newer(a: String, b: String) -> bool:
	var x := a.split(".")
	var y := b.split(".")
	for i in 3:
		var p := int(x[i]) if i < x.size() else 0
		var q := int(y[i]) if i < y.size() else 0
		if p != q: return p > q
	return false

## Picks what we need out of GitHub's answer. Empty when something is missing or looks wrong.
static func read(text: String, asset: String, from: String) -> Dictionary:
	var d = JSON.parse_string(text)
	if not d is Dictionary or not d.get("assets") is Array: return {}
	var tag := str(d.get("tag_name", "")).trim_prefix("v")
	var right := RegEx.create_from_string("^\\d{1,4}\\.\\d{1,4}\\.\\d{1,4}$")
	if right.search(tag) == null: return {}
	for a in d.assets:
		if not a is Dictionary or str(a.get("name", "")) != asset: continue
		var sha := str(a.get("digest", "")).trim_prefix("sha256:").to_lower()
		var url := str(a.get("browser_download_url", ""))
		if sha.length() != 64 or not sha.is_valid_hex_number() or not url.begins_with(from): return {}
		return {version = tag, url = url, size = int(a.get("size", 0)), sha = sha, notes = Cfg.clean(str(d.get("body", "")).replace("\r", "").replace("\n", " "), 400) if d.get("body") else ""}
	return {}

## Tests may use a server on this computer instead; nothing else is accepted.
func source() -> Array:
	var own := str(Cfg.args.get("update-from", ""))
	if own.begins_with("http://127.0.0.1:"): return [own + "/latest.json", own + "/"]
	return ["https://api.github.com/repos/%s/releases/latest" % REPO, "https://github.com/%s/releases/download/" % REPO]

func ask(url: String, file := "") -> Array:
	http = HTTPRequest.new()
	http.use_threads = true
	http.max_redirects = 8
	http.timeout = 0.0 if file else 15.0
	http.download_file = file
	add_child(http)
	var out := [HTTPRequest.RESULT_CANT_CONNECT, 0, PackedStringArray(), PackedByteArray()]
	if http.request(url, ["User-Agent: TreesAndTrolls", "Accept: application/vnd.github+json" if file == "" else "Accept: application/octet-stream"]) == OK:
		out = await http.request_completed
	http.queue_free()
	http = null
	return out

func check() -> void:
	if busy: return
	busy = true
	found = {}
	tell("Looking for a new version...")
	var from := source()
	var r: Array = await ask(from[0])
	busy = false
	checked = true
	if r[0] != HTTPRequest.RESULT_SUCCESS or r[1] != 200:
		tell("Could not look for updates. Check the internet connection and try again.")
		return
	var d := read(r[3].get_string_from_utf8(), "TreesAndTrolls-%s.zip" % ("mac" if OS.get_name() == "macOS" else "windows"), from[1])
	if d.is_empty(): tell("The newest version could not be read. It can be downloaded from the web page.")
	elif newer(d.version, version()):
		found = d
		tell("Version %s is ready to download (%d MB)." % [d.version, ceili(d.size / 1000000.0)])
	else: tell("You have the newest version, %s." % version())

# --- installing it --------------------------------------------------------------
func progress() -> float:
	return clampf(http.get_downloaded_bytes() / maxf(1, found.size), 0, 1) if busy and http and not found.is_empty() else -1.0

func cancel() -> void:
	if http and progress() >= 0:
		http.cancel_request()
		http.request_completed.emit(-1, 0, PackedStringArray(), PackedByteArray())

func install() -> void:
	if busy or found.is_empty(): return
	if not possible():
		tell("This copy runs from the source code. Get the new version with git instead.")
		return
	var why := place_problem()
	if why:
		tell(why)
		return
	busy = true
	tell("Downloading version %s..." % found.version)
	var zip := OS.get_user_data_dir() + "/update.zip"
	watch()
	var r: Array = await ask(found.url, zip)
	var ok: bool = r[0] == HTTPRequest.RESULT_SUCCESS and r[1] == 200
	if ok and FileAccess.get_sha256(zip) != found.sha:
		ok = false
		r[0] = -2
	if ok:
		tell("Installing...")
		await get_tree().create_timer(0.2).timeout
		why = install_mac(zip) if OS.get_name() == "macOS" else install_windows(zip)
	else: why = "The download was stopped. Nothing was changed." if r[0] == -1 else "The download was damaged. Nothing was changed; please try again." if r[0] == -2 else "The download failed. Nothing was changed; please try again."
	DirAccess.remove_absolute(zip)
	busy = false
	if why: tell(why)
	else:
		note("restarting")
		get_tree().quit()

## Gives up when nothing has arrived for half a minute.
func watch() -> void:
	var last := -1.0
	var quiet := 0.0
	while busy and (http == null or quiet < 30):
		await get_tree().create_timer(1.0).timeout
		var now := progress()
		quiet = quiet + 1 if now == last else 0.0
		last = now
		if now < 0 and quiet > 2: return
	cancel()

func app() -> String:       # the Mac app we are inside
	return OS.get_executable_path().get_base_dir().get_base_dir().get_base_dir()

func place_problem() -> String:
	var home := (app() if OS.get_name() == "macOS" else OS.get_executable_path()).get_base_dir()
	if "/AppTranslocation/" in home: return "Move the game to the Applications folder first, then open it from there and update again."
	var probe := home.path_join(".trees-and-trolls-test")
	var f := FileAccess.open(probe, FileAccess.WRITE)
	if f == null: return "The game may not change files in the folder it is in. Move it to another folder, or download the new version from the web page."
	f.close()
	DirAccess.remove_absolute(probe)
	return ""

func start(program: String, words: Array) -> bool:
	var all: Array = (["--headless"] if Cfg.headless() else []) + ["--"] + words
	return OS.create_process(program, all) > 0

## The app may be moved while it runs, so the new one simply takes its place.
func install_mac(zip: String) -> String:
	var here := app()
	var temp := here.get_base_dir().path_join(FOLDER)
	OS.execute("/bin/rm", ["-rf", temp])
	if DirAccess.make_dir_recursive_absolute(temp) != OK: return "Could not make room for the new version. Nothing was changed."
	var fresh := temp.path_join("Trees and Trolls.app")
	if OS.execute("/usr/bin/ditto", ["-x", "-k", zip, temp]) != 0 or OS.execute("/usr/bin/codesign", ["--verify", "--deep", "--strict", fresh]) != 0:
		OS.execute("/bin/rm", ["-rf", temp])
		return "The new version could not be unpacked. Nothing was changed."
	var old := temp.path_join("old.app")
	if DirAccess.rename_absolute(here, old) != OK: return "The game could not be replaced. Nothing was changed."
	if DirAccess.rename_absolute(fresh, here) != OK:
		DirAccess.rename_absolute(old, here)
		return "The game could not be replaced. Nothing was changed."
	note("replaced by version " + found.version)
	if Cfg.headless(): start(here + "/Contents/MacOS/" + OS.get_executable_path().get_file(), ["--updated"])
	else: OS.create_process("/usr/bin/open", ["-n", here, "--args", "--", "--updated"])
	return ""

## A running game cannot be overwritten on Windows: the new one is started beside it, and takes its place when we have quit.
func install_windows(zip: String) -> String:
	var here := OS.get_executable_path()
	var fresh := here.get_basename() + FRESH
	var z := ZIPReader.new()
	if z.open(zip) != OK: return "The new version could not be unpacked. Nothing was changed."
	var data := z.read_file("TreesAndTrolls.exe")
	z.close()
	var f := FileAccess.open(fresh, FileAccess.WRITE)
	if data.size() < 1000000 or f == null or not f.store_buffer(data): return "The new version could not be unpacked. Nothing was changed."
	f.close()
	if not start(fresh, ["--finish-update"]):
		DirAccess.remove_absolute(fresh)
		return "The new version could not be started. Nothing was changed."
	return ""

func finishing() -> bool:
	return Cfg.args.has("finish-update") and OS.get_name() == "Windows" and OS.get_executable_path().ends_with(FRESH)

## Runs in the new game, started as "<name>.new.exe": waits for the old one to close, then copies itself over it.
func finish() -> void:
	var me := OS.get_executable_path()
	var target := me.trim_suffix(FRESH) + ".exe"
	var old := target + ".old"
	DirAccess.remove_absolute(old)
	for i in 120:
		if DirAccess.rename_absolute(target, old) == OK: break
		await get_tree().create_timer(0.5).timeout
	if FileAccess.file_exists(target):
		note("the old game did not close; nothing was changed")
		start(target, [])
	else:
		if DirAccess.copy_absolute(me, target) != OK or FileAccess.get_sha256(me) != FileAccess.get_sha256(target):
			DirAccess.remove_absolute(target)
			DirAccess.rename_absolute(old, target)
			note("could not copy the new game; the old one is back")
			start(target, [])
		else:
			note("replaced by version " + version())
			start(target, ["--updated"])
	get_tree().quit()

## The first start after an update.
func clean_up() -> void:
	said = "Updated to version %s." % version()
	note(said)
	await get_tree().create_timer(3.0).timeout
	if OS.get_name() == "macOS" and app().ends_with(".app"): OS.execute("/bin/rm", ["-rf", app().get_base_dir().path_join(FOLDER)])
	elif OS.get_name() == "Windows":
		var me := OS.get_executable_path()
		for i in 20:
			for extra in [me + ".old", me.get_basename() + FRESH]:
				if FileAccess.file_exists(extra): DirAccess.remove_absolute(extra)
			if not FileAccess.file_exists(me + ".old") and not FileAccess.file_exists(me.get_basename() + FRESH): break
			await get_tree().create_timer(0.5).timeout
	note("cleaned up")

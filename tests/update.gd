extends Node
var bad := 0
## Checks how the updater reads versions and GitHub's answers.
func ok(what: String, good: bool) -> void:
	print("ok  " if good else "FAIL  ", what)
	if not good: bad = 1
func _ready() -> void:
	var U = Updater
	ok("0.10.0 is newer than 0.9.9", U.newer("0.10.0", "0.9.9") and not U.newer("0.9.9", "0.10.0") and not U.newer("0.7.0", "0.7.0"))
	var from := "https://github.com/x/releases/download/"
	var sha := "ab".repeat(32)
	var make := func(tag, url, digest, name_ := "a.zip"): return JSON.stringify({tag_name = tag, body = "Hello\nthere", assets = [{name = "b.zip"}, {name = name_, size = 5, digest = digest, browser_download_url = url}]})
	var d: Dictionary = U.read(make.call("v1.2.3", from + "a.zip", "sha256:" + sha), "a.zip", from)
	ok("a release is read", d.get("version") == "1.2.3" and d.sha == sha and d.size == 5 and d.notes == "Hello there")
	ok("other addresses are refused", U.read(make.call("v1.2.3", "https://evil.example/a.zip", "sha256:" + sha), "a.zip", from).is_empty())
	ok("a missing checksum is refused", U.read(make.call("v1.2.3", from + "a.zip", ""), "a.zip", from).is_empty())
	ok("odd versions are refused", U.read(make.call("v1.2.3/../x", from + "a.zip", "sha256:" + sha), "a.zip", from).is_empty())
	ok("a missing file and nonsense are refused", U.read(make.call("v1.2.3", from, "sha256:" + sha, "c.zip"), "a.zip", from).is_empty() and U.read("not json", "a.zip", from).is_empty() and U.read("[]", "a.zip", from).is_empty())
	var all: Array = Net.everyone(PackedStringArray(["192.168.68.54", "127.0.0.1", "fe80::1", "169.254.3.4"]))
	ok("games are looked for on large and small networks", "192.168.68.255" in all and "192.168.71.255" in all and all.size() == 4)
	ok("source copies do not replace themselves", not U.possible())
	get_tree().quit(bad)

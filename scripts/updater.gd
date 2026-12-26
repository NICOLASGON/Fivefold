extends Node
## Keeps the game up to date from the GitHub releases of its repository.
## Registered as the "Updater" autoload.
##
## At launch, asks the GitHub API for the latest published release (neither a
## draft nor a pre-release) and compares its tag ("v1.2.3") with
## `config/version`. If it is newer, the start screen says so (see
## update_banner.gd) and the player starts the installation:
##   1. the archive of the platform is downloaded to user://update, then its
##      size and its SHA-256 are checked against what the API announces;
##   2. the new version is made ready next to the old one (suffix ".new"): the
##      application out of the .zip on macOS, the executable out of the .zip
##      on Windows, the binary out of the .tar.gz on Linux;
##   3. the two are swapped (the old one takes the suffix ".old", deleted at
##      the next launch), then the game starts again.
##
## The swap is always followed by a stop: the game reads its resources by the
## path of its package, which is the new version as soon as the swap is done.
## So it only happens on the start screen. If the player went into a match or
## a lobby during the download, the version stays ready (READY): it is
## installed when they ask for it back on the start screen, or when the game
## closes.
##
## When the game can't replace itself (protected folder, macOS application
## still where it was downloaded, archive missing from the release, run from
## the editor), the banner opens the page of the release in the browser
## instead.
##
## The archives expected are those of tools/export.sh:
## Fivefold-<version>-macos.zip, Fivefold-<version>-windows.zip and
## Fivefold-<version>-linux.tar.gz.
##
## Options (after "--"):
##   --no-update             no check
##   --update-version=x.y.z  the version supposed installed (tests; forces the
##                           check from the editor or without a display)
##   --update-now            starts the installation without waiting for the
##                           click (tests)

## The state or the message changed (the progress is read when needed, see progress()).
signal changed

enum State { IDLE, CHECKING, AVAILABLE, DOWNLOADING, INSTALLING, READY, RESTARTING }

const REPO := "NICOLASGON/fps"
const LATEST_URL := "https://api.github.com/repos/%s/releases/latest"
const WORK_DIR := "user://update"
## Mozilla's trusted roots, used when those of the system fail: see _trust().
const CA_BUNDLE := "res://assets/certs/ca-bundle.crt"
const ARCHIVES := {"macOS": "-macos.zip", "Windows": "-windows.zip", "Linux": "-linux.tar.gz"}

var state := State.IDLE
## Version installed.
var current := ""
## Version of the latest release, when it is newer.
var latest := ""
## Page of that release.
var page_url := ""
## Last failure, shown by the banner.
var error := ""
## "Plus tard": the banner stays hidden until the next launch.
var dismissed := false
## The start screen is shown: the game can start again without interrupting anything.
var menu_open := false

var _asset := {}  # archive of the platform: name, url, size, sha256
var _manual := false  # the game can't replace itself: the banner sends to the page of the release
var _auto := false  # --update-now
var _target := ""  # what the update replaces: the .app on macOS, the executable elsewhere
var _bundled_roots := false  # the roots of the system were not enough: requests use CA_BUNDLE
var _check: HTTPRequest
var _download: HTTPRequest
var _thread: Thread


func _ready() -> void:
	# A download started on the start screen goes on behind the pause menu.
	process_mode = Node.PROCESS_MODE_ALWAYS
	current = str(ProjectSettings.get_setting("application/config/version", "0"))
	var off := false
	var forced := false
	for arg in OS.get_cmdline_user_args():
		if arg == "--no-update":
			off = true
		elif arg.begins_with("--update-version="):
			current = arg.get_slice("=", 1)
			forced = true
		elif arg == "--update-now":
			_auto = true
	_target = _find_target()
	if not _clean_up() and _target != "":
		# On Windows the old version may still be running for a moment after the restart.
		get_tree().create_timer(5.0).timeout.connect(func() -> void: remove_tree(sibling(_target, "old")))
	if not off and (forced or not (OS.has_feature("editor") or DisplayServer.get_name() == "headless")):
		check()


func _exit_tree() -> void:
	if _thread != null:
		_thread.wait_to_finish()
		_thread = null
	if state == State.READY:
		swap(_target)  # ready, but the game closes before the restart: it is the one the next launch runs


# --- Check ---------------------------------------------------------------------

## Asks GitHub; goes to AVAILABLE if the latest release is newer than the version installed.
func check() -> void:
	if state != State.IDLE:
		return
	_check = HTTPRequest.new()
	_check.timeout = 15.0
	_trust(_check)
	add_child(_check)
	_check.request_completed.connect(_on_checked)
	if _check.request(LATEST_URL % REPO, _headers(PackedStringArray(["Accept: application/vnd.github+json"]))) != OK:
		_check.queue_free()
		_check = null
		return
	_enter(State.CHECKING)


func _on_checked(result: int, code: int, _response_headers: PackedStringArray, body: PackedByteArray) -> void:
	_check.queue_free()
	_check = null
	state = State.IDLE
	if _retry_with_bundled_roots(result):
		check()
		return
	var data: Variant = null
	if result == HTTPRequest.RESULT_SUCCESS and code == 200:
		data = JSON.parse_string(body.get_string_from_utf8())
	if not data is Dictionary:
		# Offline, too many requests for the API, no release yet: the game starts as usual.
		print("[update] no check (result %d, HTTP code %d)" % [result, code])
		changed.emit()
		return
	var release: Dictionary = data
	var tag := _text(release, "tag_name")
	if not is_newer(tag, current):
		print("[update] version %s is up to date (latest release: %s)" % [current, tag])
		changed.emit()
		return
	latest = tag.trim_prefix("v")
	page_url = _text(release, "html_url")
	if not page_url.begins_with("https://github.com/"):
		page_url = "https://github.com/%s/releases/latest" % REPO
	_asset = _pick_asset(release.get("assets"))
	_manual = _asset.is_empty() or not _can_replace()
	print("[update] version %s available (installed: %s)%s" % [latest, current, "; to install by hand" if _manual else ""])
	_enter(State.AVAILABLE)
	if _auto:
		install()


## True if the version `candidate` is strictly newer than `reference` ("v1.10.0" > "1.9.3").
static func is_newer(candidate: String, reference: String) -> bool:
	var a := _numbers(candidate)
	var b := _numbers(reference)
	if a.is_empty():
		return false
	for i in maxi(a.size(), b.size()):
		var x := a[i] if i < a.size() else 0
		var y := b[i] if i < b.size() else 0
		if x != y:
			return x > y
	return false


## "v1.2.3-beta+7" gives [1, 2, 3]; a tag that is not a version gives [].
static func _numbers(version: String) -> Array[int]:
	var out: Array[int] = []
	var core := version.strip_edges().trim_prefix("v").get_slice("-", 0).get_slice("+", 0)
	for part in core.split(".", false):
		if not part.is_valid_int():
			return []
		out.append(part.to_int())
	return out


## The archive of the release for this platform, or {} if it is not there.
func _pick_asset(assets: Variant) -> Dictionary:
	var suffix := str(ARCHIVES.get(OS.get_name(), ""))
	if suffix == "" or not assets is Array:
		return {}
	for entry: Variant in assets:
		if not entry is Dictionary:
			continue
		var asset: Dictionary = entry
		var file := _text(asset, "name").get_file()
		var url := _text(asset, "browser_download_url")
		var size: Variant = asset.get("size")
		if file.ends_with(suffix) and url.begins_with("https://github.com/%s/releases/download/" % REPO):
			return {"name": file, "url": url, "size": int(size) if size is float or size is int else 0,
				"sha256": _text(asset, "digest").trim_prefix("sha256:")}
	return {}


# --- Download and installation ---------------------------------------------------

## True if the game can replace itself; otherwise install() opens the page of the release.
func can_install() -> bool:
	return not _manual


## Downloads, then installs the version announced (or opens its page if the game can't replace itself).
func install() -> void:
	if state != State.AVAILABLE:
		return
	if _manual:
		open_page()
		return
	error = ""
	_start_download()


func _start_download() -> void:
	var dir := ProjectSettings.globalize_path(WORK_DIR)
	remove_tree(dir)
	DirAccess.make_dir_recursive_absolute(dir)
	_download = HTTPRequest.new()
	_download.use_threads = true
	_trust(_download)
	_download.download_chunk_size = 1 << 20
	_download.download_file = dir.path_join(str(_asset.name))
	add_child(_download)
	_download.request_completed.connect(_on_downloaded)
	if _download.request(str(_asset.url), _headers()) != OK:
		_stop_download()
		error = "Téléchargement impossible"
	else:
		state = State.DOWNLOADING
	changed.emit()


## How far the download is, from 0 to 1.
func progress() -> float:
	if _download == null or int(_asset.get("size", 0)) <= 0:
		return 0.0
	return clampf(float(_download.get_downloaded_bytes()) / float(_asset.size), 0.0, 1.0)


## Size of the archive, in megabytes.
func megabytes() -> float:
	return float(_asset.get("size", 0)) / 1048576.0


func cancel() -> void:
	if state != State.DOWNLOADING:
		return
	_stop_download()
	remove_tree(ProjectSettings.globalize_path(WORK_DIR))
	_enter(State.AVAILABLE)


func _stop_download() -> void:
	if _download != null:
		_download.cancel_request()
		_download.queue_free()
		_download = null


func _on_downloaded(result: int, code: int, _response_headers: PackedStringArray, _body: PackedByteArray) -> void:
	var archive := _download.download_file
	_stop_download()
	if _retry_with_bundled_roots(result):
		_start_download()
		return
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		print("[update] download interrupted (result %d, HTTP code %d)" % [result, code])
		remove_tree(ProjectSettings.globalize_path(WORK_DIR))
		error = "Téléchargement interrompu"
		_enter(State.AVAILABLE)
		return
	_enter(State.INSTALLING)
	# Checked, extracted and copied off the main thread: several seconds for an archive of 100 MB.
	_thread = Thread.new()
	_thread.start(_prepare_in_thread.bind(archive, _target, int(_asset.size), str(_asset.sha256), OS.get_name()))


func _prepare_in_thread(archive: String, target: String, size: int, sha256: String, platform: String) -> void:
	_on_prepared.call_deferred(prepare(archive, target, size, sha256, platform))


func _on_prepared(err: String) -> void:
	_thread.wait_to_finish()
	_thread = null
	remove_tree(ProjectSettings.globalize_path(WORK_DIR))
	if err != "":
		_give_up(err)
	elif menu_open:
		apply()
	else:
		_enter(State.READY)


## Swaps the old version for the one that is ready, then starts the game again.
func apply() -> void:
	if state != State.INSTALLING and state != State.READY:
		return
	var err := swap(_target)
	if err != "":
		_give_up(err)
		return
	print("[update] version %s installed, starting again" % latest)
	_enter(State.RESTARTING)
	var args := _relaunch_args()
	if OS.get_name() == "Linux":
		# The engine finds its executable through /proc/self/exe, which follows
		# the renamed file: its own restart would run the old version, now
		# ".old". So the new one is started from here, by the path noted at launch.
		OS.create_process(_target, args)
	else:
		OS.set_restart_on_exit(true, args)
	get_tree().quit()


## What to start the game again with, as it was started, without the test
## options of the update. On Linux, the whole command line: the options of the
## engine (OpenGL renderer, no display...) are not among those it hands back
## to scripts, and the restart would lose them.
func _relaunch_args() -> PackedStringArray:
	var args := PackedStringArray()
	var file := FileAccess.open("/proc/self/cmdline", FileAccess.READ) if OS.get_name() == "Linux" else null
	if file != null:
		var raw := file.get_buffer(1 << 16)  # arguments ended by a zero byte, the executable first
		file.close()
		var start := 0
		var index := 0
		for i in raw.size():
			if raw[i] != 0:
				continue
			var arg := raw.slice(start, i).get_string_from_utf8()
			if index > 0 and not arg.begins_with("--update-"):
				args.append(arg)
			index += 1
			start = i + 1
		if index > 0:
			return args
	for arg in OS.get_cmdline_user_args():
		if not arg.begins_with("--update-"):
			args.append(arg)
	if not args.is_empty():
		args.insert(0, "--")
	return args


## No installation on this machine: from now on the banner sends to the page of the release.
func _give_up(err: String) -> void:
	print("[update] no installation: %s" % err)
	remove_tree(sibling(_target, "new"))
	error = err
	_manual = true
	_enter(State.AVAILABLE)


func open_page() -> void:
	if page_url != "":
		OS.shell_open(page_url)


## "Plus tard": hides the banner until the next launch.
func dismiss() -> void:
	dismissed = true
	changed.emit()


## True if the start screen is to show the banner.
func wants_banner() -> bool:
	return not dismissed and state >= State.AVAILABLE


func _enter(next: State) -> void:
	state = next
	changed.emit()


func _headers(extra := PackedStringArray()) -> PackedStringArray:
	var headers := PackedStringArray(["User-Agent: Fivefold/%s" % current])  # the GitHub API requires one
	headers.append_array(extra)
	return headers


## Trusted roots of a request: those of the system, unless they already
## failed. Windows installs many roots only when its own APIs first need them;
## Godot reads only those already there and then refuses GitHub's certificate.
## The system comes first: it alone knows the root of an antivirus or of a
## company proxy that inspects the traffic.
func _trust(request: HTTPRequest) -> void:
	if not _bundled_roots:
		return
	var roots := X509Certificate.new()
	if roots.load(CA_BUNDLE) == OK:
		request.set_tls_options(TLSOptions.client(roots))


## True (once only) if the request is to be made again with the roots that come with the game.
func _retry_with_bundled_roots(result: int) -> bool:
	if result != HTTPRequest.RESULT_TLS_HANDSHAKE_ERROR or _bundled_roots:
		return false
	print("[update] certificate refused with the roots of the system, trying again with those of the game")
	_bundled_roots = true
	return true


## A text field of a JSON answer ("" if it is missing or not a string).
static func _text(from: Dictionary, key: String) -> String:
	var value: Variant = from.get(key)
	return value if value is String else ""


# --- Files -----------------------------------------------------------------------

## What the update replaces, or "" outside an exported game (from the editor, the executable is Godot).
func _find_target() -> String:
	if not OS.has_feature("template"):
		return ""
	var exe := OS.get_executable_path()
	if OS.get_name() != "macOS":
		return exe
	var bundle := exe.get_base_dir().get_base_dir().get_base_dir()  # Game.app/Contents/MacOS/Game
	return bundle if bundle.ends_with(".app") else ""


## True if the game can write next to itself, so replace itself.
func _can_replace() -> bool:
	if _target == "" or "/AppTranslocation/" in _target:
		return false  # macOS application in quarantine: it runs from a read-only copy
	if OS.get_name() != "macOS" and Engine.get_architecture_name() != "x86_64":
		return false  # the Windows and Linux archives are x86_64
	var probe := sibling(_target, "probe")
	var file := FileAccess.open(probe, FileAccess.WRITE)
	if file == null:
		return false
	file.close()
	DirAccess.remove_absolute(probe)
	return true


## Deletes what a past update left (old version, preparation or download
## given up). False if something remains.
func _clean_up() -> bool:
	var ok := remove_tree(ProjectSettings.globalize_path(WORK_DIR))
	if _target != "":
		ok = remove_tree(sibling(_target, "old")) and ok
		ok = remove_tree(sibling(_target, "new")) and ok
	return ok


## The neighbour of `target` with the suffix `tag` (a hidden file, except on Windows).
static func sibling(target: String, tag: String) -> String:
	var prefix := "" if OS.get_name() == "Windows" else "."
	return target.get_base_dir().path_join("%s%s.%s" % [prefix, target.get_file(), tag])


## Checks the archive downloaded, then makes the new version ready in
## sibling(target, "new"). Returns "" or why it failed. Keeps no state: called
## off the main thread.
static func prepare(archive: String, target: String, size: int, sha256: String, platform: String) -> String:
	var file := FileAccess.open(archive, FileAccess.READ)
	if file == null or (size > 0 and file.get_length() != size):
		return "Archive incomplète"
	file.close()
	if sha256 != "" and FileAccess.get_sha256(archive) != sha256.to_lower():
		return "Archive corrompue (empreinte SHA-256 différente)"
	var staged := sibling(target, "new")
	remove_tree(staged)
	var err := ""
	match platform:
		"macOS":
			err = _prepare_macos(archive, staged)
		"Windows":
			err = _prepare_windows(archive, staged)
		_:
			err = _prepare_linux(archive, staged)
	if err != "":
		remove_tree(staged)
	return err


## macOS: ditto extracts the application and copies it with its links, its
## rights and its signature, which Godot's ZIPReader would lose. A file
## downloaded by the game is not in quarantine: the new version opens without
## going through Gatekeeper again.
static func _prepare_macos(archive: String, staged: String) -> String:
	var dir := archive.get_base_dir().path_join("extract")
	DirAccess.make_dir_recursive_absolute(dir)
	if OS.execute("/usr/bin/ditto", ["-x", "-k", archive, dir], [], true) != 0:
		return "Archive illisible"
	var err := "Application introuvable dans l'archive"
	for found in DirAccess.get_directories_at(dir):
		if found.ends_with(".app"):
			err = "" if OS.execute("/usr/bin/ditto", [dir.path_join(found), staged], [], true) == 0 else "Copie de l'application impossible"
			break
	if err == "" and DirAccess.get_files_at(staged.path_join("Contents/MacOS")).is_empty():
		err = "Application incomplète"
	return err


## Windows: the executable (its resources are inside) is the only file of the .zip that matters.
static func _prepare_windows(archive: String, staged: String) -> String:
	var zip := ZIPReader.new()
	if zip.open(archive) != OK:
		return "Archive illisible"
	var entry := ""
	for file in zip.get_files():
		if file.get_extension().to_lower() == "exe" and not ".console." in file and entry == "":
			entry = file
	var data := zip.read_file(entry) if entry != "" else PackedByteArray()
	zip.close()
	if data.is_empty():
		return "Exécutable introuvable dans l'archive"
	var out := FileAccess.open(staged, FileAccess.WRITE)
	if out == null or not out.store_buffer(data):
		return "Écriture impossible à côté du jeu"
	out.close()
	return ""


## Linux: Godot doesn't read .tar.gz files, the system's tar does.
static func _prepare_linux(archive: String, staged: String) -> String:
	var dir := archive.get_base_dir().path_join("extract")
	DirAccess.make_dir_recursive_absolute(dir)
	if OS.execute("tar", ["-xzf", archive, "-C", dir], [], true) != 0:
		return "Archive illisible"
	for file in DirAccess.get_files_at(dir):
		if file.ends_with(".x86_64"):
			if DirAccess.copy_absolute(dir.path_join(file), staged, 0x1ED) != OK:  # rwxr-xr-x
				return "Écriture impossible à côté du jeu"
			return ""
	return "Exécutable introuvable dans l'archive"


## Puts the version made ready in the place of `target`, which becomes
## sibling(target, "old"); goes back if the second renaming fails. Renaming an
## executable that is running is allowed on the three systems (overwriting it
## is not, on Windows). Returns "" or why it failed.
static func swap(target: String) -> String:
	var staged := sibling(target, "new")
	var old := sibling(target, "old")
	if target == "" or not (FileAccess.file_exists(staged) or DirAccess.dir_exists_absolute(staged)):
		return "Nouvelle version introuvable"
	remove_tree(old)
	if DirAccess.rename_absolute(target, old) != OK:
		return "Le jeu n'a pas pu être remplacé (dossier protégé)"
	if DirAccess.rename_absolute(staged, target) != OK:
		DirAccess.rename_absolute(old, target)
		return "Le jeu n'a pas pu être remplacé (dossier protégé)"
	return ""


## Deletes a file or a whole folder, without following links. True if nothing is left of it.
static func remove_tree(path: String) -> bool:
	var parent := DirAccess.open(path.get_base_dir()) if path != "" else null
	if parent == null:
		return true  # nothing there
	var link := parent.is_link(path)
	if not link and DirAccess.dir_exists_absolute(path):
		var dir := DirAccess.open(path)
		if dir != null:
			dir.include_hidden = true
			for sub in dir.get_directories():
				remove_tree(path.path_join(sub))
			for file in dir.get_files():
				dir.remove(file)
	elif not link and not FileAccess.file_exists(path):
		return true
	return DirAccess.remove_absolute(path) == OK

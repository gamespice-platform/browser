class_name GSBrowserSourceBackbone
extends GSBrowserSource

## The servers a site lists for a game: website-city's [code]GET /api/content/server/list[/code].
##
## GameSpice Server already reports its own player count and map to its site listing. This is the
## other direction: reading the listing back, so a player's browser starts with the servers a
## community actually runs rather than with an empty window.
##
## [codeblock]
## var source := GSBrowserSourceBackbone.for_site("https://api.example.com", "fc")
## browser.add_source(source)   # GSBrowser hands the source somewhere to put its HTTP node
## [/codeblock]
##
## [b]Anonymous, over plain HTTP, never through GameSpice Auth.[/b] The listing is public and the
## site answers it without a key, so a browser needs no sign-in to open — and a server
## browser is the last thing that should. The first version of this source went through
## GameSpice Auth's backbone client instead, which could never have worked: that client prefixes
## every path with the integration surface and sends a SERVER's integration token, which a
## player's game does not have.
##
## [b]And the listing is still only a list of addresses.[/b] The site sends nothing else (an
## address, the ports, the game's query protocols), and if it ever did, this would discard
## it. The protocols are kept on the target for one decision, whether there is any query
## this platform can make (see [member GSBrowserTarget.protocols]), and never shown:
## what a server is doing is what the server says when asked. A site that has not heard
## from a server in ten minutes still lists it, and the player who clicks it wants to know
## that before they connect, not after.

## Where to read from. [method GSBrowserBackboneConfig.enabled] false means the source is
## off: [method is_available] is false and a fetch says so.
var config: GSBrowserBackboneConfig = GSBrowserBackboneConfig.new()

## Anything answering [code]get_json(url, headers) -> GSResult[/code] — a [GSHttp] in
## practice. Left null, the source makes its own [GSHttp] under the node it was attached to
## (see [method GSBrowserSource.attached]).
var http: Object = null

var name_override: StringName = &"backbone"

var _parent: WeakRef = null
var _owned_http: GSHttp = null


## A source for one game on one site. [param app] is the site's app URL slug.
static func for_site(base_url: String, app: String = "") -> GSBrowserSourceBackbone:
	# `new()`, never this class's own name: a script that names itself in an expression
	# leaks every script at exit on 4.7.2 (~/docs/gdscript-hazards.md).
	var out := new()
	out.config.backbone_url = base_url
	out.config.app = app
	return out


## A source configured from the layered config: defaults, then [param file_path] if given,
## then [code]GS_BROWSER_*[/code] and [code]--browser-*[/code].
static func from_config(
	defaults: GSBrowserBackboneConfig = null, file_path: String = ""
) -> GSResult:
	var cfg := defaults if defaults != null else GSBrowserBackboneConfig.new()
	var loaded := cfg.load_layered(file_path)
	if not loaded.ok:
		return loaded

	var out := new()
	out.config = cfg
	return GSResult.success(out)


func _source_name() -> StringName:
	return name_override


func _attached(browser: Node) -> void:
	_parent = weakref(browser)


func is_available() -> bool:
	return config != null and config.enabled()


func _http() -> Object:
	if http != null and is_instance_valid(http):
		return http

	if _owned_http != null and is_instance_valid(_owned_http):
		return _owned_http

	var parent: Node = _parent.get_ref() if _parent != null else null
	if parent == null:
		return null

	_owned_http = GSHttp.new()
	_owned_http.name = "BackboneHttp"
	# A listing is advisory. Two retries on a dead site is a refresh that hangs for half a
	# minute before showing the servers the player already knew about.
	_owned_http.max_retries = 1
	_owned_http.timeout_sec = 10.0
	parent.add_child(_owned_http)
	return _owned_http


func _fetch() -> GSResult:
	if not is_available():
		return GSResult.fail(
			GSError.CODE_STATE,
			"No backbone URL is configured, so there is no server listing to read."
		)

	var client := _http()
	if client == null:
		return GSResult.fail(
			GSError.CODE_STATE,
			"The backbone source has no HTTP client: add it to a GSBrowser, or set http."
		)

	var out: Array[GSBrowserTarget] = []
	var seen := {}
	var page := 1
	var pages := 1

	while page <= pages and page <= config.max_pages:
		# Assigned before the check, never `await x.f().ok`: that binds the await to the
		# property access, so the coroutine is never awaited.
		var res: GSResult = await client.call("get_json", config.page_url(page), {})
		if not res.ok:
			return res.wrap("Could not read the server listing.")

		var doc: Variant = res.value
		_collect_listing(doc, out, seen, GSBrowserTarget)

		pages = _total_pages(doc)
		page += 1

	if pages > config.max_pages:
		GSLog.warn(CHANNEL, "the server listing has more pages than this browser reads", {
			"pages": pages, "read": config.max_pages, "kept": out.size(),
		})

	return GSResult.success(out)

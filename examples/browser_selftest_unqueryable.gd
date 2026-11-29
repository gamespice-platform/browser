extends RefCounted

## The browser selftest's section on servers a platform has no way to ask: an A2S-only
## server from a browser build (no UDP), and a loopback target from a page on a real host.
## Split out of browser_selftest.gd by responsibility; it reports through that node.

var _t: Node


func _init(selftest: Node) -> void:
	_t = selftest


func run() -> void:
	_t._section("servers this platform has no way to ask")

	var a2s_only := GSBrowserTarget.make("pg01.zeesgames.com", 6010)
	a2s_only.query_port = 6012
	a2s_only.set_protocols(["A2S"])

	var no_udp := GSBrowser.probe_refusal(a2s_only, false, "games.example.com")
	_t._check(
		no_udp != null and no_udp.code == GSError.CODE_UNSUPPORTED,
		"an A2S-only server with no UDP is not asked: no WebSocket aimed at a UDP port"
	)
	_t._check(GSBrowser.probe_refusal(a2s_only, true, "") == null, "with UDP it is asked as before")

	var unknown := GSBrowserTarget.make("pg01.zeesgames.com", 6010)
	_t._check(GSBrowser.probe_refusal(unknown, false, "games.example.com") == null, "a server with no protocols listed is still asked over a WebSocket")

	var both := GSBrowserTarget.make("pg01.zeesgames.com", 6010)
	both.set_protocols(["A2S", "DQP"])
	_t._check(GSBrowser.probe_refusal(both, false, "games.example.com") == null, "one that lists DQP too is asked")

	var with_ws := a2s_only.duplicate_target()
	with_ws.websocket_url = "wss://pg01.zeesgames.com:6013"
	_t._check(GSBrowser.probe_refusal(with_ws, false, "games.example.com") == null, "and so is one with a WebSocket URL of its own")

	var entry := GSBrowserEntry.of(a2s_only)
	entry.mark_offline(no_udp if no_udp != null else GSError.make(GSError.CODE_UNSUPPORTED, "x"))
	_t._check(
		entry.status == GSBrowserEntry.Status.UNQUERYABLE and entry.status_name() == "unqueryable",
		"the row says unqueryable, not offline or refused"
	)
	_t._check(entry.join_address() == "pg01.zeesgames.com:6010", "and still shows the listing's address")

	var browser := GSBrowser.new()
	browser.register_as = &""
	browser.favourites_path = "user://gs_browser_selftest/unqueryable.json"
	_t.add_child(browser)
	var applied := browser.add_target(a2s_only)
	var attempt := GSBrowser._Attempt.new()
	attempt.entry = applied
	attempt.skipped = GSError.make(GSError.CODE_UNSUPPORTED, "not here")
	_t._check(attempt.poll(0), "a skipped attempt is finished at once, with no client")
	browser._apply(attempt)
	_t._check(applied.status == GSBrowserEntry.Status.UNQUERYABLE, "and applies as unqueryable")
	browser.queue_free()

	var loop := GSBrowserTarget.make("127.0.0.1", 27015)
	var refused_loop := GSBrowser.probe_refusal(loop, false, "games.example.com")
	_t._check(
		refused_loop != null and refused_loop.code == GSError.CODE_UNSUPPORTED,
		"a page on a real host does not probe a loopback target it was handed"
	)
	loop.typed = true
	_t._check(GSBrowser.probe_refusal(loop, false, "games.example.com") == null, "but does when the player typed it")
	loop.typed = false
	_t._check(GSBrowser.probe_refusal(loop, false, "localhost") == null, "a page served from localhost still probes loopback")
	_t._check(GSBrowser.probe_refusal(loop, false, "[::1]") == null, "so does one on [::1]")
	_t._check(GSBrowser.probe_refusal(loop, true, "") == null, "and a desktop build, with no page, is unchanged")

	var ws_loop := GSBrowserTarget.make("203.0.113.7", 27015)
	ws_loop.websocket_url = "ws://localhost:27018/q"
	_t._check(GSBrowser.probe_refusal(ws_loop, false, "games.example.com") != null, "the WebSocket URL's host is the one that counts")
	_t._check(GSBrowserTarget.make("::1").query_host() == "::1" and GSBrowserTarget.is_loopback_host("[::1]"), "IPv6 loopback is loopback, bracketed or not")

	var round_trip := GSBrowserTarget.from_dictionary(a2s_only.to_dictionary())
	_t._check(
		round_trip.ok and (round_trip.value as GSBrowserTarget).protocols == PackedStringArray(["a2s"]),
		"the protocols survive the favourites file"
	)

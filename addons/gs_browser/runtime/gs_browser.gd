class_name GSBrowser
extends GSSimBrowser

## A server list: where the servers are, what they are doing, and in what order to
## draw them.
##
## [b]The gap this fills.[/b] GameSpice Server has answered queries since it was written —
## A2S for the twenty years of tooling that speaks nothing else, and its own richer
## protocol for everything else — and nothing in this family has ever asked one
## anything. A server that answers and a client that never asks is the family's most
## repeated shape, one level up: a whole protocol produced correctly and consumed by
## nobody.
##
## [codeblock]
## var browser := GSBrowser.new()
## browser.add_source(GSBrowserSourceList.of(PackedStringArray([
##     "eu1.example.com:27015", "127.0.0.1:27016",
## ])))
## browser.entry_updated.connect(_redraw_row)
## add_child(browser)
##
## await browser.refresh()
## for entry in browser.filtered():
##     print(entry.describe())
## [/codeblock]
##
## [b]Refreshing is a fan-out, and GDScript has one working shape for that.[/b] Both
## obvious spellings — appending coroutines to an array, or awaiting a completion
## signal per worker — are wrong, the second because a worker that finishes
## synchronously emits before the await exists and the wait never ends. So the
## queries are objects with a [code]poll()[/code], this node pumps them in
## [method _process], and the count of outstanding ones is a member. A query that
## fails instantly is already accounted for.

const CHANNEL := "browser"

const SERVICE := &"gs_browser"

## A refresh began. [param count] is how many servers will be asked.
signal refresh_started(count: int)

## One server answered, or did not.
signal entry_updated(entry: GSBrowserEntry)

## Every query in a refresh has finished.
signal refresh_finished(online: int, total: int)

## A source could not produce addresses. Not fatal: the others still run.
signal source_failed(source: StringName, error: GSError)

@export_group("Querying")

## How many queries may be outstanding at once.
##
## Eight is deliberately modest. A refresh is a burst of UDP to a great many
## addresses at once, which looks like a scan to anything watching a home
## connection — and a list of a thousand servers at full parallelism will lose
## replies to the receive buffer long before it saturates a link.
##
## Default 8, 0 = unlimited (every target at once). Negative is refused by [method refresh];
## past [constant CONCURRENCY_WARN] it works but warns once per refresh.
@export_range(0, 64, 1, "or_greater") var concurrency: int = 8

## Above this, [member concurrency] is allowed but a refresh warns.
const CONCURRENCY_WARN := 256

## Milliseconds to wait for each reply.
@export_range(200, 15000, 100) var timeout_ms: int = 2500

## Resends of an unanswered request. UDP loses packets, and a browser that reports a
## server offline because one datagram was dropped is one nobody trusts.
@export_range(0, 4, 1) var retries: int = 1

## Which DQP sections to ask for on a list refresh.
##
## [code]info[/code] only, by default. A response over 1174 bytes fragments, and a
## roster of forty players fragments; on a list of two hundred servers that is a lot
## of datagrams to lose one of. Ask for [code]players[/code] on the one server a
## player clicked, through [method query].
@export var sections: PackedStringArray = PackedStringArray(["info"])

## Send the revision an entry already holds, so an unchanged server answers in forty
## bytes rather than in a kilobyte.
@export var conditional: bool = true

@export_group("Integration")

@export var register_as: StringName = SERVICE

## Where favourites and history are kept. Empty uses the default under
## [code]user://[/code].
@export var favourites_path: String = ""

## What to show and in what order. Applied by [method filtered], never by the query.
var filter: GSBrowserFilter = null

var favourites: GSBrowserFavourites = null

var _entries: Dictionary = {}
var _order: Array[String] = []
var _pending: Array[GSBrowserTarget] = []
var _active: Array[_Attempt] = []
var _sources: Array[GSBrowserSource] = []
var _refreshing: bool = false
var _refresh_total: int = 0
var _started: bool = false


## One server's query, including the fallback from DQP to A2S.
##
## Kept as an object rather than as parallel arrays because "which protocol are we on
## for this address" is per address, and a browser that tracked it globally would
## fall back the whole list to A2S the first time one server was a Source server.
class _Attempt extends GSSimBrowserAttempt:
	signal completed
	var complete := false
	var direct := false
	var entry: GSBrowserEntry = null
	var client: GSBrowserQuery = null
	var tried_dqp: bool = false
	var tried_a2s: bool = false
	var tried_web: bool = false
	## Set when no query was made at all (see [method GSBrowser.probe_refusal]).
	var skipped: GSError = null

const _attempt_type := _Attempt
const _dqp_type := GSBrowserDqpClient
const _ws_type := GSBrowserWsClient
const _a2s_type := GSBrowserA2sClient
const _web_type := GSWeb
const _log_type := GSLog

func _ready() -> void:
	start()


func start() -> GSResult:
	if _started:
		return GSResult.success(self)

	if filter == null:
		filter = GSBrowserFilter.new()

	if favourites == null:
		favourites = GSBrowserFavourites.new(
			favourites_path if favourites_path != "" else GSBrowserFavourites.DEFAULT_PATH
		)

	if register_as != &"":
		GSRegistry.register(register_as, self)

	set_process(true)
	_started = true

	return GSResult.success(self)


# --- Sources ---------------------------------------------------------------

func add_source(source: GSBrowserSource) -> void:
	if source == null:
		return
	_sources.append(source)
	source.attached(self)


func remove_source(source: GSBrowserSource) -> void:
	var index := _sources.find(source)
	if index >= 0:
		_sources.remove_at(index)


func sources() -> Array[GSBrowserSource]:
	return _sources.duplicate()


## Adds a target by hand — the "connect to this address" box.
func add_target(target: GSBrowserTarget) -> GSBrowserEntry:
	if target == null:
		return null

	var key := target.key()
	if _entries.has(key):
		return _entries[key]

	var entry := GSBrowserEntry.of(target)
	_entries[key] = entry
	_order.append(key)

	return entry


# --- Refreshing ------------------------------------------------------------

## Asks every source for addresses, then asks every address what it is.
##
## Returns when the last query has finished or timed out. Safe to call again while
## one is running: the second call is refused with [constant GSError.CODE_STATE]
## rather than doubling the outstanding queries, because a player holding the refresh
## button is the most ordinary input there is.
func refresh() -> GSResult:
	if not _started:
		start()

	if _refreshing:
		return GSResult.fail(
			GSError.CODE_STATE, "A refresh is already running."
		)

	var bad := _check_concurrency()
	if not bad.ok:
		return bad

	for source in _sources:
		if not source.enabled:
			continue

		var res: GSResult = await source.fetch()
		if not res.ok:
			source_failed.emit(source.source_name(), res.error)
			GSLog.warn(CHANNEL, "a server source failed", {
				"source": String(source.source_name()), "error": str(res.error)
			})
			continue

		for target in (res.value as Array):
			add_target(target as GSBrowserTarget)

	return await refresh_known()


## Re-queries every server already in the list, asking no source for more.
##
## What a periodic refresh calls. A master server is polled far less often than the
## servers themselves: the list of who exists changes in minutes and what they are
## doing changes in seconds.
func refresh_known() -> GSResult:
	var begun := _start_refresh() as GSResult
	if not begun.ok:
		return begun
	if _refreshing:
		await refresh_finished
	return GSResult.success(_online_count())


## Queries one server directly, with whatever sections the caller wants.
##
## For the server a player clicked, which is where a roster is worth a round trip.
func query(
	target: GSBrowserTarget, want: PackedStringArray = PackedStringArray()
) -> GSResult:
	if not _started:
		start()

	var entry := add_target(target)
	if entry == null:
		return GSResult.fail(GSError.CODE_INVALID, "No target.")

	var attempt := _begin(entry, want if not want.is_empty() else sections) as _Attempt

	attempt.direct = true
	if not attempt.complete:
		await attempt.completed
	return GSResult.success(entry)


func is_refreshing() -> bool:
	return _refreshing


# --- Reading ---------------------------------------------------------------

func entries() -> Array[GSBrowserEntry]:
	var out: Array[GSBrowserEntry] = []
	for key in _order:
		out.append(_entries[key])
	return out


func entry_for(key: String) -> GSBrowserEntry:
	if _entries.has(key):
		return _entries[key]
	return null


func count() -> int:
	return _order.size()


## The rows to draw: filtered and ordered.
func filtered() -> Array[GSBrowserEntry]:
	var saved := favourites.keys()
	var out: Array[GSBrowserEntry] = []

	for key in _order:
		var entry: GSBrowserEntry = _entries[key]
		if filter.matches(entry, saved.has(key)):
			out.append(entry)

	filter.apply_sort(out, saved)
	return out


func clear() -> void:
	cancel()
	_entries.clear()
	_order.clear()


# --- Favourites ------------------------------------------------------------

func favourite(key: String) -> GSResult:
	var entry := entry_for(key)
	if entry == null:
		return GSResult.fail(GSError.CODE_INVALID, "No such server.", key)
	return favourites.add(entry)


func unfavourite(key: String) -> GSResult:
	return favourites.remove(key)


func is_favourite(key: String) -> bool:
	return favourites.has(key)


## Adds every saved favourite to the list, so they are drawn before any refresh.
func load_favourites() -> int:
	var added := 0
	for target in favourites.targets():
		if not _entries.has(target.key()):
			add_target(target)
			added += 1
	return added


func note_connected(key: String) -> GSResult:
	var entry := entry_for(key)
	if entry == null:
		return GSResult.fail(GSError.CODE_INVALID, "No such server.", key)
	return favourites.note_visit(entry)


func _exit_tree() -> void:
	cancel()
	if register_as != &"":
		GSRegistry.unregister_instance(register_as, self)


func describe() -> Dictionary:
	return {
		"servers": _order.size(),
		"online": _online_count(),
		"sources": _sources.size(),
		"refreshing": _refreshing,
		"outstanding": _active.size() + _pending.size(),
	}


func describe_lines() -> PackedStringArray:
	var out := PackedStringArray()
	out.append("server browser: %d servers, %d online, %d sources" % [
		_order.size(), _online_count(), _sources.size()
	])
	out.append("  filter: %s" % filter.describe())

	for entry in filtered():
		out.append("  " + entry.describe())

	if favourites != null:
		out.append_array(favourites.describe_lines())

	return out

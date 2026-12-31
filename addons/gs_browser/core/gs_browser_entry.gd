class_name GSBrowserEntry
extends GSSimBrowserEntry

## One row in a server browser: what a server said about itself, plus what asking it
## cost.
##
## Filled from a DQP body or an A2S response, and once filled the two are
## indistinguishable — a browser sorts, filters and draws one shape. The A2S path
## fills fewer fields, and the ones it cannot fill stay at their defaults rather than
## being invented.
##
## [b]Every string in here came off a socket from an address a stranger supplied.[/b]
## Names, maps and tags are capped on the way in, and a browser drawing them through
## a [RichTextLabel] must escape them for exactly GameSpice Chat's reason.

## What the last query said.
enum Status {
	UNKNOWN,    ## Never asked.
	ONLINE,     ## Answered.
	OFFLINE,    ## Did not answer in time.
	REFUSED,    ## Answered with an error, or with something unparseable.
	## Not asked, because this platform has no way to: an A2S-only server from a page
	## with no UDP, or a loopback address a web page did not get from the player.
	UNQUERYABLE,
}

## Longest string kept from a response. A hostname of forty kilobytes is not a
## hostname, and a list holding two hundred of them is a list holding eight megabytes
## of somebody else's choosing.
const MAX_TEXT := 128

## Most player rows kept from one response.
const MAX_PLAYERS_LISTED := 128

var target: GSBrowserTarget = null

var status: Status = Status.UNKNOWN

## The failure from the last attempt, when [member status] is not
## [constant Status.ONLINE].
var error: GSError = null

var name: String = ""
var map: String = ""
var game: String = ""
var game_id: String = ""
var version: String = ""
var folder: String = ""

## Humans. [b]Never humans plus bots[/b] — see [GSBrowserA2s.parse_info].
var players: int = 0
var bots: int = 0

## Connected but not yet playing: authenticating, downloading or loading.
##
## DQP's own field, and the one A2S has no room for. It is the difference between
## "empty server" and "server nobody can finish joining", and a browser that cannot
## show it cannot show the second.
var connecting: int = 0

var max_players: int = 0
var reserved_slots: int = 0

var tags: PackedStringArray = PackedStringArray()
var visibility: String = ""
var server_type: String = ""
var os: String = ""
var secure: bool = false
var tickrate: int = 0
var transport: String = ""

## The revision the server last reported, for a conditional refresh.
##
## DQP's cheapest feature: send it back as [code]if_rev[/code] and a server that has
## not changed answers in forty bytes. A list of a thousand servers refreshed every
## thirty seconds costs almost nothing on either end.
var rev: int = 0
var etag: String = ""

var rules: Dictionary = {}
var player_list: Array[Dictionary] = []

## Round-trip time in milliseconds, or -1 when it was never measured.
var ping_ms: int = -1

var last_seen: int = 0

## Which protocol actually answered.
var answered_with: String = ""


static func of(target_: GSBrowserTarget) -> GSBrowserEntry:
	var out := GSBrowserEntry.new()
	out.target = target_
	return out


func key() -> String:
	return target.key() if target != null else ""


func join_address() -> String:
	return target.join_address() if target != null else ""


func slots_free() -> int:
	return maxi(0, max_players - players - bots - connecting)


func is_full() -> bool:
	return max_players > 0 and slots_free() <= 0


func is_empty() -> bool:
	return players == 0


func needs_password() -> bool:
	return visibility == "password"


static func _clip(text: String) -> String:
	if text.length() <= MAX_TEXT:
		return text
	return text.substr(0, MAX_TEXT)


## A row for a list view: the keys GameSpice UI's GSServerList reads, plus a few it may grow
## into. Plain data so GameSpice Browser still names nothing outside GameSpice Core. [code]players[/code]
## is humans; bots are their own key, for docs/design.md's reason.
func to_row() -> Dictionary:
	return {
		"address": join_address(),
		"name": name,
		"map": map,
		"game": game,
		"players": players,
		"bots": bots,
		"max_players": max_players,
		"ping_ms": ping_ms,
		"status": status_name(),
		"secure": secure,
		"password": needs_password(),
		"full": is_full(),
	}


## The persisted form, for favourites and history. Not a query response.
func to_dictionary() -> Dictionary:
	var out := {
		"target": target.to_dictionary() if target != null else {},
		"name": name,
		"map": map,
		"game": game,
		"game_id": game_id,
		"players": players,
		"max_players": max_players,
		"last_seen": last_seen,
	}
	if not tags.is_empty():
		out["tags"] = Array(tags)
	return out


static func from_dictionary(data: Dictionary) -> GSResult:
	var raw: Variant = data.get("target")
	if typeof(raw) != TYPE_DICTIONARY:
		return GSResult.fail(GSError.CODE_PARSE, "An entry needs a target.")

	var parsed := GSBrowserTarget.from_dictionary(raw as Dictionary)
	if not parsed.ok:
		return parsed

	var out := GSBrowserEntry.of(parsed.value)
	out.name = _clip(str(data.get("name", "")))
	out.map = _clip(str(data.get("map", "")))
	out.game = _clip(str(data.get("game", "")))
	out.game_id = _clip(str(data.get("game_id", "")))
	out.players = int(data.get("players", 0))
	out.max_players = int(data.get("max_players", 0))
	out.last_seen = int(data.get("last_seen", 0))

	var tags_raw: Variant = data.get("tags")
	if typeof(tags_raw) == TYPE_ARRAY:
		for tag in (tags_raw as Array):
			out.tags.append(_clip(str(tag)))

	return GSResult.success(out)


func status_name() -> String:
	return ["unknown", "online", "offline", "refused", "unqueryable"][int(status)]


func describe() -> String:
	if status != Status.ONLINE:
		return "%s  [%s]" % [join_address(), status_name()]

	return "%-22s %-24s %-16s %2d/%-2d %4d ms" % [
		join_address(), name.substr(0, 24), map.substr(0, 16),
		players, max_players, ping_ms
	]


func _to_string() -> String:
	return "GSBrowserEntry(%s)" % describe()

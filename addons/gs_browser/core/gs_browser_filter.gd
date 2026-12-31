@tool
class_name GSBrowserFilter
extends GSSimBrowserFilter

## What a player wants to see, and in what order.
##
## Everything here is applied locally to entries that have already answered. A filter
## is not a query: a server does not get to decide whether it matches, which is what
## stops a server that lies about its player count from also deciding it belongs at
## the top of the list.

enum Sort {
	PING,          ## Nearest first. What most players want and the default.
	PLAYERS,       ## Busiest first.
	PLAYERS_ASC,   ## Emptiest first, for somebody who wants a quiet server.
	NAME,
	MAP,
	SLOTS_FREE,    ## Most room first.
	BEST,          ## [GSBrowserScore]; appended so saved values keep their meaning.
}

@export_group("Text")

## Matched case-insensitively against the name, the map and the game.
@export var text: String = ""

## Exact map id. Empty matches every map.
@export var map: String = ""

@export var game_id: String = ""

@export_group("Occupancy")

## Hide servers with nobody on them.
##
## [b]Counts humans.[/b] A server with eight bots is empty as far as a player looking
## for a game is concerned, and A2S's player byte includes them — which is why
## [GSBrowserEntry.players] is the subtracted number.
@export var hide_empty: bool = false

## Hide servers a player cannot get into.
@export var hide_full: bool = false

@export var hide_password: bool = false

@export_range(0, 128, 1) var min_players: int = 0

@export_group("Quality")

## Milliseconds. 0 means no ceiling.
##
## Applied only to entries whose ping was measured. An unmeasured ping is -1, and
## treating that as "faster than anything" would float every server nobody has
## reached to the top of a list sorted by ping.
@export_range(0, 1000, 5) var max_ping: int = 0

## Every one of these must be present in the server's tags.
@export var tags_all: PackedStringArray = PackedStringArray()

## At least one of these must be. Empty matches everything.
@export var tags_any: PackedStringArray = PackedStringArray()

## Exact version. For a game whose protocol changed.
@export var version: String = ""

## Only entries that answered.
@export var online_only: bool = true

@export_group("Order")

@export var sort: Sort = Sort.PING

## Favourites first, whatever the sort says.
##
## Not a sort mode of its own: a player who has favourited four servers wants those
## four at the top *and* the rest in their chosen order, and a "favourites" sort would
## leave the other two hundred in whatever order they arrived.
@export var favourites_first: bool = true

## Seats [constant Sort.BEST] needs free; a server with fewer ranks last.
@export_range(1, 64, 1) var party_size: int = 1

## Entry key to the number of friends on it, set by the caller for [constant Sort.BEST].
var friend_counts: Dictionary = {}

## Entry keys that are official or verified, set by the caller for [constant Sort.BEST].
var official_keys: Dictionary = {}


func sort_name() -> String:
	return ["ping", "players", "players_asc", "name", "map", "slots_free", "best"][int(sort)]


func describe() -> String:
	var parts := PackedStringArray()
	if text != "":
		parts.append("text=%s" % text)
	if map != "":
		parts.append("map=%s" % map)
	if hide_empty:
		parts.append("not empty")
	if hide_full:
		parts.append("not full")
	if max_ping > 0:
		parts.append("ping<=%d" % max_ping)
	parts.append("sort=%s" % sort_name())
	return ", ".join(Array(parts))

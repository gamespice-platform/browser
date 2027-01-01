class_name GSBrowserQuery
extends GSSimBrowserQuery

## One query in flight. The interface [GSBrowser] pumps, and the reason it can.
##
## Three protocols answer the same question — DQP over UDP, A2S over UDP, DQP as
## JSON over a WebSocket — and a browser that special-cased each would carry the
## fallback logic three times. They share this instead: [method begin], then
## [method poll] until it returns true, then read [member result].
##
## [b]A base class rather than duck typing, which is unusual for this family.[/b]
## The family rule is that cross-addon seams are duck-typed, because a script that
## mentions an absent [code]class_name[/code] fails to parse. That reasoning applies
## between repositories; inside one, three classes that must not drift from one
## another are better held together by the compiler — and the alternative here was
## [code]client.call("poll", now)[/code] returning a [Variant] at every call site,
## which throws away the return type of the one method the whole design turns on.

const CHANNEL := "browser"
var _log_type: Variant = GSLog

## Where to ask.
var target: GSBrowserTarget = null

## Milliseconds to wait for a reply.
var timeout_ms: int = 2500

## Set exactly once, when [method poll] first returns true.
var result: GSResult = null

## Round-trip time in milliseconds, or -1 when it was never measured.
##
## Measured on the first exchange of the conversation — the challenge, where there
## is one — rather than on the whole thing, because the whole thing includes the
## server building a response and a player wants to know how far away it is.
var ping_ms: int = -1


func _init(p_target: GSBrowserTarget = null) -> void:
	target = p_target


## What this query calls itself in a log line. Override.
##
## [b]Worth the three lines because of the fallback.[/b] A target on AUTO that times
## out on DQP is retried over A2S, so one address can produce two failures in one
## refresh -- and "the server did not answer" twice, with no way to tell which
## protocol was speaking, is a log that makes a working fallback look like a flapping
## server.
func query_name() -> StringName:
	return &"query"


var _lookup_id: int = -1
var _lookup_deadline: int = 0

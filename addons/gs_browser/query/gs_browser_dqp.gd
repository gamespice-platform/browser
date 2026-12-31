class_name GSBrowserDqp
extends GSSimBrowserDqp

## The client half of the dot query protocol (DQP), as a codec with no socket.
##
## [b]This is a second implementation of a wire format GameSpice Server already
## implements, and that is deliberate.[/b] GameSpice Browser depends on GameSpice Core and
## nothing else, and in GDScript a script that merely [i]mentions[/i] a
## [code]class_name[/code] the project does not have fails to parse and takes every
## script referencing it down with it — so naming [code]GSQueryProtocol[/code] here
## would make a server browser impossible to ship without a dedicated server.
##
## Two implementations of one format is also the exact shape this family has been
## bitten by repeatedly: GameSpice Map asking a cloud client for [code]ensure()[/code] when
## it offered [code]acquire()[/code], a punishment written under one name and read
## under another. So the self-test does not check this against itself. It checks it
## against [b]bytes GameSpice Server's encoder actually produced[/b], pasted in as hex.
## If the two drift, a fixture fails rather than a browser quietly showing nothing.
##
## The format, little-endian throughout:
##
## [codeblock]
## offset size field
## 0      4    magic "DQP1"
## 4      1    type
## 5      1    flags
## 6      4    transaction id   (echoed by the server)
## 10     4    response id      (shared by every fragment of one response)
## 14     2    fragment count
## 16     2    fragment index
## 18     8    challenge cookie
## 26     ...  payload, JSON, optionally gzip
## [/codeblock]

const MAGIC := "DQP1"
const HEADER_BYTES := 26

## Requests.
const TYPE_QUERY := 0x01
const TYPE_CHALLENGE_REQUEST := 0x02
const TYPE_PING := 0x03

## Responses. The high bit is set on all of them.
const TYPE_RESULT := 0x81
const TYPE_CHALLENGE := 0x82
const TYPE_ERROR := 0x83
const TYPE_PONG := 0x84

const FLAG_GZIP := 1 << 0
const FLAG_FRAGMENTED := 1 << 1
const FLAG_ACCEPT_GZIP := 1 << 2

const MAX_DATAGRAM := 1200
const MAX_FRAGMENTS := 16

## Cap on a reassembled body.
##
## A querier is talking to an address a stranger supplied — that is what a server
## browser is — so every bound here is a bound on what a hostile server can make this
## process allocate. [method _gunzip] uses the dynamic decompressor for the same
## reason: the uncompressed size is not on the wire, so without a ceiling a kilobyte
## of gzip is however much memory the sender chose.
const MAX_BODY_BYTES := 1 << 20

## The sections a browser asks for when the caller does not say.
##
## A static function rather than a const: a PackedStringArray built from a call is
## not a constant expression, and a const Array here would be shared and mutable.
static func default_sections() -> PackedStringArray:
	return PackedStringArray(["info"])


static func looks_like_dqp(data: PackedByteArray) -> bool:
	if data.size() < HEADER_BYTES:
		return false
	return data.slice(0, 4).get_string_from_ascii() == MAGIC


## Builds one request datagram.
##
## Requests are never fragmented — a server that reassembled them would be holding
## state an unauthenticated sender chose — so this returns one packet, not a list.
static func type_name(type: int) -> String:
	match type:
		TYPE_QUERY: return "query"
		TYPE_CHALLENGE_REQUEST: return "challenge_request"
		TYPE_PING: return "ping"
		TYPE_RESULT: return "result"
		TYPE_CHALLENGE: return "challenge"
		TYPE_ERROR: return "error"
		TYPE_PONG: return "pong"
	return "unknown(%d)" % type

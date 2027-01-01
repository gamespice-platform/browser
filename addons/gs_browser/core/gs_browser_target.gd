class_name GSBrowserTarget
extends GSSimBrowserTarget

## An address to ask, and which protocol to ask it in.
##
## Kept apart from [GSBrowserEntry] because the two answer different questions. A
## target is what a source hands the browser: somewhere to send a datagram. An entry
## is what came back. A list that conflates them cannot represent the two states that
## matter most in a server browser — "we have not asked yet" and "we asked and got
## nothing" — and shows both as an empty row.

enum Protocol {
	## Try DQP, and fall back to A2S if nothing answers.
	##
	## The right default. A dot server answers both on one socket; anything else
	## answers one, and which one is not knowable from an address.
	AUTO,
	## The dot query protocol over UDP.
	DQP,
	## A2S over UDP.
	A2S,
	## DQP as JSON over a WebSocket. The only one a browser build can use.
	DQP_WEB,
}

## Host or IP. No port, no scheme.
var address: String = ""

## The game port, and the port A2S is served on unless [member query_port] says
## otherwise. This is also the address a player is given to connect to.
var port: int = 27015

## The query port, when it differs from [member port].
##
## Zero means "the same one". A UDP game transport already holds the game port, so an
## ENet server's operator has to move its queries somewhere else — and most trackers
## will not look there, which is why this is worth carrying rather than assuming.
var query_port: int = 0

var protocol: Protocol = Protocol.AUTO

## For [constant Protocol.DQP_WEB]: the full URL, e.g. [code]ws://host:27018[/code].
var websocket_url: String = ""

## Free-form: which source produced this target, for a browser that groups by it.
var source: StringName = &""

## The query protocols a listing says this server's game speaks, lowercased
## ([code]a2s[/code], [code]eos[/code], [code]dqp[/code]...). Empty means nobody said,
## which is the ordinary case.
##
## Used for one thing only: not opening a socket that cannot work. A listing that says
## a server speaks A2S and nothing of DQP's, read on a platform with no UDP, leaves no
## query to make, and a WebSocket aimed at a UDP port is a connection reset the page's
## console reports as an error. It never fills a row; the server is still the only
## authority on what it is doing.
var protocols: PackedStringArray = PackedStringArray()

## Whether a player typed this address in this session, rather than a source, a
## history file or a default producing it.
##
## A web page served from a real host does not probe a loopback address on its own:
## no visitor's 127.0.0.1 is the server, and the refused connection is console noise.
## A player who typed one asked for exactly that, so it is asked. Not saved.
var typed: bool = false

## The names in [member protocols] that mean the server answers DQP in some form.
const DQP_PROTOCOLS: Array[String] = ["dqp", "dqp_web", "dqp-ws", "dqp_ws", "ws", "websocket"]


# hot-script: rules runs on sign-on, a command, a notice or a log line. Per-tick work here: WRITE IT IN RUST.
static func make(
	p_address: String, p_port: int = 27015, p_protocol: Protocol = Protocol.AUTO
) -> GSBrowserTarget:
	var out := GSBrowserTarget.new()
	out.address = p_address
	out.port = p_port
	out.protocol = p_protocol
	return out


## Parses [code]host:port[/code], [code]host[/code], or an IPv6 [code][::1]:27015[/code].
static func parse(text: String, default_port: int = 27015) -> GSResult:
	var raw := text.strip_edges()
	if raw == "":
		return GSResult.fail(GSError.CODE_INVALID, "No address.")

	var host := raw
	var port := default_port

	if raw.begins_with("["):
		# IPv6 in brackets. Splitting on the last colon without this turns
		# `[::1]:27015` into a host of `[` and a port of nothing, and splitting on the
		# first turns every IPv6 address into a host of `[` too.
		var close := raw.find("]")
		if close < 0:
			return GSResult.fail(
				GSError.CODE_INVALID, "Unbalanced brackets in the address.", raw
			)
		host = raw.substr(1, close - 1)
		var rest := raw.substr(close + 1)
		if rest.begins_with(":"):
			port = int(rest.substr(1))
	else:
		var colon := raw.rfind(":")
		if colon > 0 and raw.count(":") == 1:
			host = raw.substr(0, colon)
			port = int(raw.substr(colon + 1))

	if not GSSimBrowserTarget.is_plausible_host(host):
		return GSResult.fail(
			GSError.CODE_INVALID, "That is not a host.", "%s -> %s" % [raw, host]
		)

	if port <= 0 or port > 65535:
		return GSResult.fail(
			GSError.CODE_INVALID, "That is not a port.", "%s -> %d" % [raw, port]
		)

	return GSResult.success(make(host, port))


func duplicate_target() -> GSBrowserTarget:
	var out := GSBrowserTarget.new()
	out.address = address
	out.port = port
	out.query_port = query_port
	out.protocol = protocol
	out.websocket_url = websocket_url
	out.source = source
	out.protocols = protocols.duplicate()
	out.typed = typed
	return out


func to_dictionary() -> Dictionary:
	var out := {"address": address, "port": port}
	if query_port > 0:
		out["query_port"] = query_port
	if protocol != Protocol.AUTO:
		out["protocol"] = protocol_name()
	if websocket_url != "":
		out["websocket_url"] = websocket_url
	if source != &"":
		out["source"] = String(source)
	if not protocols.is_empty():
		out["protocols"] = Array(protocols)
	return out


static func from_dictionary(data: Dictionary) -> GSResult:
	var address := str(data.get("address", ""))
	if address == "":
		return GSResult.fail(GSError.CODE_PARSE, "A target needs an address.")

	var out := make(address, int(data.get("port", 27015)))
	out.query_port = int(data.get("query_port", 0))
	out.websocket_url = str(data.get("websocket_url", ""))
	out.source = StringName(str(data.get("source", "")))
	out.set_protocols(data.get("protocols", []))

	var named := protocol_from_name(str(data.get("protocol", "auto")))
	if named < 0:
		return GSResult.fail(
			GSError.CODE_PARSE, "Unknown query protocol.", str(data.get("protocol", ""))
		)
	out.protocol = named as Protocol

	return GSResult.success(out)


const PROTOCOL_NAMES: Array[String] = ["auto", "dqp", "a2s", "dqp_web"]


func protocol_name() -> String:
	return PROTOCOL_NAMES[int(protocol)]


static func protocol_from_name(name: String) -> int:
	return PROTOCOL_NAMES.find(name)


func _to_string() -> String:
	return "GSBrowserTarget(%s, %s)" % [join_address(), protocol_name()]

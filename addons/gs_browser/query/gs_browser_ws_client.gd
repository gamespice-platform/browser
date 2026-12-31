class_name GSBrowserWsClient
extends GSBrowserQuery

## DQP over a WebSocket: the only query a browser build can make.
##
## A web page cannot open a UDP socket, so it can never speak A2S at any price and
## cannot speak DQP's UDP form either. GameSpice Server serves the same protocol as plain
## JSON text frames over TCP for exactly this: send the request body, receive the
## response body, no binary header and no challenge.
##
## [b]There is no challenge here and that is not an oversight.[/b] The cookie exists
## to prove a UDP source address is real. A WebSocket has completed a TCP handshake
## and an HTTP upgrade, so the transport already proved it, and the reply travels
## back down the same connection where it cannot be aimed at anybody else.
##
## [b]On the scheme.[/b] This does not upgrade [code]ws://[/code] to
## [code]wss://[/code] on a secure page. `GSWeb.is_secure_context()` is not "the page
## is HTTPS" — a browser treats [code]http://localhost[/code] as a trustworthy origin,
## so it is true on a plain HTTP page — and GameSpice Core's transport once upgraded every
## development page's socket and failed against a server with no certificate.
## [method GSWeb.is_https_page] is the right question: on such a page [code]ws://[/code]
## is upgraded to [code]wss://[/code] (a server without TLS then fails quietly instead of
## tripping the page's CSP), and a loopback endpoint is skipped: no visitor's 127.0.0.1
## is the server.

enum State { IDLE, CONNECTING, WAITING, DONE }

var sections: PackedStringArray = PackedStringArray(["info"])
var if_rev: int = 0

var state: State = State.IDLE

var _peer: WebSocketPeer = null
var _deadline: int = 0
var _sent_at: int = 0
var _sent: bool = false


## The URL this will open: the target's own, or one derived from its address.
func query_name() -> StringName:
	return &"dqp-ws"

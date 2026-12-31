class_name GSBrowserA2sClient
extends GSBrowserQuery

## One A2S query in flight, pumped the same way [GSBrowserDqpClient] is.
##
## Asks [code]A2S_INFO[/code], and optionally [code]A2S_PLAYER[/code] after it. Both
## are challenged — [code]A2S_INFO[/code] gained a challenge in 2020 after years of
## being a reflection amplifier — so the exchange is:
##
## [codeblock]
## A2S_INFO                 ->
##                          <-  'A' challenge      (or 'I' from an old server)
## A2S_INFO with challenge  ->
##                          <-  'I' info
## [/codeblock]
##
## A server old enough not to challenge answers the first request, which is why the
## first one is sent without one and both replies are handled.

enum State { IDLE, INFO, PLAYERS, DONE }

## Ask for the roster after the info. One more round trip per server, so a browser
## leaves it off for a list and turns it on for the server a player clicked.
var want_players: bool = false

var retries: int = 1

var state: State = State.IDLE

var _socket: PacketPeerUDP = null
var _challenge: int = GSBrowserA2s.NO_CHALLENGE
var _deadline: int = 0
var _sent_at: int = 0
var _attempts_left: int = 0
var _info: Dictionary = {}
var _players: Array = []
var _split: Array[PackedByteArray] = []
var _split_id: int = -1


func query_name() -> StringName:
	return &"a2s"

class_name GSBrowserDqpClient
extends GSBrowserQuery

## One DQP query in flight, as a state machine somebody else pumps.
##
## [b]Deliberately not a coroutine and deliberately not a Node.[/b] A browser
## refreshing two hundred servers has two hundred of these, and the two obvious
## GDScript spellings of "run N of these concurrently and wait" are both wrong —
## appending a void coroutine is a parse error, and awaiting a completion signal
## hangs when a worker finishes synchronously. The family's working pattern is bare
## calls plus a member counter, and the cheapest thing to count is an object with a
## [method poll] that says when it is done.
##
## So: [method begin], then [method poll] once a frame until it returns true, then
## read [member result]. [GSBrowser] does the pumping.
##
## The exchange:
##
## [codeblock]
## CHALLENGE_REQUEST  ->
##                    <-  CHALLENGE  cookie=X     (and the round trip is the ping)
## QUERY challenge=X  ->
##                    <-  RESULT {...}            (possibly in up to 16 fragments)
## [/codeblock]

enum State { IDLE, CHALLENGING, QUERYING, DONE }

## Which sections to ask for. More sections is a bigger response, and a response over
## 1174 bytes fragments — which on UDP is where losses start to matter.
var sections: PackedStringArray = PackedStringArray(["info"])

## The revision the caller already holds. Non-zero turns this into a conditional
## query that a server with nothing new answers in forty bytes.
var if_rev: int = 0

## How many times to resend a request that went unanswered.
##
## One by default. UDP loses packets and a server browser that reports a server
## offline because one datagram was dropped is one nobody trusts; retrying forever,
## though, is how a refresh of a dead list takes a minute.
var retries: int = 1

var state: State = State.IDLE

var _socket: PacketPeerUDP = null
var _txn: int = 0
var _challenge: int = 0
var _deadline: int = 0
var _sent_at: int = 0
var _attempts_left: int = 0
var _fragments: Array[PackedByteArray] = []
var _response_id: int = -1
var _fragment_total: int = 0


## Opens the socket and sends the first request.
func query_name() -> StringName:
	return &"dqp"

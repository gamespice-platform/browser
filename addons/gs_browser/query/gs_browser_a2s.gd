class_name GSBrowserA2s
extends GSSimBrowserA2s

## The client half of A2S, the twenty-year-old query protocol.
##
## A2S is here for one reason and it is a good enough one: every server-list site,
## chat bot and uptime monitor on earth speaks it, and a great many servers speak
## nothing else. A browser that cannot ask an A2S server anything is a browser that
## shows an empty row for a server that is full.
##
## It is also a protocol whose fields are positional, whose optional extras are
## selected by a bitfield, whose counts are single bytes, and whose multi-packet
## format differs between engine branches. Everything unpleasant in this file is
## unpleasant in the protocol.
##
## [b]The trap worth naming.[/b] A2S's player-count byte is
## [code]humans + bots[/code] — Source has always written it that way and GameSpice Server
## writes it that way — while the bot count has a byte of its own. A browser that
## shows the first number shows a server with eight bots and no people as an
## eight-player server, and the player who joins it finds nobody there.
## [method parse_info] subtracts, and reports [code]players[/code] as humans.

const HEADER_SINGLE := 0xFFFFFFFF
const HEADER_MULTI := 0xFFFFFFFE

const REQUEST_INFO := 0x54            ## 'T'
const REQUEST_PLAYER := 0x55          ## 'U'
const REQUEST_RULES := 0x56           ## 'V'
const REQUEST_PING := 0x69            ## 'i'

const RESPONSE_INFO := 0x49           ## 'I'
const RESPONSE_PLAYER := 0x44         ## 'D'
const RESPONSE_RULES := 0x45          ## 'E'
const RESPONSE_CHALLENGE := 0x41      ## 'A'
const RESPONSE_PING := 0x6A           ## 'j'

## The A2S_INFO payload byte-for-byte.
##
## Part of the wire format rather than a description of anything, so it is spelled
## exactly as the protocol spells it: a server receiving anything else is not being
## asked in A2S, and will answer nothing. GameSpice Server's own responder carries the same
## constant with the same note.
const INFO_PAYLOAD := "Source Engine Query"

const EDF_GAME_ID := 0x01
const EDF_STEAM_ID := 0x10
const EDF_KEYWORDS := 0x20
const EDF_SPECTATOR := 0x40
const EDF_PORT := 0x80

## A response is never allowed to become more than this many packets.
const MAX_SPLIT_PACKETS := 8

## An empty challenge, which is what a first request carries. The server answers
## with [constant RESPONSE_CHALLENGE] and the request is repeated.
const NO_CHALLENGE := -1

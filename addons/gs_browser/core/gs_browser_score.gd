@tool
class_name GSBrowserScore
extends GSSimBrowserScore

## The one "Best" ranking, shared by the server list's Best sort and Quick Play.

const W_PING := 0.35
const W_FILL := 0.30
const W_FRIENDS := 0.20
const W_OFFICIAL := 0.15

## Ping at or above this scores zero.
const PING_CEILING_MS := 300
## Below this fill a server is still warming up; above it, it is filling.
const FILL_SWEET_SPOT := 0.75

## Returned for a server a party cannot fit in; sorts below every real score.
const NO_FIT := -1.0

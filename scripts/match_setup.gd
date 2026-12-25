extends RefCounted
## What the next match is (kept across a scene reload): which map, how hard
## the computer plays, and, when a match is waiting to start after the
## reload, what kind.
##
## The island is built when the scene loads, so picking a different map
## reloads the scene with `pending` set; game_controller.gd then starts that
## match straight away instead of showing the menu.

const Maps := preload("res://scripts/maps.gd")
const DIFFICULTIES := ["easy", "normal", "hard"]

## The map the next field builds (and, after it's built, the one in play).
static var map := "island"
## The map the field in the scene was built with.
static var built_map := ""
## Players in the next match (online rooms can have up to Maps.MAX_PLAYERS)
## and the side (team) each is on: players on one side are allies.
static var players := 2
static var sides: Array = [0, 1]
## How many players the field in the scene was built for.
static var built_players := 2
## "easy", "normal" or "hard" (vs Computer).
static var difficulty := "normal"
## {} or {"mode": "computer" | "tutorial" | "online", "seat": int}.
static var pending := {}
## The campaign chapter to play (mode "tutorial").
static var chapter := 0
## An online match's session, carried across the reload.
static var session: Node = null

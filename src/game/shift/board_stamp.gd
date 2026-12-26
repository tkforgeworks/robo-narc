class_name BoardStamp
extends RefCounted
## Which leaderboard this build's shifts belong to, and the game version they
## were played on. Every finished shift is stamped with both (spec FR-040b).

## The board number. Raise it by one only when tuning or scoring changes so much
## that new scores can't fairly be compared with old ones: the game then starts a
## fresh board and the old scores stay on theirs. test_board_tuning.gd fails when
## gameplay tuning changes, to make this a decision rather than an oversight.
const NUMBER := 1
## The board for shifts that carry no number: every score from before boards
## were numbered. Never changes, whatever NUMBER is.
const FIRST := 1
const UNKNOWN_VERSION := "unknown"


## The version in project.godot, e.g. "0.1.0-rc.1".
static func game_version() -> String:
	var version := str(ProjectSettings.get_setting("application/config/version", "")).strip_edges()
	return UNKNOWN_VERSION if version.is_empty() else version

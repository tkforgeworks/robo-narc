extends GutTest
## Guards the leaderboard against a quiet tuning change (spec FR-040b): the
## gameplay defaults must match the ones recorded for the current board.
##
## When this fails, decide whether the new scores can still be compared fairly
## with the old ones. If not, raise BoardStamp.NUMBER. Either way, then update
## fixtures/board_tuning.cfg to the new values and the board number.

const SNAPSHOT := "res://tests/game/fixtures/board_tuning.cfg"
const GROUPS: Array[String] = ["Shift", "Road", "Bus", "Traffic", "Capture", "Scoring"]
const HINT := "decide whether to raise BoardStamp.NUMBER, then update board_tuning.cfg"

var _snapshot: ConfigFile


func before_each() -> void:
	_snapshot = ConfigFile.new()
	assert_eq(_snapshot.load(SNAPSHOT), OK)


func _gameplay_names(config: TuningConfig) -> PackedStringArray:
	var names := PackedStringArray()
	for group in TunableProperties.grouped(config):
		if GROUPS.has(group["name"]):
			for property: Dictionary in group["properties"]:
				names.append(property["name"])
	return names


## One line per gameplay tunable that differs from the snapshot.
func _changes(config: TuningConfig) -> PackedStringArray:
	var changes := PackedStringArray()
	var names := _gameplay_names(config)
	for property_name in names:
		var value: Variant = config.get(property_name)
		if not _snapshot.has_section_key("tuning", property_name):
			changes.append("%s = %s (new)" % [property_name, var_to_str(value)])
			continue
		var recorded: Variant = _snapshot.get_value("tuning", property_name)
		if not TuningStore.same_value(value, recorded):
			changes.append("%s = %s (was %s)" % [property_name, var_to_str(value), var_to_str(recorded)])
	for property_name in _snapshot.get_section_keys("tuning"):
		if not names.has(property_name):
			changes.append("%s (removed)" % property_name)
	return changes


func test_gameplay_tuning_matches_the_current_board() -> void:
	var changes := _changes(TuningService.load_defaults())
	assert_eq(changes.size(), 0, "gameplay tuning changed: %s; %s" % [", ".join(changes), HINT])
	assert_eq(BoardStamp.NUMBER, int(_snapshot.get_value("board", "number")),
			"board_tuning.cfg was recorded for another board; " + HINT)


func test_every_guarded_group_exists() -> void:
	var found: Array = TunableProperties.grouped(TuningConfig.new()).map(
			func(g: Dictionary) -> String: return g["name"])
	for group in GROUPS:
		assert_true(found.has(group), group)


func test_a_gameplay_change_is_reported_and_a_volume_change_is_not() -> void:
	var config := TuningService.load_defaults()
	config.volume_music_default = 0.1
	assert_eq(_changes(config).size(), 0)
	config.points_correct += 5
	assert_eq(_changes(config).size(), 1)
	assert_string_contains(_changes(config)[0], "points_correct")

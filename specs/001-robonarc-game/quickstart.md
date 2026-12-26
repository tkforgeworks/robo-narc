# Quickstart: Traffic Fighter 3: Next Generation (TF3) Convention Game

Validation guide for the feature. Implementation details are in
[plan.md](plan.md) and tasks.md; contracts are under [contracts/](contracts/).

## Prerequisites

- Godot 4.6.2 stable editor (`Godot_v4.6.2-stable_win64.exe`) on PATH as `godot`,
  or set `GODOT` to its full path.
- Export templates 4.6.2.stable installed (Editor → Manage Export Templates, or
  the PowerShell route in the prototype's `BUILD_WEB.md`).
- Python 3 (only for the local static server).
- Optional: a Supabase project for the shared leaderboard:
  1. Run [contracts/supabase.sql](contracts/supabase.sql) in the project's SQL editor
     (idempotent; creates the private `shifts` table, the anonymous-number trigger,
     and the two RPCs `top_scores` and `submit_shifts`; retires the v1 `scores` table).
     After a schema change, run it again before shipping a build that needs it.
  2. Copy `data/game/leaderboard_config.tres` to
     `data/game/leaderboard_config.local.tres` (gitignored), fill in `base_url`
     (Project URL) and `anon_key` (the **publishable** key, `sb_publishable_...`;
     not the secret key), and set `enabled = true`. The local file wins over the committed one.
     Editor runs and local exports show the board but never submit unless you also set
     `allow_submit = true`. Rows written from the editor carry `client = 'editor'` for
     easy cleanup.
  3. The repository secrets `SUPABASE_URL` and `SUPABASE_ANON_KEY` hold the same two
     values for the release workflow. CI does not use them. Only stable release builds
     submit scores; RCs and tuning builds are read-only.

## Setup

```powershell
git clone <repo> C:\Code\robo-narc
cd C:\Code\robo-narc
godot --headless --path . --import      # imports assets, builds .godot cache
```

## Run the tests

```powershell
godot --headless --path . -s addons/gut/gut_cmdln.gd -gdir=res://tests -ginclude_subdirs -gexit
```

Expected: all tests pass, exit code 0. Pure-logic suites (`test_perspective`,
`test_violation_rules`, `test_name_validator`, `test_profanity_filter`,
`test_rank_calculator`, `test_difficulty_ramp`) need no scene tree.

## Run the game (desktop)

```powershell
godot --path .
```

Or open the project in the editor and press F5. `Main` is the main scene.

## Export and serve the web build

```powershell
New-Item -ItemType Directory -Force build\web | Out-Null
godot --headless --path . --export-release "Web" build\web\index.html
python -m http.server 8000 -d build\web
```

Open `http://localhost:8000`. No cross-origin headers are needed; if the page
complains about SharedArrayBuffer, thread support was accidentally enabled in the
preset.

## Validation scenarios

Each maps to a user story in [spec.md](spec.md). Run every scenario on the web build
at least once; desktop is fine for iteration.

### US1 Play a complete shift

1. Title → Start. Expect 3-2-1 count-in with no vehicles and no box movement.
2. Move the box with WASD; capture a stopped car in the red bus lane while its plate
   is large. Expect `+100 BUS LANE`, plate marked.
3. Capture a moving car. Expect `-25 INNOCENT DRIVER`.
4. Let a curb car inside the bus stop zone pass. Expect `-10 MISSED BUS STOP`.
5. Press capture on a distant plate. Expect `TOO FAR`, no score change.
6. Wait for 00:00. Expect end cue, results screen with score and four counts.

### US2 Tune the game live

1. During a shift press F1. Expect pause and a menu listing every property in
   [contracts/tunables.md](contracts/tunables.md).
2. Set `shift_length_sec` to 20 and `cruise_speed_end` to 60; close. Expect the timer
   and speed to reflect it immediately.
3. Reset to defaults. Expect baseline values.
4. Add `@export var demo_value: float = 1.0` to `TuningConfig`, rerun. Expect it in
   the menu with no other change. Remove it afterwards.
5. On the web debug export, three-finger tap. Expect the same menu.

### US3 Polished scene

1. Watch several spawns: vehicles are sprites in varied styles and colors; stopped
   cars in the road show bright lights, curb cars off, moving cars dim.
2. Toggle `show_plate_rects` in the debug menu; plate overlays sit on each rear.
3. Copy `car1` to `assets/vehicles/car9/` with renamed files; rerun. Expect `car9`
   in the rotation and logged warnings about default style data and the base scene.
   Copy `scenes/game/vehicles/car1.tscn` to `car9.tscn` to author its rectangles.
5. Debug menu: turn on `show_collision_shapes`, then `hide_sprites`. Expect lane
   trapezoids, zone footprints, and per-vehicle body / plate / probe rectangles
   moving with nothing else drawn.
4. During a swerve the backdrop slides with the cars and no edge appears.

### US4 Screens

1. Title shows name, cue sheet, top 20 (or "leaderboard unavailable"), Start /
   About / Settings; Quit hidden on web.
2. About → back. Settings: lower Music to 0; relaunch; still 0.
3. Results: wait 60 s with no input → title. Press a key at 30 s → stays.

### US5 Touch and gamepad

1. Web build on a phone or Chrome device emulation with touch: joystick left gutter,
   button right gutter, none over the road; play a shift.
2. Plug in a gamepad on desktop: stick moves the box, A captures, virtual controls
   hidden.

### US6 Audio

1. Drop any short `.ogg` files named per
   [contracts/asset-conventions.md](contracts/asset-conventions.md) into
   `assets/audio/sfx/`; each event plays once. Remove them; the game is silent and
   logs no errors.
2. Settings SFX 0, Music 1: music only.

### US7 Leaderboard

1. With a configured Supabase project: finish a shift, enter `ava@example.com`,
   `Ava`, `K`; expect "Global rank: #N", `Ava K.` highlighted on the board, and the
   indicator green. Play again with the same email and a lower score: expect
   "(your best: N)" and still one `Ava K.` row.
2. Enter `ava` (bad email), `Ava1`, `A very long name here`, a blocklisted word, a
   two-letter initial, and a name with no email: each refused inline.
3. Play anonymously: the board shows `anonymous NN`; a second anonymous shift gets
   the next number.
4. Disable network (DevTools offline): results appear instantly with "Saved. It will
   post when the board is back online.", the last synced board stays up, and the
   indicator turns red with "1 waiting to post". Go online and return to the title:
   the shift posts in the background and the indicator turns green.

### Changing gameplay tuning

`test_board_tuning.gd` fails when a default in the Shift, Road, Bus, Traffic, Capture,
or Scoring group changes. If new scores can't fairly be compared with old ones, raise
`BoardStamp.NUMBER` to start a fresh board. Either way, update
`tests/game/fixtures/board_tuning.cfg`. The test can't see scoring changes made in code
or plate positions in vehicle scenes, so make the same decision for those yourself.

## Perfect-score simulation

`PerfectShiftSimulator` plays shifts with no input and counts every violator the
miss judge reports, so the ceiling for the current tuning is that count times
`points_correct`. It uses the real spawner, column gaps, ramp, and rules, at
`Engine.time_scale` 20 (about 5 s per shift).

In the editor (F5) or a tuning build: F1 -> "Perfect-score simulation" opens a
debug screen with runs and time-scale spinners. It reads the live tuning, so the
loop is F1 to tweak, Run, read the median, F1 again; save from F1 once happy.

From the command line (`tools/perfect_shift_sim.gd`), after saving in the F1 menu:

```powershell
godot --headless --path . --script tools/perfect_shift_sim.gd -- --runs=100
```

Options after the `--`: `--runs=N`, `--time-scale=X`, `--seed=S`, `--defaults`
(ignore saved overrides), `--set=key=value` (repeatable what-if without touching
the menu), `--out=path` (write the summary tables to a file). Every report line
starts with `[sim]`. The tables give min / p10 / median / p90 / max of the perfect
score, violators per third of the shift (to see where it flattens), and the mix
by violation. CI runs 20 shifts on the shipped defaults and posts the tables to
the run's step summary.

## CI

`.github/workflows/ci.yml` calls the reusable `ci-godot.yml` on every push outside
`main` and every PR into `main` or a release branch. One job runs the tests, posts the
perfect-score tables, then exports the web build in release mode to check that it still
exports and stays under the size limit. The export is discarded: builds are confidential
and run artifacts on a public repo are not. The check reports as `ci / ci`, and a red
check blocks the merge into `main`.

CI does not export Windows or Android. The release workflow builds Windows; export
Android locally.

## Releasing

Never tag by hand, and never edit the version fields yourself: the bump scripts keep
`project.godot` and the Windows and Android versions in `export_presets.cfg` in step.

1. On an up-to-date release branch `vX.Y.Z/main`, run `scripts/release/bump-version.ps1 rc`
   (or the `.sh`). It commits `Release candidate X.Y.Z-rc.N` and pushes.
2. `.github/workflows/release.yml` sees a version with no tag, runs the tests, builds,
   uploads to the private R2 bucket, then publishes a prerelease with notes only, which
   creates the tag. If any step fails there is no release and no tag: fix it and push, or
   re-run.
3. Share a build: `scripts/release/share-build.ps1` (or `.sh`) lists what is stored, and
   `scripts/release/share-build.ps1 0.1.0-rc.1 windows 3` copies a three-day link to the
   clipboard. Links last 7 days at most. It reads a read-only token from 1Password, so it
   needs `op` and the AWS CLI.
4. When an RC is good, run `scripts/release/bump-version.ps1 final`. It opens the PR into
   `main`, and merging that cuts the stable release.
5. After a stable release is published, the `itch` job in `release.yml` pushes its web
   build from R2 to https://tkforgeworks.itch.io/tf3 with butler (channel `html5`, labelled
   with the version). RCs never go there. If the job fails, the release stands: re-run
   only that job, or run `republish-itch` from the Actions tab with the version.
6. Cut the next release branch from the freshly merged `main` and push it. Then delete
   the finished one, which the ruleset blocks: follow "Deleting a finished release
   branch" in the org's `docs/branch-protection-ruleset.md`.

| In the bucket | Holds | Kept |
|---|---|---|
| `rc/tf3/v0.1.0-rc.1/` | `web`, `windows`, `web-tuning`, `windows-tuning` zips | 30 days |
| `stable/tf3/v0.1.0/` | `web`, `windows` zips | always |

On itch.io, each butler channel is one upload on the page, and later pushes update it in
place. After the first push to a page, open its edit screen and tick "This file will be
played in the browser" for that upload (the page's kind must be HTML), then delete any
older hand-made upload. butler cannot do either.

Release notes are generated from commit subjects. To write them by hand instead, commit
`docs/release-notes/v<version>.md` before the version is released. 0.1.0 and its first RC
do this, because their generated notes would list every commit since the project began.

The tuning builds are debug exports with the F1 menu. To play a web zip, unzip it and
serve the folder as above.

The workflow needs the secrets `R2_ACCESS_KEY_ID`, `R2_SECRET_ACCESS_KEY`, `R2_ENDPOINT`,
`SUPABASE_URL`, `SUPABASE_ANON_KEY`, and `BUTLER_API_KEY` (an itch.io API key, also in
1Password; it can act on the whole itch account), and the variable `R2_BUCKET`. Android is off until
`build-android: true` is set in `release.yml`. To test pipeline changes without releasing,
call it from a scratch branch with `dry-run: true`: it builds and uploads under
`rc/tf3/dry-run-<run id>/` and publishes nothing. To rehearse the itch.io push, call
`publish-itch.yml` from a scratch branch with an RC version, `allow-prerelease: true`, and a
separate draft page such as `tkforgeworks/tf3-pipeline-test`, never the live one.

## Android export

Needs JDK 17, the Android SDK (`platform-tools`, `build-tools;35.0.0`,
`platforms;android-35`), and a keystore. Set all three under Editor Settings > Export >
Android, then:

```powershell
godot --headless --path . --export-debug "Android" build/android/TF3.apk
```

`project.godot` must keep `rendering/textures/vram_compression/import_etc2_astc=true`.
Without it the headless Android export silently fails its texture-format check. Our
textures import lossless, so the setting changes nothing for them.

The CI steps that used to build the APK (SDK install, keystore, editor settings) are in
git history: `git show 7191910:.github/workflows/ci.yml`.

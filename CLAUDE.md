# Traffic Fighter 3: Next Generation (TF3)

Evolution of the RoboNarc game prototype (the repo keeps that name). The original prototype lives at
`C:/code/gamedev/robo_narc` (Godot 4.6.2, GDScript) — its `GDD.md` is the
authoritative reference for the existing mechanics and tuning values. See
`README.md` here for the project introduction.

## Tracking

- **Jira project**: TF3, key **ROB** — all work items go there

## Godot Conventions

- **Composition over pure scripting** — let scene composition drive behavior
  wherever possible; scripts support, composition extends
- **Small, well-named, single-purpose scripts** — favor more classes for specific
  tasks over bundling many functions into one script

## Repo Conventions

- **Branching** (org standard, `tkforgeworks/.github/docs/branching-and-release.md`):
  `main` is the released state. Work accumulates on the release branch `vX.Y.Z/main`,
  named for the version it will ship (`git branch -r` shows the active one); topic
  branches are named `vX.Y.Z/ROB-N-short-topic` and PR **into the release branch**,
  never into `main`. The release branch reaches `main` through a release PR
- **Rulesets**: `main` is PR-only with the check `ci / ci` required, no force-push or
  deletion, and no bypass, admins included. Release branches (`v*/main`) only block
  force-push and deletion, because version bumps are pushed to them directly
- **CI**: `.github/workflows/ci.yml` calls the reusable `ci-godot.yml` on every push
  outside `main` and every PR: headless GUT tests, the perfect-score estimate, and a web
  export that is measured and thrown away (constitution Principle V: both files are part
  of the org template)
- **Releases**: `scripts/release/bump-version.{ps1,sh} rc|final` on the release branch;
  never tag by hand or edit version fields directly. `release.yml` builds, stores, and
  tags. Steps are in the Releasing section of `specs/001-robonarc-game/quickstart.md`
- **Builds are confidential**: the source is public, the builds are not. Never upload a
  build as an Actions artifact or attach one to a GitHub release. They go to the private
  R2 bucket only, and logs must never print a credential or share link
- **Leaderboard writes**: only stable release builds submit scores
  (`LeaderboardConfig.allow_submit`, set by `scripts/release/configure-build.sh`)
- **Commit subjects are the changelog**: `ROB-N: Imperative summary`, and
  `ROB-N: Fix ...` for bug fixes. Release notes are generated from them
- **Clean commit history**: only commit when something genuinely needs to be stored; no
  work-in-progress or churn commits. Spec-kit docs under `.specify/` and `specs/` are
  the exception and get brief commits of their own
- **Template layer docs**: `docs/template-extraction.md` lists every `[core]` file and
  how to lift the skeleton into the org starter template (constitution Principle V)
- **Spec-first workflow**: built with [github/spec-kit](https://github.com/spec-kit).
  Constitution at `.specify/memory/constitution.md`; feature artifacts under `specs/`

## Building & Testing

- **Godot**: 4.6.2 stable, GL Compatibility. Console binary on this machine:
  `C:\Program Files\Godot\Godot 4.6.2\Godot_v4.6.2-stable_win64_console.exe`
- **Tests** (GUT 9, headless):
  `godot --headless --path . -s addons/gut/gut_cmdln.gd -gexit`
- **Web export**: `godot --headless --path . --export-release "Web" build/web/index.html`
  then serve `build/web` over localhost (wasm will not run from `file://`)
- **Android export**: needs `rendering/textures/vram_compression/import_etc2_astc=true`
  in `project.godot` or the headless export silently fails. Keep it set; the editor
  strips comments from that file on save, so the explanation lives in the Android section
  of `specs/001-robonarc-game/quickstart.md`
- **Layout**: `src/core/` + `scenes/core/` + `tests/core/` are the game-agnostic
  template layer; `src/game/`, `scenes/game/`, `data/game/` are TF3. Art lives
  under `assets/` per `specs/001-robonarc-game/contracts/asset-conventions.md`;
  drop-in vehicle variants go in `assets/vehicles/<style>/` with an inherited scene in
  `scenes/game/vehicles/<style>.tscn` (plate, body, and probe rectangles are authored there)

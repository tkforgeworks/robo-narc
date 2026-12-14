#Requires -Version 7
<#
.SYNOPSIS
  [core] Sets the version for a release candidate or a stable release and pushes
  the commit; release.yml does the rest. Same behaviour as bump-version.sh: keep
  them in step. Ported from tkforgeworks/.github/scripts/release/, with the
  version in Godot's files instead of pubspec.yaml.

.DESCRIPTION
  No git tag is created here: release.yml creates it when it publishes.

  rc     On a release branch vX.Y.Z/main: set X.Y.Z-rc.N (N = one past the
         highest existing rc tag or the current rc), commit
         "Release candidate X.Y.Z-rc.N", push.
  final  On the release branch: set X.Y.Z, commit "X.Y.Z", push, and open the
         release PR into the default branch if there is none. The stable
         release is cut when it merges.

  Both raise the build number by one. What gets written:
    project.godot       config/version                        X.Y.Z[-rc.N]
    export_presets.cfg  version/code (Android)                BUILD
                        file_version, product_version (exe)   X.Y.Z.BUILD
  Windows versions are numeric because Godot cannot stamp "-rc.N".

  The base version comes from the branch name. Pass -Version to override it when
  the branch is not named that way.

.EXAMPLE
  scripts/release/bump-version.ps1 rc
  scripts/release/bump-version.ps1 final
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory, Position = 0)][ValidateSet('rc', 'final')][string]$Mode,
    [Parameter(Position = 1)][ValidatePattern('^\d+\.\d+\.\d+$')][string]$Version
)

$ErrorActionPreference = 'Stop'
$root = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
Set-Location $root
$project = Join-Path $root 'project.godot'
$presets = Join-Path $root 'export_presets.cfg'

$branch = (git rev-parse --abbrev-ref HEAD).Trim()
$defaultBranch = (git symbolic-ref --short refs/remotes/origin/HEAD 2>$null) -replace '^origin/', ''
if (-not $defaultBranch) { $defaultBranch = 'main' }
if ($branch -eq $defaultBranch) {
    throw "Releases are cut from a release branch (vX.Y.Z/main), never from $defaultBranch. Check out the release branch first"
}
if (git status --porcelain --untracked-files=no) {
    throw 'There are uncommitted changes. Commit or stash them first'
}

# Every field must exist exactly once, or the replacement below would miss it
# or hit the wrong preset.
function Read-Field([string]$Path, [string]$Key) {
    $found = [regex]::Matches((Get-Content $Path -Raw), "(?m)^$([regex]::Escape($Key))=""?([^""\r\n]*)""?\r?$")
    if ($found.Count -ne 1) { throw "$(Split-Path $Path -Leaf) must set $Key exactly once (found $($found.Count))" }
    $found[0].Groups[1].Value
}
$current = Read-Field $project 'config/version'
$build = [int](Read-Field $presets 'version/code')
$null = Read-Field $presets 'application/file_version'
$null = Read-Field $presets 'application/product_version'

if ($current -notmatch '^(\d+\.\d+\.\d+)(?:-rc\.(\d+))?$') { throw "config/version '$current' is not X.Y.Z[-rc.N]" }
$currentBase, $currentRc = $Matches[1], [int]($Matches[2] ?? 0)

$base = if ($Version) { $Version }
elseif ($branch -match '^v(\d+\.\d+\.\d+)/main$') { $Matches[1] }
else { $currentBase }
if ($currentBase -ne $base) { $currentRc = 0 }
$build += 1

# Tags are created remotely by CI: refresh before numbering the RC.
git fetch --tags --quiet origin
if ($LASTEXITCODE) { Write-Warning 'Could not fetch tags: RC numbering uses local tags only' }

if (git tag --list "v$base") { throw "Tag v$base already exists: $base has shipped" }
if ($Mode -eq 'rc') {
    $highest = $currentRc
    foreach ($tag in (git tag --list "v$base-rc.*")) {
        if ($tag -match '-rc\.(\d+)$' -and [int]$Matches[1] -gt $highest) { $highest = [int]$Matches[1] }
    }
    $next = "$base-rc.$($highest + 1)"
    $message = "Release candidate $next"
} else {
    $next = $base
    $message = $next
}

Write-Host "Bumping $current to $next (build $build)"
(Get-Content $project -Raw) -replace '(?m)^config/version=[^\r\n]*', "config/version=""$next""" |
    Set-Content -Path $project -NoNewline
(Get-Content $presets -Raw) -replace '(?m)^version/code=[^\r\n]*', "version/code=$build" `
    -replace '(?m)^application/(file|product)_version=[^\r\n]*', "application/`${1}_version=""$base.$build""" |
    Set-Content -Path $presets -NoNewline
git add project.godot export_presets.cfg
git commit -m $message
if ($LASTEXITCODE) { throw 'git commit failed' }

Write-Host "Pushing $branch"
git push -u origin $branch
if ($LASTEXITCODE) { throw 'git push failed' }

if ($Mode -eq 'rc') {
    Write-Host "release.yml will build $next and publish the prerelease (CI creates tag v$next)"
} else {
    $open = gh pr list --head $branch --base $defaultBranch --json number --jq length
    if ($LASTEXITCODE) { throw 'gh pr list failed' }
    if ([int]$open -gt 0) {
        Write-Host 'Pull request already exists: pushed update'
    } else {
        Write-Host "Creating pull request into $defaultBranch"
        gh pr create --base $defaultBranch --head $branch --title "Release $next" --body "Release $next. Merging cuts the stable release."
        if ($LASTEXITCODE) { throw 'gh pr create failed' }
    }
}

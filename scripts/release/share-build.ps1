#Requires -Version 7
<#
.SYNOPSIS
  [core] Lists the builds in the private R2 bucket, or makes a share link for one.

.DESCRIPTION
  A link works for anyone who has it until it expires (7 days at most) or the
  build is deleted (RCs: 30 days after upload). It cannot be recalled early
  except by revoking the read token, so treat it like a password: never put one
  in a ticket, a commit, or a workflow log.

  Needs the AWS CLI and a read-only R2 token (Object Read only, this bucket
  only) in three user-level environment variables: R2_READ_ACCESS_KEY_ID,
  R2_READ_SECRET_ACCESS_KEY, R2_ENDPOINT.

.EXAMPLE
  scripts/release/share-build.ps1
  Lists every stored build.

.EXAMPLE
  scripts/release/share-build.ps1 0.1.0-rc.1 windows -Days 3
  Copies a three-day link for that build to the clipboard.
#>
[CmdletBinding()]
param(
    [Parameter(Position = 0)][ValidatePattern('^\d+\.\d+\.\d+(-rc\.\d+)?$')][string]$Version,
    [Parameter(Position = 1)][ValidateSet('web', 'windows', 'web-tuning', 'windows-tuning', 'android')][string]$Target = 'web',
    [ValidateRange(1, 7)][int]$Days = 7,
    [string]$BuildName = 'tf3',
    [string]$Bucket = 'tkfw-game-builds'
)

$ErrorActionPreference = 'Stop'

# A variable set after this terminal opened is only visible in the user scope.
function Read-Setting([string]$Name) {
    $value = [Environment]::GetEnvironmentVariable($Name) ?? [Environment]::GetEnvironmentVariable($Name, 'User')
    if (-not $value) { throw "$Name is not set. See the notes at the top of this script" }
    $value.Trim()
}
$endpoint = Read-Setting 'R2_ENDPOINT'

# Only this token is used, whatever AWS profile or session the terminal has.
$settings = @{
    AWS_ACCESS_KEY_ID     = Read-Setting 'R2_READ_ACCESS_KEY_ID'
    AWS_SECRET_ACCESS_KEY = Read-Setting 'R2_READ_SECRET_ACCESS_KEY'
    AWS_DEFAULT_REGION    = 'auto'
    AWS_REGION            = 'auto'
    AWS_SESSION_TOKEN     = $null
    AWS_PROFILE           = $null
}
$saved = @{}
foreach ($name in $settings.Keys) {
    $saved[$name] = [Environment]::GetEnvironmentVariable($name)
    [Environment]::SetEnvironmentVariable($name, $settings[$name])
}
try {
    if (-not $Version) {
        foreach ($channel in 'stable', 'rc') {
            aws s3 ls "s3://$Bucket/$channel/$BuildName/" --recursive --human-readable --endpoint-url $endpoint
        }
        return
    }
    $channel = $Version -match '-rc\.' ? 'rc' : 'stable'
    $key = "$channel/$BuildName/v$Version/$BuildName-v$Version-$Target.zip"
    # Presigning works for any name, so check that the build is really there.
    $null = aws s3api head-object --bucket $Bucket --key $key --endpoint-url $endpoint
    if ($LASTEXITCODE) { throw "Could not find $key (wrong version or target, expired, or a token problem)" }
    $link = aws s3 presign "s3://$Bucket/$key" --expires-in ($Days * 86400) --endpoint-url $endpoint
    if ($LASTEXITCODE) { throw 'Could not create the link' }
    Set-Clipboard $link
    Write-Host "Link to $key copied to the clipboard. It expires $((Get-Date).AddDays($Days).ToString('g'))."
} finally {
    foreach ($name in $saved.Keys) { [Environment]::SetEnvironmentVariable($name, $saved[$name]) }
}

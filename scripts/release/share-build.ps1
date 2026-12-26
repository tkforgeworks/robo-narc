#Requires -Version 7
<#
.SYNOPSIS
  [core] Lists the builds in the private R2 bucket, or makes a share link for one.
  Same behaviour as share-build.sh: keep them in step.

.DESCRIPTION
  A link works for anyone who has it until it expires (7 days at most) or the
  build is deleted (RCs: 30 days after upload). It cannot be recalled early
  except by revoking the read token, so treat it like a password: never put one
  in a ticket, a commit, or a workflow log.

  Needs the AWS CLI and the 1Password CLI (op), signed in. The read-only R2 token
  (Object Read only, this bucket only) is read from 1Password on every run and
  never stored. Item fields: username (access key ID), credential (secret access
  key), url (https://<account>.r2.cloudflarestorage.com), bucket-name.
  With more than one 1Password account, set OP_ACCOUNT.

.EXAMPLE
  scripts/release/share-build.ps1
  Lists every stored build.

.EXAMPLE
  scripts/release/share-build.ps1 0.1.0-rc.1 windows 3
  Copies a three-day link for that build to the clipboard.
#>
[CmdletBinding()]
param(
    [Parameter(Position = 0)][ValidatePattern('^\d+\.\d+\.\d+(-rc\.\d+)?$')][string]$Version,
    [Parameter(Position = 1)][ValidateSet('web', 'windows', 'web-tuning', 'windows-tuning', 'android')][string]$Target = 'web',
    [Parameter(Position = 2)][ValidateRange(1, 7)][int]$Days = 7
)

$ErrorActionPreference = 'Stop'

$buildName = 'tf3'
$opItem = 'op://Private/tkfw-game-builds-ro'

foreach ($tool in 'aws', 'op') {
    if (-not (Get-Command $tool -ErrorAction SilentlyContinue)) { throw "$tool is not installed" }
}
function Read-Secret([string]$Field) {
    $value = op read "$opItem/$Field"
    if ($LASTEXITCODE -or -not $value) { throw "Could not read $Field from $opItem" }
    $value
}
$bucket = Read-Secret 'bucket-name'
$endpoint = Read-Secret 'url'

# PowerShell turns $null into '', and the AWS CLI rejects an empty AWS_PROFILE.
function Set-EnvValue([string]$Name, $Value) {
    if ($null -eq $Value) { Remove-Item "Env:$Name" -ErrorAction Ignore }
    else { Set-Item "Env:$Name" $Value }
}

# Only this token is used, whatever AWS profile or session the terminal has.
$settings = @{
    AWS_ACCESS_KEY_ID     = Read-Secret 'username'
    AWS_SECRET_ACCESS_KEY = Read-Secret 'credential'
    AWS_DEFAULT_REGION    = 'auto'
    AWS_REGION            = 'auto'
    AWS_SESSION_TOKEN     = $null
    AWS_PROFILE           = $null
}
$saved = @{}
foreach ($name in $settings.Keys) {
    $saved[$name] = [Environment]::GetEnvironmentVariable($name)
    Set-EnvValue $name $settings[$name]
}
try {
    if (-not $Version) {
        # Exit code 1 only means that nothing matched.
        $builds = aws s3 ls "s3://$bucket" --recursive --human-readable --endpoint-url $endpoint
        if ($LASTEXITCODE -gt 1) { throw 'Could not list the bucket' }
        $builds = $builds | Where-Object { $_ -like "*/$buildName/*" }
        if ($builds) { $builds } else { "No $buildName builds are stored" }
        return
    }
    $channel = $Version -match '-rc\.' ? 'rc' : 'stable'
    $key = "$channel/$buildName/v$Version/$buildName-v$Version-$Target.zip"
    # Presigning works for any name, so check that the build is really there.
    $null = aws s3api head-object --bucket $bucket --key $key --endpoint-url $endpoint
    if ($LASTEXITCODE) { throw "Could not find $key (wrong version or target, expired, or a token problem)" }
    $link = aws s3 presign "s3://$bucket/$key" --expires-in ($Days * 86400) --endpoint-url $endpoint
    if ($LASTEXITCODE) { throw 'Could not create the link' }
    Set-Clipboard $link
    Write-Host "Link to $key copied to the clipboard."
    Write-Host "It expires in $Days day(s)."
} finally {
    foreach ($name in $saved.Keys) { Set-EnvValue $name $saved[$name] }
}

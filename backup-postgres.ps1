[CmdletBinding()]
param(
    [Parameter(Mandatory)]
    [ValidatePattern('^[A-Za-z0-9][A-Za-z0-9_.-]*$')]
    [string]$PostgresContainer,

    [Parameter(Mandatory)]
    [ValidatePattern('^[a-z_][a-z0-9_]{0,62}$')]
    [string]$Database,

    [Parameter(Mandatory)]
    [ValidatePattern('^[a-z_][a-z0-9_]{0,62}$')]
    [string]$DatabaseUser,

    [string]$OutputDirectory = (Join-Path $PSScriptRoot '.local-backups')
)

$ErrorActionPreference = 'Stop'

if (-not (Get-Command docker -ErrorAction SilentlyContinue)) {
    throw 'Docker CLI was not found.'
}

$image = & docker inspect --format '{{.Config.Image}}' $PostgresContainer 2>$null
if ($LASTEXITCODE -ne 0 -or $image -notmatch '^postgres(?::|$)') {
    throw "Container '$PostgresContainer' is not a running PostgreSQL container."
}

$running = & docker inspect --format '{{.State.Running}}' $PostgresContainer 2>$null
if ($LASTEXITCODE -ne 0 -or $running -ne 'true') {
    throw "PostgreSQL container '$PostgresContainer' is not running."
}

$probe = & docker exec $PostgresContainer psql -X -U $DatabaseUser -d $Database -Atqc 'SELECT 1' 2>$null
if ($LASTEXITCODE -ne 0 -or $probe -ne '1') {
    throw "Could not connect to database '$Database' as '$DatabaseUser'."
}

$directory = [System.IO.Path]::GetFullPath($OutputDirectory)
New-Item -ItemType Directory -Path $directory -Force | Out-Null
$version = & docker exec $PostgresContainer psql -X -U $DatabaseUser -d $Database -Atqc 'SHOW server_version'
if ($LASTEXITCODE -ne 0) {
    throw 'Could not read PostgreSQL version metadata; no backup was started.'
}

$stamp = [DateTime]::UtcNow.ToString('yyyyMMddTHHmmssfffZ')
$fileName = "${Database}_${stamp}.dump"
$backupPath = Join-Path $directory $fileName
$temporaryPath = "$backupPath.$([Guid]::NewGuid().ToString('N')).tmp"

$startInfo = [System.Diagnostics.ProcessStartInfo]::new()
$startInfo.FileName = 'docker'
$startInfo.Arguments = "exec $PostgresContainer pg_dump -Fc --no-owner --no-acl -U $DatabaseUser --dbname=$Database"
$startInfo.UseShellExecute = $false
$startInfo.RedirectStandardOutput = $true
$startInfo.RedirectStandardError = $true
$process = [System.Diagnostics.Process]::new()
$process.StartInfo = $startInfo

try {
    if (-not $process.Start()) {
        throw 'Could not start pg_dump.'
    }

    $errorTask = $process.StandardError.ReadToEndAsync()
    $stream = [System.IO.File]::Open($temporaryPath, [System.IO.FileMode]::CreateNew, [System.IO.FileAccess]::Write, [System.IO.FileShare]::None)
    try {
        $process.StandardOutput.BaseStream.CopyTo($stream)
    } finally {
        $stream.Dispose()
    }
    $process.WaitForExit()
    $processError = $errorTask.GetAwaiter().GetResult()
    if ($process.ExitCode -ne 0) {
        throw "pg_dump failed with exit code $($process.ExitCode): $processError"
    }
    if ((Get-Item -LiteralPath $temporaryPath).Length -eq 0) {
        throw 'pg_dump produced an empty archive.'
    }
    Move-Item -LiteralPath $temporaryPath -Destination $backupPath -ErrorAction Stop
} catch {
    if (Test-Path -LiteralPath $temporaryPath) {
        Remove-Item -LiteralPath $temporaryPath -Force
    }
    throw
} finally {
    $process.Dispose()
    }

    $hash = (Get-FileHash -LiteralPath $backupPath -Algorithm SHA256).Hash.ToLowerInvariant()

    $manifest = [ordered]@{
    formatVersion = 1
    fileName = $fileName
    database = $Database
    databaseUser = $DatabaseUser
    createdUtc = [DateTime]::UtcNow.ToString('o')
    postgresVersion = ($version | Out-String).Trim()
    sha256 = $hash
}
$manifestPath = "$backupPath.manifest.json"
$manifestTemporaryPath = "$manifestPath.$([Guid]::NewGuid().ToString('N')).tmp"
[System.IO.File]::WriteAllText(
    $manifestTemporaryPath,
    ($manifest | ConvertTo-Json -Depth 3),
    [System.Text.UTF8Encoding]::new($false)
)
Move-Item -LiteralPath $manifestTemporaryPath -Destination $manifestPath -ErrorAction Stop

Write-Host "PostgreSQL backup created: $backupPath"
Write-Host "SHA-256: $hash"
Write-Output $backupPath

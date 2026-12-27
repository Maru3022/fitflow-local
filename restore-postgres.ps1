[CmdletBinding()]
param(
    [Parameter(Mandatory)]
    [ValidatePattern('^[A-Za-z0-9][A-Za-z0-9_.-]*$')]
    [string]$PostgresContainer,

    [Parameter(Mandatory)]
    [ValidatePattern('^[a-z_][a-z0-9_]{0,62}$')]
    [string]$DatabaseUser,

    [Parameter(Mandatory)]
    [ValidatePattern('^fitflow_restore_[a-z0-9_]{1,48}$')]
    [string]$TargetDatabase,

    [Parameter(Mandatory)]
    [string]$BackupFile
)

$ErrorActionPreference = 'Stop'

if (-not (Get-Command docker -ErrorAction SilentlyContinue)) {
    throw 'Docker CLI was not found.'
}

$archivePath = [System.IO.Path]::GetFullPath($BackupFile)
if (-not (Test-Path -LiteralPath $archivePath -PathType Leaf)) {
    throw "Backup archive was not found: $archivePath"
}

$manifestPath = "$archivePath.manifest.json"
if (-not (Test-Path -LiteralPath $manifestPath -PathType Leaf)) {
    throw "Backup manifest was not found: $manifestPath"
}

$manifest = Get-Content -LiteralPath $manifestPath -Raw | ConvertFrom-Json
if ($manifest.formatVersion -ne 1 -or $manifest.fileName -ne [System.IO.Path]::GetFileName($archivePath)) {
    throw 'Backup manifest is invalid or does not match the archive.'
}
if ($manifest.databaseUser -ne $DatabaseUser) {
    throw "Backup was created for database user '$($manifest.databaseUser)'; specify that user to restore it."
}

$actualHash = (Get-FileHash -LiteralPath $archivePath -Algorithm SHA256).Hash.ToLowerInvariant()
if ($actualHash -ne $manifest.sha256) {
    throw 'Backup SHA-256 does not match its manifest; refusing to restore.'
}

$image = & docker inspect --format '{{.Config.Image}}' $PostgresContainer 2>$null
if ($LASTEXITCODE -ne 0 -or $image -notmatch '^postgres(?::|$)') {
    throw "Container '$PostgresContainer' is not a running PostgreSQL container."
}
$running = & docker inspect --format '{{.State.Running}}' $PostgresContainer 2>$null
if ($LASTEXITCODE -ne 0 -or $running -ne 'true') {
    throw "PostgreSQL container '$PostgresContainer' is not running."
}
$mountsJson = & docker inspect --format '{{json .Mounts}}' $PostgresContainer 2>$null
if ($LASTEXITCODE -ne 0) {
    throw "Could not inspect storage mounts for '$PostgresContainer'."
}
$mounts = @($mountsJson | ConvertFrom-Json)
$persistentDataMount = @($mounts | Where-Object {
    $_.Type -ne 'tmpfs' -and $_.Destination -match '^/var/lib/postgresql(?:/data(?:/|$)|$)'
})
if ($persistentDataMount.Count -gt 0) {
    throw "Refusing to restore into '$PostgresContainer': PostgreSQL data is on a persistent mount. Use an isolated container without persistent data mounts."
}

$connection = & docker exec $PostgresContainer psql -X -U $DatabaseUser -d postgres -Atqc 'SELECT 1' 2>$null
if ($LASTEXITCODE -ne 0 -or $connection -ne '1') {
    throw "Could not connect to the target PostgreSQL container as '$DatabaseUser'."
}

$existing = & docker exec $PostgresContainer psql -X -U $DatabaseUser -d postgres -Atqc "SELECT count(*) FROM pg_database WHERE datname = '$TargetDatabase'"
if ($LASTEXITCODE -ne 0) {
    throw 'Could not verify that the target database does not already exist.'
}
if (($existing | Out-String).Trim() -ne '0') {
    throw "Target database '$TargetDatabase' already exists; refusing to overwrite it."
}

function Invoke-ArchiveCommand {
    param(
        [Parameter(Mandatory)][string[]]$DockerArguments,
        [Parameter(Mandatory)][string]$Archive,
        [Parameter(Mandatory)][string]$Description
    )

    $startInfo = [System.Diagnostics.ProcessStartInfo]::new()
    $startInfo.FileName = 'docker'
    $startInfo.Arguments = $DockerArguments -join ' '
    $startInfo.UseShellExecute = $false
    $startInfo.RedirectStandardInput = $true
    $startInfo.RedirectStandardOutput = $true
    $startInfo.RedirectStandardError = $true
    $process = [System.Diagnostics.Process]::new()
    $process.StartInfo = $startInfo

    try {
        if (-not $process.Start()) {
            throw "Could not start $Description."
        }

        $outputTask = $process.StandardOutput.ReadToEndAsync()
        $errorTask = $process.StandardError.ReadToEndAsync()
        $archiveStream = [System.IO.File]::OpenRead($Archive)
        try {
            $archiveStream.CopyTo($process.StandardInput.BaseStream)
        } finally {
            $archiveStream.Dispose()
            $process.StandardInput.Close()
        }
        $process.WaitForExit()
        $output = $outputTask.GetAwaiter().GetResult()
        $processError = $errorTask.GetAwaiter().GetResult()
        if ($process.ExitCode -ne 0) {
            throw "$Description failed with exit code $($process.ExitCode): $processError"
        }
        return $output
    } finally {
        $process.Dispose()
    }
}

$listArguments = @('exec', '-i', $PostgresContainer, 'pg_restore', '--list')
[void](Invoke-ArchiveCommand -DockerArguments $listArguments -Archive $archivePath -Description 'Archive validation')

& docker exec $PostgresContainer createdb -U $DatabaseUser --template=template0 --owner=$DatabaseUser $TargetDatabase
if ($LASTEXITCODE -ne 0) {
    throw "Could not create new target database '$TargetDatabase'. No existing database was changed."
}

$restoreArguments = @(
    'exec', '-i', $PostgresContainer, 'pg_restore',
    '--exit-on-error', '--no-owner', '--no-acl',
    "--username=$DatabaseUser", "--dbname=$TargetDatabase"
)
try {
    [void](Invoke-ArchiveCommand -DockerArguments $restoreArguments -Archive $archivePath -Description 'PostgreSQL restore')
} catch {
    throw "Restore into '$TargetDatabase' failed. The new target was retained for diagnosis; no existing database was overwritten. $($_.Exception.Message)"
}

$restoredDatabase = & docker exec $PostgresContainer psql -X -U $DatabaseUser -d $TargetDatabase -Atqc 'SELECT current_database()'
if ($LASTEXITCODE -ne 0 -or ($restoredDatabase | Out-String).Trim() -ne $TargetDatabase) {
    throw "Restore command completed, but the target database '$TargetDatabase' failed its connection check."
}

Write-Host "PostgreSQL backup restored to new database '$TargetDatabase'. Existing databases were not overwritten."
Write-Host 'Run application-specific integrity queries before switching any service to the restored database.'
Write-Output $TargetDatabase

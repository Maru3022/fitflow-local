$ErrorActionPreference = 'Stop'
# Stop preserves the named volumes and existing container definitions.
$root = Split-Path -Parent $MyInvocation.MyCommand.Path
Set-Location $root
docker compose -f compose.yaml stop
if ($LASTEXITCODE -ne 0) { throw 'Could not stop FitFlow.' }


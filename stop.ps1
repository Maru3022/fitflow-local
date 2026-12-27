$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $MyInvocation.MyCommand.Path
Set-Location $root
docker compose -f compose.yaml stop
if ($LASTEXITCODE -ne 0) { throw 'Could not stop FitFlow.' }


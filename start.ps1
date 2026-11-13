$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $MyInvocation.MyCommand.Path
Set-Location $root

if (-not (Get-Command docker -ErrorAction SilentlyContinue)) {
    throw 'Docker was not found. Install and start Docker Desktop, then try again.'
}

if (-not (Test-Path .env)) {
    Copy-Item -LiteralPath .env.example -Destination .env
    Write-Host 'Created .env with local development defaults.' -ForegroundColor Yellow
}

docker compose -f compose.yaml up --build --wait --wait-timeout 480
if ($LASTEXITCODE -ne 0) { throw 'Docker Compose could not start FitFlow.' }

$health = Invoke-RestMethod -Uri 'http://localhost:8075/actuator/health' -TimeoutSec 10
if ($health.status -ne 'UP') { throw 'The API Gateway is not healthy after Compose startup.' }

$appPort = if ($env:APP_PORT) { $env:APP_PORT } else { '5173' }
$configuredPort = Get-Content .env | Where-Object { $_ -match '^APP_PORT=' } | Select-Object -Last 1
if ($configuredPort) { $appPort = ($configuredPort -split '=', 2)[1].Trim() }
$frontend = Invoke-WebRequest -UseBasicParsing -Uri "http://localhost:$appPort" -TimeoutSec 10
if ($frontend.StatusCode -ne 200) { throw 'The frontend is not available after Compose startup.' }

Write-Host 'FitFlow is ready: http://localhost:5173' -ForegroundColor Green
Write-Host 'Mail: http://localhost:8025 | Traces: http://localhost:9411'


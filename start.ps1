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

function Get-EnvValue {
    param([Parameter(Mandatory)][string]$Name)

    $entry = Get-Content -LiteralPath .env |
        Where-Object { $_ -match "^$([regex]::Escape($Name))=" } |
        Select-Object -Last 1
    if (-not $entry) { return $null }
    return ($entry -split '=', 2)[1].Trim()
}

function New-LocalSecret {
    $bytes = [byte[]]::new(48)
    $generator = [System.Security.Cryptography.RandomNumberGenerator]::Create()
    try {
        $generator.GetBytes($bytes)
    } finally {
        $generator.Dispose()
    }
    return [Convert]::ToBase64String($bytes)
}

function Ensure-LocalSecret {
    param([Parameter(Mandatory)][string]$Name)

    $value = Get-EnvValue -Name $Name
    if ($value -and $value.Length -ge 32 -and $value -notmatch '^(replace-|change-me|local-disabled)') {
        return
    }

    $secret = New-LocalSecret
    $lines = [System.Collections.Generic.List[string]](Get-Content -LiteralPath .env)
    $replaced = $false
    for ($index = 0; $index -lt $lines.Count; $index++) {
        if ($lines[$index] -match "^$([regex]::Escape($Name))=") {
            $lines[$index] = "$Name=$secret"
            $replaced = $true
        }
    }
    if (-not $replaced) {
        $lines.Add("$Name=$secret")
    }
    Set-Content -LiteralPath .env -Value $lines -Encoding utf8
    Write-Host "Generated $Name in .env." -ForegroundColor Yellow
}

Ensure-LocalSecret -Name 'JWT_SECRET'
Ensure-LocalSecret -Name 'INTERNAL_GATEWAY_SECRET'
Ensure-LocalSecret -Name 'POSTGRES_PASSWORD'
Ensure-LocalSecret -Name 'TRAINING_DB_PASSWORD'
Ensure-LocalSecret -Name 'TRAINS_DB_PASSWORD'
Ensure-LocalSecret -Name 'NUTRITION_DB_PASSWORD'
Ensure-LocalSecret -Name 'NOTIFICATION_DB_PASSWORD'
Ensure-LocalSecret -Name 'SAGA_DB_PASSWORD'
Ensure-LocalSecret -Name 'RECOMMENDATION_DB_PASSWORD'
Ensure-LocalSecret -Name 'SPRING_MAIL_PASSWORD'
Ensure-LocalSecret -Name 'GRAFANA_ADMIN_PASSWORD'
Ensure-LocalSecret -Name 'POSTGRES_EXPORTER_PASSWORD'

$previousErrorActionPreference = $ErrorActionPreference
$ErrorActionPreference = 'Continue'
docker info *> $null
$dockerInfoExitCode = $LASTEXITCODE
$ErrorActionPreference = $previousErrorActionPreference
if ($dockerInfoExitCode -ne 0) {
    throw 'Docker Desktop is installed but its engine is unavailable. Start Docker Desktop and try again.'
}

# A cold build downloads dependencies for nine images. Keeping this bounded avoids
# exhausting slow links, VPN/proxy connection pools, and Docker Desktop memory.
if (-not $env:COMPOSE_PARALLEL_LIMIT) {
    $env:COMPOSE_PARALLEL_LIMIT = '2'
}

docker compose -f compose.yaml -f compose.runtime-limits.yaml up --build --wait --wait-timeout 480
if ($LASTEXITCODE -ne 0) { throw 'Docker Compose could not start FitFlow.' }

$health = Invoke-RestMethod -Uri 'http://localhost:8081/actuator/health' -TimeoutSec 10
if ($health.status -ne 'UP') { throw 'The API Gateway is not healthy after Compose startup.' }

$appPort = '5173'
$configuredPort = Get-Content .env | Where-Object { $_ -match '^APP_PORT=' } | Select-Object -Last 1
if ($configuredPort) { $appPort = ($configuredPort -split '=', 2)[1].Trim() }
if ($env:APP_PORT) { $appPort = $env:APP_PORT }
$frontend = Invoke-WebRequest -UseBasicParsing -Uri "http://localhost:$appPort" -TimeoutSec 10
if ($frontend.StatusCode -ne 200) { throw 'The frontend is not available after Compose startup.' }

Write-Host "FitFlow is ready: http://localhost:$appPort" -ForegroundColor Green
Write-Host 'Mail: http://localhost:8025 | Zipkin: http://localhost:9411 | Jaeger: http://localhost:16686'
Write-Host 'Prometheus: http://localhost:9090 | Alertmanager: http://localhost:9093 | Grafana: http://localhost:3000'


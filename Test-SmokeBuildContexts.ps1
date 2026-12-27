param(
    [string]$EnvFile = ".env.smoke"
)

$ErrorActionPreference = "Stop"
$repositoryRoot = $PSScriptRoot

if (-not [IO.Path]::IsPathRooted($EnvFile)) {
    $EnvFile = Join-Path $repositoryRoot $EnvFile
}

$smokeEnvironment = @{}
foreach ($line in Get-Content -LiteralPath $EnvFile) {
    if ($line -match '^([^#=]+)=(.*)$') {
        $smokeEnvironment[$matches[1]] = $matches[2]
    }
}
$projectName = [string]$smokeEnvironment["SMOKE_PROJECT_NAME"]
if ($projectName -notmatch '^fitflow-smoke-[0-9a-f]{12}$') {
    throw "SMOKE_PROJECT_NAME must match fitflow-smoke-<12 lowercase hex characters>"
}
foreach ($requiredValue in @("FITFLOW_NETWORK_NAME", "FITFLOW_SHARED_DOCKERFILE", "FITFLOW_EUREKA_CONTEXT", "FITFLOW_GATEWAY_CONTEXT", "FITFLOW_TRAINING_CONTEXT", "FITFLOW_TRAINS_CONTEXT", "JWT_SECRET", "INTERNAL_GATEWAY_SECRET", "POSTGRES_PASSWORD", "SPRING_MAIL_PASSWORD", "TRAINING_DB_PASSWORD", "TRAINS_DB_PASSWORD", "NUTRITION_DB_PASSWORD", "NOTIFICATION_DB_PASSWORD", "SAGA_DB_PASSWORD", "RECOMMENDATION_DB_PASSWORD", "GRAFANA_ADMIN_PASSWORD")) {
    if ([string]::IsNullOrWhiteSpace([string]$smokeEnvironment[$requiredValue])) {
        throw "$requiredValue is missing from $EnvFile"
    }
}
if ([string]$smokeEnvironment["FITFLOW_NETWORK_NAME"] -ne "${projectName}_default") {
    throw "FITFLOW_NETWORK_NAME must equal the isolated smoke default network"
}
$credentialNames = @("JWT_SECRET", "INTERNAL_GATEWAY_SECRET", "POSTGRES_PASSWORD", "SPRING_MAIL_PASSWORD", "TRAINING_DB_PASSWORD", "TRAINS_DB_PASSWORD", "NUTRITION_DB_PASSWORD", "NOTIFICATION_DB_PASSWORD", "SAGA_DB_PASSWORD", "RECOMMENDATION_DB_PASSWORD", "GRAFANA_ADMIN_PASSWORD")
$credentialValues = @($credentialNames | ForEach-Object { [string]$smokeEnvironment[$_] })
if (@($credentialValues | Where-Object { $_.Length -lt 32 }).Count -gt 0) {
    throw "All smoke credentials must contain at least 32 characters"
}
if (@($credentialValues | Select-Object -Unique).Count -ne $credentialValues.Count) {
    throw "Smoke credentials must use distinct random values"
}

$configOutput = & docker compose --env-file $EnvFile -f (Join-Path $repositoryRoot "compose.yaml") -f (Join-Path $repositoryRoot "compose.smoke.yaml") config --format json
if ($LASTEXITCODE -ne 0) {
    throw "docker compose config failed; no containers were started"
}
$config = ($configOutput -join [Environment]::NewLine) | ConvertFrom-Json
if ([string]$config.name -ne $projectName) {
    throw "Compose project name does not match the isolated smoke name"
}
if ([string]$config.networks.default.name -ne "${projectName}_default") {
    throw "Compose default network is not isolated to the smoke project"
}

foreach ($serviceName in @("eureka-server", "api-gateway", "training-service", "trains-service")) {
    $service = $config.services.PSObject.Properties[$serviceName].Value
    $context = [string]$service.build.context
    if (-not [IO.Path]::IsPathRooted($context)) {
        $context = Join-Path $repositoryRoot $context
    }
    if (-not (Test-Path -LiteralPath $context -PathType Container)) {
        throw "Build context is missing for $serviceName"
    }
    $context = (Resolve-Path -LiteralPath $context).Path

    $dockerfile = [string]$service.build.dockerfile
    if (-not [IO.Path]::IsPathRooted($dockerfile)) {
        $dockerfile = Join-Path $context $dockerfile
    }
    if (-not (Test-Path -LiteralPath $dockerfile -PathType Leaf)) {
        throw "Dockerfile is missing for $serviceName"
    }
    if (-not (Test-Path -LiteralPath (Join-Path $context "pom.xml") -PathType Leaf)) {
        throw "Maven pom.xml is missing from the $serviceName build context"
    }
}

$existingVolumes = @(& docker volume ls --format "{{.Name}}")
if ($LASTEXITCODE -ne 0) {
    throw "Could not inspect existing volume names"
}
$volumeSuffixes = @(
    "postgres-data",
    "elastic-data",
    "media-data",
    "loki-data",
    "prometheus-data",
    "grafana-data",
    "promtail-positions"
)
foreach ($suffix in $volumeSuffixes) {
    $volumeName = "${projectName}_${suffix}"
    if ($suffix -in @("postgres-data", "elastic-data", "media-data")) {
        $configuredVolume = $config.volumes.PSObject.Properties[$suffix].Value
        if ([string]$configuredVolume.name -ne $volumeName) {
            throw "Compose volume name is not isolated for $suffix"
        }
    }
    if ($existingVolumes -contains $volumeName) {
        throw "Smoke volume already exists; choose a fresh project name"
    }
}

$existingNetworks = @(& docker network ls --format "{{.Name}}")
if ($LASTEXITCODE -ne 0) {
    throw "Could not inspect existing Docker network names"
}
foreach ($networkName in @("${projectName}_default", "${projectName}_recommendation-net")) {
    if ($existingNetworks -contains $networkName) {
        throw "Smoke network already exists; choose a fresh project name"
    }
}

Write-Output "Compose model is valid; all four build contexts and Dockerfiles exist."
Write-Output "Both smoke networks and all seven planned volume names are absent from Docker."
Write-Output "No containers or volumes were created."

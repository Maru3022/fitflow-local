param(
    [string]$EnvFile = ".env.smoke",
    [string]$RecommendationComposeFile = "..\Recommendation-runtime-smoke\docker-compose.observability.yml"
)

$ErrorActionPreference = "Stop"
$repositoryRoot = $PSScriptRoot
$manifestPath = Join-Path $repositoryRoot "runtime-manifest.json"

if (-not [IO.Path]::IsPathRooted($EnvFile)) {
    $EnvFile = Join-Path $repositoryRoot $EnvFile
}
if (-not [IO.Path]::IsPathRooted($RecommendationComposeFile)) {
    $RecommendationComposeFile = Join-Path $repositoryRoot $RecommendationComposeFile
}
if (-not (Test-Path -LiteralPath $EnvFile -PathType Leaf)) {
    throw "Smoke environment file is missing; copy .env.smoke.example to .env.smoke and set all required values"
}
if (-not (Test-Path -LiteralPath $RecommendationComposeFile -PathType Leaf)) {
    throw "Recommendation observability Compose file is missing"
}

$manifest = Get-Content -Raw -LiteralPath $manifestPath | ConvertFrom-Json
$smokeEnvironment = @{}
foreach ($line in Get-Content -LiteralPath $EnvFile) {
    if ($line -match '^([^#=]+)=(.*)$') {
        $smokeEnvironment[$matches[1]] = $matches[2]
    }
}

foreach ($required in $manifest.requiredEnvironment) {
    $value = [string]$smokeEnvironment[$required.name]
    if ([string]::IsNullOrWhiteSpace($value)) {
        throw "$($required.name) is required in $EnvFile"
    }
}

$projectName = [string]$smokeEnvironment["SMOKE_PROJECT_NAME"]
if ($projectName -notmatch '^fitflow-smoke-[0-9a-f]{12}$') {
    throw "SMOKE_PROJECT_NAME must match fitflow-smoke-<12 lowercase hex characters>"
}
if ([string]$smokeEnvironment["FITFLOW_NETWORK_NAME"] -ne "${projectName}_default") {
    throw "FITFLOW_NETWORK_NAME must equal the unique smoke network name"
}
foreach ($secretName in @("JWT_SECRET", "INTERNAL_GATEWAY_SECRET", "SMOKE_POSTGRES_PASSWORD", "GRAFANA_ADMIN_PASSWORD")) {
    $secret = [string]$smokeEnvironment[$secretName]
    if ($secret.Length -lt 32 -or $secret -match '(?i)placeholder|replace-with|change-me') {
        throw "$secretName must be a locally generated value of at least 32 characters"
    }
}
$secretValues = @("JWT_SECRET", "INTERNAL_GATEWAY_SECRET", "SMOKE_POSTGRES_PASSWORD", "GRAFANA_ADMIN_PASSWORD") |
    ForEach-Object { [string]$smokeEnvironment[$_] }
if (@($secretValues | Select-Object -Unique).Count -ne 4) {
    throw "JWT_SECRET, INTERNAL_GATEWAY_SECRET, SMOKE_POSTGRES_PASSWORD, and GRAFANA_ADMIN_PASSWORD must be distinct"
}

$protectedVolumePrefixes = @(
    "fitflow-local_",
    "fitflow-integration_",
    "fitflow-temporal-audit_",
    "fitflow-debezium-audit_",
    "recommendation-service_"
)
$expectedVolumeNames = @($manifest.volumes | ForEach-Object { "${projectName}_$($_.suffix)" })
$expectedVolumeNames = @($expectedVolumeNames | Sort-Object -Unique)
$expectedNetworkNames = @("${projectName}_default", "${projectName}_recommendation-net")

function Get-ComposeConfig {
    param([string[]]$Arguments)

    $output = & docker compose @Arguments config --format json
    if ($LASTEXITCODE -ne 0) {
        throw "docker compose config failed; no containers or volumes were created"
    }
    return (($output -join [Environment]::NewLine) | ConvertFrom-Json)
}

function Assert-IsolatedComposeModel {
    param(
        [object]$Config,
        [string]$Label,
        [string[]]$ExpectedVolumeNames,
        [string[]]$ExpectedComposeVolumeNames,
        [string[]]$ExpectedNetworkNames,
        [string[]]$ProtectedVolumePrefixes
    )

    $actualNames = @()
    foreach ($volumeProperty in $Config.volumes.PSObject.Properties) {
        $volume = $volumeProperty.Value
        $name = [string]$volume.name
        if ([string]::IsNullOrWhiteSpace($name)) {
            $name = "${projectName}_$($volumeProperty.Name)"
        }
        if ($volume.external -eq $true) {
            throw "$Label declares external named volume '$name'; smoke volumes must be newly created and project-scoped"
        }
        if ($ProtectedVolumePrefixes | Where-Object { $name.StartsWith($_, [StringComparison]::OrdinalIgnoreCase) }) {
            throw "$Label attempts to configure protected existing volume '$name'"
        }
        $actualNames += $name
    }

    foreach ($serviceProperty in $Config.services.PSObject.Properties) {
        foreach ($mount in $serviceProperty.Value.volumes) {
            if ($mount.type -ne "volume") {
                continue
            }
            $source = [string]$mount.source
            $volume = $Config.volumes.PSObject.Properties[$source]
            if (-not $volume) {
                throw "$Label service '$($serviceProperty.Name)' mounts undeclared volume '$source'"
            }
            $name = [string]$volume.Value.name
            if ([string]::IsNullOrWhiteSpace($name)) {
                $name = "${projectName}_$source"
            }
            if ($ProtectedVolumePrefixes | Where-Object { $name.StartsWith($_, [StringComparison]::OrdinalIgnoreCase) }) {
                throw "$Label service '$($serviceProperty.Name)' attempts to mount protected volume '$name'"
            }
            if ($name -notin $ExpectedVolumeNames) {
                throw "$Label service '$($serviceProperty.Name)' mounts unapproved volume '$name'"
            }
        }
    }

    $networkNames = @()
    foreach ($networkProperty in $Config.networks.PSObject.Properties) {
        $network = $networkProperty.Value
        $name = [string]$network.name
        if ([string]::IsNullOrWhiteSpace($name)) {
            $name = "${projectName}_$($networkProperty.Name)"
        }
        if ($network.external -eq $true -and $name -notin $ExpectedNetworkNames) {
            throw "$Label references an external network outside the smoke project: '$name'"
        }
        $networkNames += $name
    }
    if ($Label -eq "FitFlow" -and [string]$Config.networks.default.name -ne "${projectName}_default") {
        throw "FitFlow default network is not isolated to the smoke project"
    }
    if ($Label -eq "Recommendation" -and [string]$Config.networks.PSObject.Properties["fitflow-local"].Value.name -ne "${projectName}_default") {
        throw "Recommendation overlay is not attached exclusively to the smoke network"
    }

    foreach ($name in $actualNames) {
        if ($name -notin $ExpectedVolumeNames) {
            throw "$Label declares unapproved volume '$name'"
        }
    }
    $actualNames = @($actualNames | Sort-Object -Unique)
    $expectedNamesForCompose = @($ExpectedComposeVolumeNames | Sort-Object -Unique)
    if (Compare-Object -ReferenceObject $expectedNamesForCompose -DifferenceObject $actualNames) {
        throw "$Label named volumes do not exactly match runtime-manifest.json"
    }
}

$fitFlowArguments = @(
    "--project-name", $projectName,
    "--env-file", $EnvFile,
    "-f", (Join-Path $repositoryRoot "compose.yaml"),
    "-f", (Join-Path $repositoryRoot "compose.smoke.yaml")
)
$fitFlowConfig = Get-ComposeConfig -Arguments $fitFlowArguments
if ([string]$fitFlowConfig.name -ne $projectName) {
    throw "Compose project name does not match the isolated smoke name"
}
Assert-IsolatedComposeModel -Config $fitFlowConfig -Label "FitFlow" `
    -ExpectedVolumeNames $expectedVolumeNames `
    -ExpectedComposeVolumeNames @($manifest.volumes | Where-Object compose -eq "fitflow" | ForEach-Object { "${projectName}_$($_.suffix)" }) `
    -ExpectedNetworkNames $expectedNetworkNames `
    -ProtectedVolumePrefixes $protectedVolumePrefixes

foreach ($application in $manifest.applications) {
    $configuredService = $fitFlowConfig.services.PSObject.Properties[$application.service].Value
    $expectedImage = [string]$application.image -replace '\$\{SMOKE_PROJECT_NAME\}', $projectName
    if ([string]$configuredService.image -ne $expectedImage) {
        throw "Image name for $($application.service) does not match runtime-manifest.json"
    }

    $contextValue = [string]$smokeEnvironment[$application.contextVariable]
    $contextPath = if ([IO.Path]::IsPathRooted($contextValue)) {
        $contextValue
    } else {
        Join-Path $repositoryRoot $contextValue
    }
    if (-not (Test-Path -LiteralPath $contextPath -PathType Container)) {
        throw "Build context is missing for $($application.service)"
    }
    $contextPath = (Resolve-Path -LiteralPath $contextPath).Path
    if ((Split-Path $contextPath -Leaf) -ne $application.contextDirectory) {
        throw "Build context for $($application.service) does not match the manifest checkout"
    }
    if (-not (Test-Path -LiteralPath (Join-Path $contextPath "pom.xml") -PathType Leaf)) {
        throw "Maven pom.xml is missing from the $($application.service) build context"
    }

    $actualBranchOutput = & git -C $contextPath branch --show-current
    if ($LASTEXITCODE -ne 0) {
        throw "Could not read Git branch for $($application.service)"
    }
    $actualBranch = [string]($actualBranchOutput -join "")
    $actualBranch = $actualBranch.Trim()
    $actualSha = (& git -C $contextPath rev-parse HEAD).Trim()
    if ($LASTEXITCODE -ne 0) {
        throw "Could not read Git SHA for $($application.service)"
    }
    $branchMatches = [string]::IsNullOrWhiteSpace($actualBranch) -or $actualBranch -eq $application.branch
    if (-not $branchMatches -or $actualSha -ne $application.sha) {
        throw "$($application.service) checkout does not match pinned branch/SHA in runtime-manifest.json"
    }
    $dirty = & git -C $contextPath status --porcelain --untracked-files=all
    if ($LASTEXITCODE -ne 0 -or $dirty) {
        throw "$($application.service) build context has tracked or untracked changes; refusing a non-reproducible build"
    }
}

foreach ($supportingRepository in $manifest.supportingRepositories) {
    $supportPath = Join-Path $repositoryRoot $supportingRepository.directory
    if (-not (Test-Path -LiteralPath $supportPath -PathType Container)) {
        throw "Supporting checkout is missing: $($supportingRepository.repository)"
    }
    $supportBranchOutput = & git -C $supportPath branch --show-current
    $supportBranch = [string]($supportBranchOutput -join "")
    $supportBranch = $supportBranch.Trim()
    $supportSha = (& git -C $supportPath rev-parse HEAD).Trim()
    $supportBranchMatches = [string]::IsNullOrWhiteSpace($supportBranch) -or $supportBranch -eq $supportingRepository.branch
    if ($LASTEXITCODE -ne 0 -or -not $supportBranchMatches -or $supportSha -ne $supportingRepository.sha) {
        throw "Supporting checkout does not match pinned branch/SHA in runtime-manifest.json"
    }
    if (& git -C $supportPath status --porcelain --untracked-files=all) {
        throw "Supporting checkout has changes; refusing a non-reproducible observability configuration"
    }
}

$sharedDockerfile = [string]$smokeEnvironment[$manifest.compose.sharedDockerfile]
$firstContextValue = [string]$smokeEnvironment[$manifest.applications[0].contextVariable]
$firstContext = if ([IO.Path]::IsPathRooted($firstContextValue)) {
    $firstContextValue
} else {
    Join-Path $repositoryRoot $firstContextValue
}
$dockerfilePath = if ([IO.Path]::IsPathRooted($sharedDockerfile)) {
    $sharedDockerfile
} else {
    Join-Path $firstContext $sharedDockerfile
}
if (-not (Test-Path -LiteralPath $dockerfilePath -PathType Leaf)) {
    throw "Shared Dockerfile is missing from the configured build context"
}
$dockerfileRoot = (& git -C (Split-Path $dockerfilePath -Parent) rev-parse --show-toplevel).Trim()
$dockerfileSha = (& git -C $dockerfileRoot rev-parse HEAD).Trim()
if ($LASTEXITCODE -ne 0 -or $dockerfileSha -ne $manifest.compose.fitflowConfigCommit) {
    throw "Shared Dockerfile checkout does not match the pinned FitFlow SHA"
}
if (& git -C $dockerfileRoot status --porcelain --untracked-files=all) {
    throw "Shared Dockerfile build context has changes; refusing a non-reproducible build"
}

$recommendationArguments = @(
    "--project-name", $projectName,
    "--env-file", $EnvFile,
    "-f", $RecommendationComposeFile
)
$recommendationConfig = Get-ComposeConfig -Arguments $recommendationArguments
Assert-IsolatedComposeModel -Config $recommendationConfig -Label "Recommendation" `
    -ExpectedVolumeNames $expectedVolumeNames `
    -ExpectedComposeVolumeNames @($manifest.volumes | Where-Object compose -eq "recommendation" | ForEach-Object { "${projectName}_$($_.suffix)" }) `
    -ExpectedNetworkNames $expectedNetworkNames `
    -ProtectedVolumePrefixes $protectedVolumePrefixes

foreach ($fixedImage in $manifest.fixedImages) {
    foreach ($config in @($fitFlowConfig, $recommendationConfig)) {
        $service = $config.services.PSObject.Properties[$fixedImage.service]
        if ($service -and [string]$service.Value.image -ne $fixedImage.image) {
            throw "Image for $($fixedImage.service) does not match runtime-manifest.json"
        }
    }
}

$existingVolumes = @(& docker volume ls --format "{{.Name}}")
if ($LASTEXITCODE -ne 0) {
    throw "Could not inspect existing Docker volume names"
}
foreach ($volumeName in $expectedVolumeNames) {
    if ($existingVolumes -contains $volumeName) {
        throw "Planned smoke volume already exists; choose a fresh project name: '$volumeName'"
    }
}

$existingNetworks = @(& docker network ls --format "{{.Name}}")
if ($LASTEXITCODE -ne 0) {
    throw "Could not inspect existing Docker network names"
}
foreach ($networkName in $expectedNetworkNames) {
    if ($existingNetworks -contains $networkName) {
        throw "Planned smoke network already exists; choose a fresh project name: '$networkName'"
    }
}

Write-Output "Compose interpolation succeeded for both stacks; no containers, images, networks, or volumes were created."
Write-Output "All four build contexts, branches, exact SHAs, Maven manifests, and shared Dockerfile match runtime-manifest.json."
Write-Output "All seven planned volume names are new; both Compose models mount only project-scoped smoke volumes."
Write-Output "Protected fitflow-local_*, fitflow-integration_*, fitflow audit, and recommendation-service_* volumes are rejected."

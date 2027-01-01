$ErrorActionPreference = 'Stop'
$hostAddress = if ($env:FITFLOW_HOST) { $env:FITFLOW_HOST } else { '127.0.0.1' }
$baseUrl = "http://$hostAddress`:8075/api/v1"
$suffix = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds()

$root = Split-Path -Parent $MyInvocation.MyCommand.Path
$appPort = '5173'
$envFile = Join-Path $root '.env'
if (Test-Path -LiteralPath $envFile) {
    $configuredPort = Get-Content -LiteralPath $envFile |
        Where-Object { $_ -match '^APP_PORT=' } |
        Select-Object -Last 1
    if ($configuredPort) { $appPort = ($configuredPort -split '=', 2)[1].Trim() }
}
if ($env:APP_PORT) { $appPort = $env:APP_PORT }

$composeArgs = @()
if ($env:E2E_PROJECT_NAME) {
    $composeArgs += @('--project-name', $env:E2E_PROJECT_NAME)
}

$healthJson = & docker compose @composeArgs exec -T api-gateway wget -q -O - 'http://localhost:8081/actuator/health/liveness'
if ($LASTEXITCODE -ne 0) {
    throw 'API Gateway liveness check failed inside api-gateway on management port 8081.'
}
try {
    $health = $healthJson | ConvertFrom-Json -ErrorAction Stop
} catch {
    throw "API Gateway returned an invalid liveness response: $($_.Exception.Message)"
}
if ($health.status -ne 'UP') { throw "API Gateway liveness status is '$($health.status)', expected 'UP'." }
$frontend = Invoke-WebRequest -UseBasicParsing -Uri "http://$hostAddress`:$appPort" -TimeoutSec 10
if ($frontend.StatusCode -ne 200) { throw 'Frontend is not available' }

function Invoke-FitFlowJson {
    param(
        [string]$Method,
        [string]$Uri,
        [hashtable]$Headers = @{},
        $Body = $null
    )
    $parameters = @{
        Method = $Method
        Uri = $Uri
        Headers = $Headers
        ContentType = 'application/json'
        TimeoutSec = 20
    }
    if ($null -ne $Body) {
        $parameters.Body = $Body | ConvertTo-Json -Depth 8
    }
    Invoke-RestMethod @parameters
}

Write-Host '1/11 Kafka DLT topic initialization'
$kafkaTopics = & docker compose @composeArgs exec -T kafka /opt/kafka/bin/kafka-topics.sh --bootstrap-server localhost:9092 --list
if ($LASTEXITCODE -ne 0) {
    throw 'Kafka topic listing failed during the full-stack smoke test.'
}
$requiredDltTopics = @(
    'saga.notification.send.DLT',
    'saga.notification.response.DLT',
    'cabinet.create.DLT',
    'nutrition.calculate.DLT',
    'user.created.DLT',
    'cabinet.response.DLT',
    'nutrition.response.DLT',
    'training.outbox.DLT',
    'trains.outbox.DLT',
    'nutrition.outbox.DLT',
    'training.notification.outbox.DLT'
)
$missingDltTopics = @($requiredDltTopics | Where-Object { $_ -notin $kafkaTopics })
if ($missingDltTopics.Count -gt 0) {
    throw "Kafka DLT topics were not initialized: $($missingDltTopics -join ', ')"
}

Write-Host '2/11 Registration'
$auth = Invoke-FitFlowJson -Method Post -Uri "$baseUrl/auth/register" -Body @{
    username = "smoke_$suffix"
    email = "smoke_$suffix@example.com"
    fullName = 'FitFlow Smoke Test'
    password = 'StrongPass123!'
}
$headers = @{ Authorization = "Bearer $($auth.accessToken)" }

Write-Host '3/11 Saga notification delivery'
$targetEmail = "smoke_$suffix@example.com"
$mailDeadline = (Get-Date).AddSeconds(90)
$notification = $null
do {
    try {
        $mailbox = Invoke-RestMethod -Uri "http://$hostAddress`:8025/api/v1/messages?limit=100" -TimeoutSec 5
        $notification = $mailbox.messages |
            Where-Object {
                $recipientAddresses = @($_.To | ForEach-Object { $_.Address })
                $recipientAddresses -contains $targetEmail
            } |
            Select-Object -First 1
    } catch {
        $notification = $null
    }

    if (-not $notification) { Start-Sleep -Seconds 2 }
} while (-not $notification -and (Get-Date) -lt $mailDeadline)

if (-not $notification) {
    throw "Saga notification was not delivered to Mailpit for $targetEmail"
}

Write-Host '4/11 Profile'
$me = Invoke-FitFlowJson -Method Get -Uri "$baseUrl/users/me" -Headers $headers
if ($me.id -ne $auth.user.id) { throw 'Profile identity does not match JWT identity' }

Write-Host '5/11 Training'
$trainingId = Invoke-FitFlowJson -Method Post -Uri "$baseUrl/trainings" -Headers $headers -Body @{
    training_date = (Get-Date).ToString('yyyy-MM-dd')
    training_name = 'Smoke Test Workout'
    training_status = 'PLANNED'
    sets = @()
}

Write-Host '6/11 Recommendations'
$null = Invoke-FitFlowJson -Method Get -Uri "$baseUrl/tips" -Headers $headers
$advice = Invoke-FitFlowJson -Method Get -Uri "$baseUrl/advice" -Headers $headers

Write-Host '7/11 Nutrition'
$meal = Invoke-FitFlowJson -Method Post -Uri "$baseUrl/meal-logs" -Headers $headers -Body @{
    foodName = 'Smoke Test Meal'
    calories = 420
    protein = 30
    carbs = 45
    fats = 12
    consumedAt = (Get-Date).ToUniversalTime().ToString('o')
}
$meals = Invoke-FitFlowJson -Method Get -Uri "$baseUrl/meal-logs" -Headers $headers
if (-not ($meals | Where-Object { $_.id -eq $meal.id })) { throw 'Meal log was not persisted' }

Write-Host '8/11 Community post'
$post = Invoke-FitFlowJson -Method Post -Uri "$baseUrl/posts" -Headers $headers -Body @{
    authorDisplayName = $me.fullName
    text = 'FitFlow integration smoke post'
    postType = 'FREEFORM'
    tags = @('smoke-test')
    category = 'TRAINING'
    visibility = 'PUBLIC'
}

Write-Host '9/11 Personalized feed'
$feed = Invoke-FitFlowJson -Method Get -Uri "$baseUrl/feed/personalized?page=0&size=20" -Headers $headers

Write-Host '10/11 Saga Outbox metrics'
$sagaMetricsLines = @(& docker compose @composeArgs exec -T saga-orchestrator wget -q -O - 'http://localhost:8090/actuator/prometheus')
if ($LASTEXITCODE -ne 0) {
    throw 'Saga Orchestrator Prometheus endpoint is not available inside saga-orchestrator.'
}
$sagaMetricsContent = $sagaMetricsLines -join "`n"
if ($sagaMetricsContent -notmatch '(?m)^saga_outbox_events_pending(?:\{|\s)' -or
    $sagaMetricsContent -notmatch '(?m)^saga_outbox_events_failed(?:\{|\s)') {
    throw 'Saga Outbox backlog metrics are not exposed by the Saga Orchestrator.'
}

Write-Host '11/11 Monitoring targets and provisioned alert rules'
$expectedJobs = @(
    'api-gateway',
    'eureka-server',
    'training-service',
    'trains-service',
    'training-nutrition',
    'training-notification',
    'saga-orchestrator',
    'recommendation-service',
    'postgres',
    'redis',
    'kafka'
)
$prometheusDeadline = (Get-Date).AddSeconds(90)
$targetState = $null
$failedTargets = @()
do {
    try {
        $targetState = Invoke-RestMethod -Uri "http://$hostAddress`:9090/api/v1/targets?state=active" -TimeoutSec 5
    } catch {
        $targetState = $null
    }

    $targetsByJob = @{}
    if ($targetState -and $targetState.status -eq 'success') {
        foreach ($target in @($targetState.data.activeTargets)) {
            $targetsByJob[[string]$target.labels.job] = $target
        }
        $failedTargets = @($expectedJobs | Where-Object {
            -not $targetsByJob.ContainsKey($_) -or $targetsByJob[$_].health -ne 'up'
        })
    } else {
        $failedTargets = $expectedJobs
    }

    if ($failedTargets.Count -gt 0) { Start-Sleep -Seconds 3 }
} while ($failedTargets.Count -gt 0 -and (Get-Date) -lt $prometheusDeadline)

if ($failedTargets.Count -gt 0) {
    $details = @($failedTargets | ForEach-Object {
        if ($targetsByJob.ContainsKey($_)) {
            "$($_): $($targetsByJob[$_].lastError)"
        } else {
            "$($_): target missing"
        }
    }) -join '; '
    throw "Prometheus backend scrape targets are not healthy: $details"
}

$rules = Invoke-RestMethod -Uri "http://$hostAddress`:9090/api/v1/rules?type=alert" -TimeoutSec 10
$ruleNames = @(
    $rules.data.groups | ForEach-Object { $_.rules } | ForEach-Object { $_.name }
)
$expectedRules = @(
    'FitFlowGatewayMetricsUnavailable',
    'FitFlowServiceMetricsUnavailable',
    'FitFlowGatewayHigh5xxRate',
    'FitFlowGatewayHighP95Latency',
    'FitFlowPostgresExporterUnavailable',
    'FitFlowPostgresDown',
    'FitFlowRedisExporterUnavailable',
    'FitFlowRedisDown',
    'FitFlowKafkaExporterUnavailable',
    'FitFlowKafkaConsumerLagHigh',
    'FitFlowSagaOutboxPendingHigh',
    'FitFlowSagaOutboxEventsFailed',
    'FitFlowKafkaDeadLetterMessages'
)
$missingRules = @($expectedRules | Where-Object { $_ -notin $ruleNames })
if ($rules.status -ne 'success' -or $missingRules.Count -gt 0) {
    throw "Prometheus alert rules are missing or unavailable: $($missingRules -join ', ')"
}

$grafanaHealth = Invoke-RestMethod -Uri "http://$hostAddress`:3000/api/health" -TimeoutSec 10
if ($grafanaHealth.database -ne 'ok') {
    throw "Grafana health check failed: database status '$($grafanaHealth.database)'."
}

[pscustomobject]@{
    Status = 'PASS'
    UserId = $me.id
    TrainingId = $trainingId
    PostId = $post.id
    FeedSize = $feed.size
    AdviceUserId = $advice.userId
    MealId = $meal.id
} | Format-List

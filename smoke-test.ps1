$ErrorActionPreference = 'Stop'
$baseUrl = 'http://localhost:8075/api/v1'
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

try {
    $health = Invoke-RestMethod -Uri 'http://localhost:8075/actuator/health' -TimeoutSec 10
} catch {
    throw 'FitFlow is not running. Run .\start.ps1 successfully before the smoke test.'
}
if ($health.status -ne 'UP') { throw 'API Gateway is not healthy' }
$frontend = Invoke-WebRequest -UseBasicParsing -Uri "http://localhost:$appPort" -TimeoutSec 10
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

Write-Host '1/7 Registration'
$auth = Invoke-FitFlowJson -Method Post -Uri "$baseUrl/auth/register" -Body @{
    username = "smoke_$suffix"
    email = "smoke_$suffix@example.com"
    fullName = 'FitFlow Smoke Test'
    password = 'StrongPass123!'
}
$headers = @{ Authorization = "Bearer $($auth.accessToken)" }

Write-Host '2/7 Profile'
$me = Invoke-FitFlowJson -Method Get -Uri "$baseUrl/users/me" -Headers $headers
if ($me.id -ne $auth.user.id) { throw 'Profile identity does not match JWT identity' }

Write-Host '3/7 Training'
$trainingId = Invoke-FitFlowJson -Method Post -Uri "$baseUrl/trainings" -Headers $headers -Body @{
    training_date = (Get-Date).ToString('yyyy-MM-dd')
    training_name = 'Smoke Test Workout'
    training_status = 'PLANNED'
    sets = @()
}

Write-Host '4/7 Recommendations'
$null = Invoke-FitFlowJson -Method Get -Uri "$baseUrl/tips" -Headers $headers
$advice = Invoke-FitFlowJson -Method Get -Uri "$baseUrl/advice" -Headers $headers

Write-Host '5/7 Nutrition'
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

Write-Host '6/7 Community post'
$post = Invoke-FitFlowJson -Method Post -Uri "$baseUrl/posts" -Headers $headers -Body @{
    authorDisplayName = $me.fullName
    text = 'FitFlow integration smoke post'
    postType = 'FREEFORM'
    tags = @('smoke-test')
    category = 'TRAINING'
    visibility = 'PUBLIC'
}

Write-Host '7/7 Personalized feed'
$feed = Invoke-FitFlowJson -Method Get -Uri "$baseUrl/feed/personalized?page=0&size=20" -Headers $headers

[pscustomobject]@{
    Status = 'PASS'
    UserId = $me.id
    TrainingId = $trainingId
    PostId = $post.id
    FeedSize = $feed.size
    AdviceUserId = $advice.userId
    MealId = $meal.id
} | Format-List

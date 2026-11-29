# -------------------------------------------------
# FitFlow end-to-end API test
# -------------------------------------------------

# base URL of the API-gateway
$BASE = "http://localhost:8075"

# 1️⃣ Login -------------------------------------------------
$loginBody = @{ 
    login    = "uiqa1795238535"
    password = "FitFlowTest123!"
} | ConvertTo-Json -Depth 5

$loginResp = Invoke-RestMethod `
    -Method POST `
    -Uri "$BASE/api/v1/auth/login" `
    -ContentType "application/json" `
    -Body $loginBody

$token = $loginResp.accessToken
Write-Host "✅ Logged in – token length $($token.Length)"

# 2️⃣ Get user profile ------------------------------------
$userResp = Invoke-RestMethod `
    -Method GET `
    -Uri "$BASE/api/v1/users/me" `
    -Headers @{ Authorization = "Bearer $token" }

$userId = $userResp.id
Write-Host "✅ User ID: $userId"

# 3️⃣ Create a training ------------------------------------
$trainingBody = @{ 
    training_date   = (Get-Date).ToString('yyyy-MM-dd')
    training_name   = "Тестовая тренировка"
    training_status = "COMPLETED"
    durationMinutes = 45
    # optional: sets = @()
} | ConvertTo-Json -Depth 5

$trainingResp = Invoke-RestMethod `
    -Method POST `
    -Uri "$BASE/api/v1/trainings" `
    -Headers @{ 
        Authorization = "Bearer $token"
        "X-User-Id"   = $userId
    } `
    -ContentType "application/json" `
    -Body $trainingBody

$trainingId = $trainingResp.id
Write-Host "✅ Training created – ID $trainingId"

# 4️⃣ Create a meal log ------------------------------------
$mealBody = @{ 
    date        = (Get-Date).ToString('yyyy-MM-dd')
    mealType    = "BREAKFAST"
    calories    = 420
    description = "Овсянка с ягодами"
} | ConvertTo-Json -Depth 5

$mealResp = Invoke-RestMethod `
    -Method POST `
    -Uri "$BASE/api/v1/meal-logs" `
    -Headers @{ 
        Authorization = "Bearer $token"
        "X-User-Id"   = $userId
    } `
    -ContentType "application/json" `
    -Body $mealBody

$mealId = $mealResp.id
Write-Host "✅ Meal log created – ID $mealId"

# 5️⃣ Create a post ----------------------------------------
$postBody = @{ 
    authorDisplayName = "uiqa1795238535"
    text              = "Тестовый пост из PowerShell – проверка эндпоинта"
    postType          = "FREEFORM"
    visibility        = "PUBLIC"
    # optional extras (uncomment if you need them)
    # mediaUrls = @()
    # tags      = @("test","api")
    # relatedTrainingId = $trainingId
} | ConvertTo-Json -Depth 5

$postResp = Invoke-RestMethod `
    -Method POST `
    -Uri "$BASE/api/v1/posts" `
    -Headers @{ 
        Authorization = "Bearer $token"
        "X-User-Id"   = $userId
    } `
    -ContentType "application/json" `
    -Body $postBody

$postId = $postResp.id
Write-Host "✅ Post created – ID $postId"

# -------------------------------------------------
Write-Host "\nAll steps completed successfully."

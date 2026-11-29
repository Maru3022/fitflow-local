$BASE = "http://localhost:8075"
# Login
$loginBody = '{"login":"uiqa1795238535","password":"FitFlowTest123!"}'
$loginResp = Invoke-RestMethod -Method POST -Uri "$BASE/api/v1/auth/login" -ContentType "application/json" -Body $loginBody
$token = $loginResp.accessToken
Write-Host "Logged in token length $($token.Length)"
# Get user ID
$user = Invoke-RestMethod -Method GET -Uri "$BASE/api/v1/users/me" -Headers @{Authorization = "Bearer $token"}
$userId = $user.id
Write-Host "User ID: $userId"
# Create training and output raw response
$trainingBody = '{"training_date":"2026-11-22","training_name":"Тестовая тренировка","training_status":"COMPLETED","durationMinutes":45}'
$resp = Invoke-RestMethod -Method POST -Uri "$BASE/api/v1/trainings" -Headers @{Authorization = "Bearer $token"; "X-User-Id" = $userId} -ContentType "application/json" -Body $trainingBody
Write-Host "Raw response:" -NoNewline
$resp | ConvertTo-Json -Depth 5

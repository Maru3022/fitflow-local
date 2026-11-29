# Inspect training creation response
$BASE = "http://localhost:8075"
$loginBody = @{ login = "uiqa1795238535"; password = "FitFlowTest123!" } | ConvertTo-Json -Depth 5
$loginResp = Invoke-RestMethod -Method POST -Uri "$BASE/api/v1/auth/login" -ContentType "application/json" -Body $loginBody
$token = $loginResp.accessToken
$userResp = Invoke-RestMethod -Method GET -Uri "$BASE/api/v1/users/me" -Headers @{ Authorization = "Bearer $token" }
$userId = $userResp.id
$trainingBody = @{ training_date = (Get-Date).ToString('yyyy-MM-dd'); training_name = "Тестовая тренировка"; training_status = "COMPLETED"; durationMinutes = 45 } | ConvertTo-Json -Depth 5
$resp = Invoke-RestMethod -Method POST -Uri "$BASE/api/v1/trainings" -Headers @{ Authorization = "Bearer $token"; "X-User-Id" = $userId } -ContentType "application/json" -Body $trainingBody
"Response object:"
$resp | ConvertTo-Json -Depth 5

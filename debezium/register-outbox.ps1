param(
    [string]$ConnectUrl = "http://127.0.0.1:8083",
    [string]$ConnectorFile = "$PSScriptRoot/outbox-connector.json"
)

$errorActionPreference = "Stop"
$connector = Get-Content -Raw -LiteralPath $ConnectorFile | ConvertFrom-Json
$replicationPassword = $env:DEBEZIUM_POSTGRES_REPLICATION_PASSWORD
if ([string]::IsNullOrWhiteSpace($replicationPassword)) {
    throw "DEBEZIUM_POSTGRES_REPLICATION_PASSWORD is required"
}
$connector.config."database.password" = $replicationPassword
$body = $connector | ConvertTo-Json -Depth 20
Invoke-RestMethod -Method Post -Uri "$ConnectUrl/connectors" -ContentType "application/json" -Body $body

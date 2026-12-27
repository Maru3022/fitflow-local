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
$connector.config | Add-Member -MemberType NoteProperty -Name "database.password" -Value $replicationPassword -Force
$body = $connector | ConvertTo-Json -Depth 20
Invoke-RestMethod -Method Put -Uri "$ConnectUrl/connectors/$($connector.name)/config" -ContentType "application/json" -Body ($connector.config | ConvertTo-Json -Depth 20)

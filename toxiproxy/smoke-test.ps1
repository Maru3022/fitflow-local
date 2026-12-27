$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
Set-Location $root

if (-not (Get-Command docker -ErrorAction SilentlyContinue)) {
    throw 'Docker was not found.'
}

function New-EphemeralSecret {
    $bytes = [byte[]]::new(32)
    $generator = [System.Security.Cryptography.RandomNumberGenerator]::Create()
    try {
        $generator.GetBytes($bytes)
        return [Convert]::ToBase64String($bytes)
    }
    finally {
        $generator.Dispose()
    }
}

$env:JWT_SECRET = New-EphemeralSecret
$env:INTERNAL_GATEWAY_SECRET = New-EphemeralSecret
$env:TOXIPROXY_AUTH_TOKEN = New-EphemeralSecret
$script:ProjectName = 'fitflow-toxiproxy-' + [guid]::NewGuid().ToString('N').Substring(0, 8)
$script:ApiHeaders = @{ Authorization = "Bearer $env:TOXIPROXY_AUTH_TOKEN" }
$script:ApiUserAgent = 'fitflow-toxiproxy-smoke-test'
$script:ComposePrefix = @(
    'compose',
    '--project-name', $script:ProjectName,
    '--file', 'compose.yaml',
    '--file', 'compose.toxiproxy.yml'
)
$api = $null

function Invoke-Compose {
    param([Parameter(Mandatory)][string[]]$ComposeArguments)

    & docker @script:ComposePrefix @ComposeArguments
    if ($LASTEXITCODE -ne 0) {
        throw "Docker Compose failed: $($ComposeArguments -join ' ')"
    }
}

function Invoke-ComposeOutput {
    param([Parameter(Mandatory)][string[]]$ComposeArguments)

    $previousErrorAction = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    $output = @(& docker @script:ComposePrefix @ComposeArguments 2>&1)
    $exitCode = $LASTEXITCODE
    $text = ($output | ForEach-Object { "$_" }) -join [Environment]::NewLine
    $ErrorActionPreference = $previousErrorAction
    if ($exitCode -ne 0) {
        throw "Docker Compose failed ($exitCode): $($ComposeArguments -join ' ')`n$text"
    }
    return $text
}

function Invoke-ComposeResult {
    param([Parameter(Mandatory)][string[]]$ComposeArguments)

    $previousErrorAction = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    $output = @(& docker @script:ComposePrefix @ComposeArguments 2>&1)
    $exitCode = $LASTEXITCODE
    $text = ($output | ForEach-Object { "$_" }) -join [Environment]::NewLine
    $ErrorActionPreference = $previousErrorAction
    return [pscustomobject]@{ ExitCode = $exitCode; Output = $text }
}

function Start-ComposeProcess {
    param([Parameter(Mandatory)][string[]]$ComposeArguments)

    $startInfo = [System.Diagnostics.ProcessStartInfo]::new()
    $startInfo.FileName = (Get-Command docker).Source
    $startInfo.UseShellExecute = $false
    $startInfo.RedirectStandardOutput = $true
    $startInfo.RedirectStandardError = $true
    $allArguments = @($script:ComposePrefix + $ComposeArguments)
    $startInfo.Arguments = ($allArguments | ForEach-Object {
        $escaped = $_.Replace('"', '\"')
        '"' + $escaped + '"'
    }) -join ' '

    $process = [System.Diagnostics.Process]::new()
    $process.StartInfo = $startInfo
    if (-not $process.Start()) {
        throw "Could not start Docker Compose: $($ComposeArguments -join ' ')"
    }

    return [pscustomobject]@{
        Process = $process
        StandardOutput = $process.StandardOutput
        StandardError = $process.StandardError
        Arguments = $ComposeArguments
    }
}

function Wait-ComposeProcess {
    param(
        [Parameter(Mandatory)][pscustomobject]$ComposeProcess,
        [Parameter(Mandatory)][int]$TimeoutSeconds
    )

    if (-not $ComposeProcess.Process.WaitForExit($TimeoutSeconds * 1000)) {
        $ComposeProcess.Process.Kill()
        $ComposeProcess.Process.WaitForExit()
        throw "Docker Compose timed out: $($ComposeProcess.Arguments -join ' ')"
    }

    $ComposeProcess.Process.WaitForExit()
    $output = @(
        $ComposeProcess.StandardOutput.ReadToEnd()
        $ComposeProcess.StandardError.ReadToEnd()
    ) -join [Environment]::NewLine
    return [pscustomobject]@{
        ExitCode = $ComposeProcess.Process.ExitCode
        Output = $output
    }
}

function Add-Proxy {
    param(
        [Parameter(Mandatory)][string]$Name,
        [Parameter(Mandatory)][string]$Listen,
        [Parameter(Mandatory)][string]$Upstream
    )

    $body = @{
        name = $Name
        listen = $Listen
        upstream = $Upstream
        enabled = $true
    } | ConvertTo-Json -Compress
    Invoke-RestMethod -Uri "$api/proxies" -Method Post -ContentType 'application/json' -UserAgent $script:ApiUserAgent -Headers $script:ApiHeaders -Body $body | Out-Null
}

function Add-Toxic {
    param(
        [Parameter(Mandatory)][string]$Proxy,
        [Parameter(Mandatory)][string]$Name,
        [Parameter(Mandatory)][string]$Type,
        [Parameter(Mandatory)][string]$Stream,
        [Parameter(Mandatory)][hashtable]$Attributes
    )

    $body = @{
        name = $Name
        type = $Type
        stream = $Stream
        toxicity = 1.0
        attributes = $Attributes
    } | ConvertTo-Json -Depth 5 -Compress
    Invoke-RestMethod -Uri "$api/proxies/$Proxy/toxics" -Method Post -ContentType 'application/json' -UserAgent $script:ApiUserAgent -Headers $script:ApiHeaders -Body $body | Out-Null
}

function Remove-Toxic {
    param(
        [Parameter(Mandatory)][string]$Proxy,
        [Parameter(Mandatory)][string]$Name
    )

    Invoke-RestMethod -Uri "$api/proxies/$Proxy/toxics/$Name" -Method Delete -UserAgent $script:ApiUserAgent -Headers $script:ApiHeaders | Out-Null
}

function Set-ProxyEnabled {
    param(
        [Parameter(Mandatory)][string]$Proxy,
        [Parameter(Mandatory)][bool]$Enabled
    )

    $body = @{ enabled = $Enabled } | ConvertTo-Json -Compress
    Invoke-RestMethod -Uri "$api/proxies/$Proxy" -Method Post -ContentType 'application/json' -UserAgent $script:ApiUserAgent -Headers $script:ApiHeaders -Body $body | Out-Null
}

function Assert-ExpectedFailure {
    param(
        [Parameter(Mandatory)][string]$Name,
        [Parameter(Mandatory)][string[]]$ComposeArguments
    )

    $result = Invoke-ComposeResult -ComposeArguments $ComposeArguments
    if ($result.ExitCode -eq 0) {
        throw "$Name unexpectedly succeeded while its proxy was disabled."
    }
    Write-Host "$Name failed as expected: $($result.Output)"
}

$started = $false
try {
    $started = $true
    Invoke-Compose -ComposeArguments @(
        'up', '--detach', '--wait', '--wait-timeout', '300',
        'postgres', 'redis', 'kafka', 'toxiproxy'
    )
    $postgresPassword = $env:POSTGRES_PASSWORD
    if ([string]::IsNullOrWhiteSpace($postgresPassword)) {
        $postgresPassword = (Invoke-ComposeOutput -ComposeArguments @(
            'exec', '-T', 'postgres', 'sh', '-ec', 'printf %s "$POSTGRES_PASSWORD"'
        )).Trim()
    }
    if ([string]::IsNullOrWhiteSpace($postgresPassword)) {
        throw 'PostgreSQL password was not supplied by the environment or the running container.'
    }
    $env:PGPASSWORD = $postgresPassword
    $publishedApi = Invoke-ComposeOutput -ComposeArguments @('port', 'toxiproxy', '8474')
    if ($publishedApi.Trim() -notmatch ':(\d+)$') {
        throw "Docker Compose returned an invalid Toxiproxy API port: $publishedApi"
    }
    $apiPort = $matches[1]
    $api = "http://127.0.0.1:$apiPort"
    Write-Host "Toxiproxy control API is published at $api."

    $apiReady = $false
    $lastApiError = 'no response received'
    for ($attempt = 0; $attempt -lt 30; $attempt++) {
        try {
            $null = Invoke-RestMethod -Uri "$api/version" -TimeoutSec 2 -UserAgent $script:ApiUserAgent -Headers $script:ApiHeaders
            $apiReady = $true
            break
        } catch {
            $lastApiError = $_.Exception.Message
            Start-Sleep -Seconds 1
        }
    }
    if (-not $apiReady) {
        $proxyLogs = Invoke-ComposeOutput -ComposeArguments @('logs', '--no-color', 'toxiproxy')
        throw "Toxiproxy control API did not become ready at $api. Last request error: $lastApiError`n$proxyLogs"
    }

    Add-Proxy -Name 'fitflow-postgres' -Listen '0.0.0.0:15432' -Upstream 'postgres:5432'
    Add-Proxy -Name 'fitflow-redis' -Listen '0.0.0.0:16379' -Upstream 'redis:6379'
    Add-Proxy -Name 'fitflow-kafka' -Listen '0.0.0.0:19092' -Upstream 'kafka:9094'

    $pg = @(
        'exec', '-T', '--env', 'PGPASSWORD', 'postgres',
        'psql', '-w', '-v', 'ON_ERROR_STOP=1', '-h', 'toxiproxy', '-p', '15432',
        '-U', 'fitflow', '-d', 'postgres'
    )
    $redis = @('exec', '-T', 'redis', 'redis-cli', '-h', 'toxiproxy', '-p', '16379')
    $kafka = @('exec', '-T', 'kafka', '/opt/kafka/bin/kafka-topics.sh', '--bootstrap-server', 'toxiproxy:19092')

    $null = Invoke-ComposeOutput -ComposeArguments ($pg + @('-c', 'SELECT 1;'))
    $redisOutput = Invoke-ComposeOutput -ComposeArguments ($redis + @('PING'))
    if ($redisOutput.Trim() -ne 'PONG') {
        throw "Redis proxy health check returned: $redisOutput"
    }

    $topic = 'toxiproxy-smoke-' + [guid]::NewGuid().ToString('N').Substring(0, 8)
    $null = Invoke-ComposeOutput -ComposeArguments ($kafka + @(
        '--create', '--if-not-exists', '--topic', $topic, '--partitions', '1', '--replication-factor', '1'
    ))

    Add-Toxic -Proxy 'fitflow-postgres' -Name 'slow-response' -Type 'latency' -Stream 'downstream' -Attributes @{
        latency = 1000
        jitter = 0
    }
    $stopwatch = [System.Diagnostics.Stopwatch]::StartNew()
    $null = Invoke-ComposeOutput -ComposeArguments ($pg + @('-c', 'SELECT 1;'))
    $stopwatch.Stop()
    Remove-Toxic -Proxy 'fitflow-postgres' -Name 'slow-response'
    if ($stopwatch.ElapsedMilliseconds -lt 800) {
        throw "PostgreSQL response latency was only $($stopwatch.ElapsedMilliseconds) ms."
    }
    Write-Host "PostgreSQL downstream latency observed: $($stopwatch.ElapsedMilliseconds) ms."

    $requestId = [guid]::NewGuid().ToString('N')
    $applicationName = 'toxiproxy-' + $requestId.Substring(0, 8)
    $createTable = 'CREATE TABLE IF NOT EXISTS toxiproxy_idempotency_smoke (request_id text PRIMARY KEY, payload text NOT NULL);'
    $deleteRequest = "DELETE FROM toxiproxy_idempotency_smoke WHERE request_id = '$requestId';"
    $insertRequest = "INSERT INTO toxiproxy_idempotency_smoke (request_id, payload) VALUES ('$requestId', 'committed') ON CONFLICT (request_id) DO NOTHING;"
    $delayedInsert = "WITH delay AS MATERIALIZED (SELECT pg_sleep(15)) INSERT INTO toxiproxy_idempotency_smoke (request_id, payload) SELECT '$requestId', 'committed' FROM delay ON CONFLICT (request_id) DO NOTHING;"
    $countRequest = "SELECT count(*) FROM toxiproxy_idempotency_smoke WHERE request_id = '$requestId';"
    $null = Invoke-ComposeOutput -ComposeArguments ($pg + @('-c', $createTable))
    $null = Invoke-ComposeOutput -ComposeArguments ($pg + @('-c', $deleteRequest))

    $pgDirect = @(
        'exec', '-T', '--env', 'PGPASSWORD', 'postgres',
        'psql', '-w', '-v', 'ON_ERROR_STOP=1', '-h', 'postgres', '-p', '5432',
        '-U', 'fitflow', '-d', 'postgres'
    )
    $pgAmbiguousRequest = @(
        'exec', '-T', '--env', 'PGPASSWORD', '--env', "PGAPPNAME=$applicationName", 'postgres',
        'psql', '-w', '-v', 'ON_ERROR_STOP=1', '-h', 'toxiproxy', '-p', '15432',
        '-U', 'fitflow', '-d', 'postgres', '-c', $delayedInsert
    )
    $ambiguousProcess = Start-ComposeProcess -ComposeArguments $pgAmbiguousRequest
    $activityQuery = "SELECT count(*) FROM pg_stat_activity WHERE application_name = '$applicationName' AND state = 'active';"
    $queryStarted = $false
    for ($attempt = 0; $attempt -lt 80; $attempt++) {
        if ($ambiguousProcess.Process.HasExited) {
            $earlyResult = Wait-ComposeProcess -ComposeProcess $ambiguousProcess -TimeoutSeconds 1
            throw "PostgreSQL idempotency request ended before fault injection: $($earlyResult.Output)"
        }
        $activeQueries = Invoke-ComposeOutput -ComposeArguments ($pgDirect + @('-A', '-t', '-c', $activityQuery))
        if ($activeQueries.Trim() -eq '1') {
            $queryStarted = $true
            break
        }
        Start-Sleep -Milliseconds 250
    }
    if (-not $queryStarted) {
        $ambiguousProcess.Process.Kill()
        $ambiguousProcess.Process.WaitForExit()
        $null = Wait-ComposeProcess -ComposeProcess $ambiguousProcess -TimeoutSeconds 1
        throw "PostgreSQL request did not enter its delayed statement: $applicationName"
    }

    Add-Toxic -Proxy 'fitflow-postgres' -Name 'drop-ack' -Type 'reset_peer' -Stream 'downstream' -Attributes @{ timeout = 0 }
    $firstInsert = Wait-ComposeProcess -ComposeProcess $ambiguousProcess -TimeoutSeconds 30
    Remove-Toxic -Proxy 'fitflow-postgres' -Name 'drop-ack'
    if ($firstInsert.ExitCode -eq 0) {
        throw "The PostgreSQL response-reset toxic did not lose the acknowledgement: $($firstInsert.Output)"
    }

    $countAfterLostAck = Invoke-ComposeOutput -ComposeArguments ($pgDirect + @('-A', '-t', '-c', $countRequest))
    if ($countAfterLostAck.Trim() -ne '1') {
        throw "PostgreSQL did not commit the write before the response was lost: $countAfterLostAck"
    }
    $null = Invoke-ComposeOutput -ComposeArguments ($pg + @('-c', $insertRequest))
    $countAfterRetry = Invoke-ComposeOutput -ComposeArguments ($pgDirect + @('-A', '-t', '-c', $countRequest))
    if ($countAfterRetry.Trim() -ne '1') {
        throw "Idempotent PostgreSQL retry created a duplicate: $countAfterRetry"
    }
    Write-Host "PostgreSQL response-loss retry retained one row for idempotency key $requestId."

    Set-ProxyEnabled -Proxy 'fitflow-redis' -Enabled $false
    Assert-ExpectedFailure -Name 'Redis PING' -ComposeArguments ($redis + @('PING'))
    Set-ProxyEnabled -Proxy 'fitflow-redis' -Enabled $true
    $redisRecovery = Invoke-ComposeOutput -ComposeArguments ($redis + @('PING'))
    if ($redisRecovery.Trim() -ne 'PONG') {
        throw "Redis did not recover after the proxy was restored: $redisRecovery"
    }

    $marker = [guid]::NewGuid().ToString('N')
    $previousErrorAction = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    $marker | & docker @script:ComposePrefix exec -T kafka /opt/kafka/bin/kafka-console-producer.sh --bootstrap-server toxiproxy:19092 --topic $topic 2>&1 | Out-Null
    $producerExitCode = $LASTEXITCODE
    $ErrorActionPreference = $previousErrorAction
    if ($producerExitCode -ne 0) {
        throw 'Kafka could not publish the smoke-test record through Toxiproxy.'
    }
    $consumer = @(
        'exec', '-T', 'kafka', '/opt/kafka/bin/kafka-console-consumer.sh',
        '--bootstrap-server', 'toxiproxy:19092', '--topic', $topic,
        '--from-beginning', '--max-messages', '1', '--timeout-ms', '15000'
    )
    $consumed = Invoke-ComposeOutput -ComposeArguments $consumer
    if (-not $consumed.Contains($marker)) {
        throw 'Kafka did not return the published smoke-test record through Toxiproxy.'
    }

    Set-ProxyEnabled -Proxy 'fitflow-kafka' -Enabled $false
    Assert-ExpectedFailure -Name 'Kafka topic metadata request' -ComposeArguments ($kafka + @('--list'))
    Set-ProxyEnabled -Proxy 'fitflow-kafka' -Enabled $true
    $topics = Invoke-ComposeOutput -ComposeArguments ($kafka + @('--list'))
    if (-not $topics.Contains($topic)) {
        throw "Kafka did not recover through Toxiproxy after proxy restoration: $topics"
    }

    Write-Host 'Toxiproxy PostgreSQL, Redis, and Kafka fault/recovery checks passed.'
} finally {
    if ($started) {
        & docker @script:ComposePrefix down --remove-orphans
        if ($LASTEXITCODE -ne 0) {
            throw 'Could not stop the isolated Toxiproxy test stack.'
        }
    }
}

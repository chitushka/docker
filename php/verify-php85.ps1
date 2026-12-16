[CmdletBinding()]
param([string]$Image = 'chitushka/php:8.5-fpm')
$ErrorActionPreference = 'Stop'
& docker run --rm --network none --read-only --tmpfs /tmp $Image php /usr/local/share/php85/check.php
if ($LASTEXITCODE) { throw 'CLI check failed' }
& docker run --rm --network none --read-only --tmpfs /tmp -e XDEBUG_MODE=off $Image php /usr/local/share/php85/check.php
if ($LASTEXITCODE) { throw 'CLI check with Xdebug disabled failed' }
$containerId = (& docker run -d --rm --network none --read-only --tmpfs /tmp $Image).Trim()
if ($LASTEXITCODE) { throw 'FPM start failed' }
try {
    $passed = $false
    for ($attempt = 0; $attempt -lt 15; $attempt++) {
        $ErrorActionPreference = 'Continue'
        $response = & docker exec $containerId env SCRIPT_FILENAME=/usr/local/share/php85/check.php REQUEST_METHOD=GET cgi-fcgi -bind -connect 127.0.0.1:9000 2>&1
        $ErrorActionPreference = 'Stop'
        if ($LASTEXITCODE -eq 0) {
            $json = @($response | Where-Object { "$_" -match '^\{' })
            if ($json.Count -eq 1) {
                $result = $json[0] | ConvertFrom-Json
                if ($result.status -eq 'ok' -and $result.sapi -eq 'fpm-fcgi') {
                    Write-Output $json[0]
                    $passed = $true
                    break
                }
            }
        }
        Start-Sleep -Seconds 1
    }
    if (!$passed) {
        & docker logs $containerId
        throw "FPM check failed: $response"
    }
} finally {
    & docker stop $containerId | Out-Null
}

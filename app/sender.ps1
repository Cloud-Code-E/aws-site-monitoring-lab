$alb = terraform output -raw alb_dns_name
$cert = "$env:TEMP\heartbeat-lab.pem"

terraform output -raw lab_certificate_pem |
    Set-Content -Encoding ascii $cert

$site = "home-lab"

while ($true) {

    $messageId = [guid]::NewGuid().ToString()
    $timestamp = Get-Date -Format "yyyy-MM-dd HH:mm:ss"

    $body = @{
        site       = $site
        message_id = $messageId
    } | ConvertTo-Json -Compress

    $status = $body | curl.exe -sS `
        --cacert $cert `
        --connect-to "heartbeat.test:443:${alb}:443" `
        --max-time 10 `
        -H "Content-Type: application/json" `
        --data-binary "@-" `
        -o NUL `
        -w "%{http_code}" `
        https://heartbeat.test/heartbeat

    if ($LASTEXITCODE -eq 0 -and $status -eq "204") {
        Write-Host "$timestamp | $site | SUCCESS | $messageId" -ForegroundColor Green
    }
    else {
        Write-Host "$timestamp | $site | FAILED | HTTP $status" -ForegroundColor Red
    }

    Start-Sleep -Seconds 60
}
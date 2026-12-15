# 메디브로 웹 처방확인 판 지문 확인 - list.json 맨 윗줄(또는 -Fp 로 고른 판)과 ai.medibro.co.kr 에서 지금 받는 파일을 견준다.
param([string]$Site = "https://ai.medibro.co.kr", [string]$Fp = "")
$ErrorActionPreference = "Stop"
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
$x = ConvertFrom-Json ([IO.File]::ReadAllText((Join-Path $PSScriptRoot "list.json"), [Text.Encoding]::UTF8)); $list = @($x)
if (-not $list.Count) { Write-Host "list.json 에 판이 없습니다."; exit 1 }
$e = if ($Fp) { $list | Where-Object { $_.fp.StartsWith($Fp.Replace(" ", "").ToLower()) } | Select-Object -First 1 } else { $list[0] }
if (-not $e) { Write-Host "그 판을 list.json 에서 찾지 못했습니다: $Fp"; exit 1 }
Write-Host "견줄 판: $($e.fp.Substring(0, 12)) · $($e.at) · $($e.note)"
$sha = [Security.Cryptography.SHA256]::Create()
function Get-Sha256Hex([byte[]]$b) { ([BitConverter]::ToString($sha.ComputeHash($b)) -replace "-", "").ToLower() }
# 1) 판 지문이 파일 목록에서 바르게 나왔는지
$keys = [string[]]@($e.files.PSObject.Properties | ForEach-Object { $_.Name }); [Array]::Sort($keys, [StringComparer]::Ordinal)
$text = ($keys | ForEach-Object { "$_ $($e.files.$_)`n" }) -join ""
$ok = (Get-Sha256Hex ([Text.Encoding]::UTF8.GetBytes($text))) -eq $e.fp
Write-Host ("판 지문 다시 셈: " + $(if ($ok) { "같음" } else { "다름!" }))
# 2) 지금 사이트가 알리는 판
$bad = 0
try {
    $w = ConvertFrom-Json ([Text.Encoding]::UTF8.GetString((Invoke-WebRequest -UseBasicParsing "$Site/web_fingerprint.json" -Headers @{ "Cache-Control" = "no-cache" }).RawContentStream.ToArray()))
    Write-Host ("사이트가 알리는 지금 판: $($w.fp.Substring(0, 12)) " + $(if ($w.fp -eq $e.fp) { "(같음)" } else { "(다름 - 다른 판이 올라가 있음)" }))
} catch { Write-Host "사이트의 web_fingerprint.json 을 받지 못함: $($_.Exception.Message)" }
# 3) 파일마다 받아서 지문 견주기
foreach ($k in $keys) {
    if ($k.StartsWith("engine/") -or $k -eq "_headers" -or $k -eq "_redirects") { Write-Host ("  건너뜀  " + $k); continue }
    try {
        $b = (Invoke-WebRequest -UseBasicParsing "$Site/$k" -Headers @{ "Cache-Control" = "no-cache" }).RawContentStream.ToArray()
        $h = Get-Sha256Hex $b
        if ($h -eq $e.files.$k) { Write-Host ("  같음    " + $k) } else { $bad++; Write-Host ("  다름!   " + $k + "  받은 것 " + $h) }
    } catch { $bad++; Write-Host ("  못 받음 " + $k + "  " + $_.Exception.Message) }
}
$sha.Dispose()
if (-not $ok -or $bad) { Write-Host "결과: 다른 곳이 있습니다($($bad)개)."; exit 1 } else { Write-Host "결과: 모두 같습니다." }

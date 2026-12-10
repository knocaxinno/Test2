# Fetches ECB reference rates (via Frankfurter API), converts them to KRW per unit,
# and rewrites the fx-data block inside index.html. Run daily by GitHub Actions.
# Works in Windows PowerShell 5.1 and PowerShell 7 (pwsh).
$ErrorActionPreference = 'Stop'
if ($PSVersionTable.PSVersion.Major -lt 6) {
  [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
}

$cur   = 'USD','EUR','JPY','CNY','GBP','HKD','AUD','CAD','CHF','SGD','THB'
$path  = Join-Path $PSScriptRoot 'index.html'
$utf8  = New-Object System.Text.UTF8Encoding($false)
$start = (Get-Date).AddDays(-50).ToString('yyyy-MM-dd')
$end   = (Get-Date).ToString('yyyy-MM-dd')
$sym   = (($cur | Where-Object { $_ -ne 'EUR' }) + 'KRW') -join ','

$r = Invoke-RestMethod "https://api.frankfurter.app/$start..$end`?from=EUR&to=$sym" -TimeoutSec 60

$days = @(foreach ($p in ($r.rates.PSObject.Properties | Sort-Object Name)) {
  $d = $p.Value
  $k = [double]$d.KRW
  $o = [ordered]@{}
  foreach ($c in $cur) {
    $o[$c] = [math]::Round($(if ($c -eq 'EUR') { $k } else { $k / [double]$d.$c }), 4)
  }
  [ordered]@{ date = $p.Name; krw = $o }
})
if ($days.Count -lt 5) { throw "Too little rate data: $($days.Count) days" }

$json = (ConvertTo-Json @{ days = $days } -Depth 5 -Compress).Replace('<', '<')

$html = [IO.File]::ReadAllText($path, $utf8)
$open = '<script type="application/json" id="fx-data">'
$i = $html.IndexOf($open)
if ($i -lt 0) { throw 'fx-data block not found in index.html' }
$i += $open.Length
$j = $html.IndexOf('</script>', $i)
if ($j -lt 0) { throw 'fx-data block is not closed' }

if ($html.Substring($i, $j - $i) -eq $json) {
  Write-Host "No change (latest: $($days[-1].date))"
  exit 0
}
$html = $html.Substring(0, $i) + $json + $html.Substring($j)
[IO.File]::WriteAllText($path, $html, $utf8)
Write-Host "Updated: $($days.Count) days, latest $($days[-1].date)"

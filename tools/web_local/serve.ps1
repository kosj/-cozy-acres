# Cozy Acres - 내 PC 브라우저로 웹 빌드 실행하기
# 웹 빌드는 파일을 바로 열면(file://) 돌지 않아서, 이 PC 안에서만 보이는 작은 웹 서버를 띄웁니다.
# 창을 닫으면 서버도 멈춥니다. 바깥(다른 PC)에서는 접속할 수 없습니다.
$ErrorActionPreference = 'Stop'
$here = Split-Path -Parent $MyInvocation.MyCommand.Path
$root = [IO.Path]::GetFullPath((Join-Path $here 'game'))

# 웹 zip 을 game 폴더에 풉니다(같은 폴더나 바로 위 폴더의 *-web.zip). zip 이 새로 바뀌었으면 다시 풉니다.
$zip = Get-ChildItem -Path $here, (Split-Path -Parent $here) -Filter '*-web.zip' -File -ErrorAction SilentlyContinue |
    Sort-Object LastWriteTime -Descending | Select-Object -First 1
$stamp = Join-Path $root '.unzipped-from'
$want = if ($zip) { "$($zip.FullName)|$($zip.LastWriteTimeUtc.Ticks)" } else { '' }
$have = if (Test-Path $stamp) { Get-Content -Raw $stamp } else { '' }
if ($zip -and (($have.Trim() -ne $want) -or -not (Test-Path (Join-Path $root 'index.html')))) {
    if (Test-Path $root) { Remove-Item -Recurse -Force $root }
    Write-Host "압축 푸는 중: $($zip.Name)"
    Expand-Archive -Path $zip.FullName -DestinationPath $root -Force
    Set-Content -Path $stamp -Value $want
}
if (-not (Test-Path (Join-Path $root 'index.html'))) {
    Write-Host '웹 zip(cozy-acres-*-web.zip)을 찾지 못했습니다. 이 폴더나 바로 위 폴더에 두세요.'
    exit 1
}

$mime = @{
    '.html' = 'text/html; charset=utf-8'; '.js' = 'text/javascript'; '.wasm' = 'application/wasm'
    '.pck' = 'application/octet-stream'; '.png' = 'image/png'; '.json' = 'application/json'
    '.txt' = 'text/plain; charset=utf-8'; '.ico' = 'image/x-icon'
}

$listener = $null
$port = 0
foreach ($p in 8060..8079) {
    $l = New-Object System.Net.HttpListener
    $l.Prefixes.Add("http://localhost:$p/")
    try { $l.Start(); $listener = $l; $port = $p; break } catch { $l.Close() }
}
if (-not $listener) { Write-Host '빈 포트(8060~8079)를 찾지 못했습니다.'; exit 1 }

$url = "http://localhost:$port/index.html"
Write-Host ''
Write-Host "Cozy Acres 웹 빌드: $url"
Write-Host '브라우저가 열리지 않으면 위 주소를 직접 여세요. 끝내려면 이 창을 닫으세요.'
Start-Process $url

while ($listener.IsListening) {
    $ctx = $listener.GetContext()
    $res = $ctx.Response
    try {
        $rel = [Uri]::UnescapeDataString($ctx.Request.Url.AbsolutePath.TrimStart('/'))
        if ($rel -eq '') { $rel = 'index.html' }
        $file = [IO.Path]::GetFullPath((Join-Path $root $rel))
        if (-not $file.StartsWith($root, [StringComparison]::OrdinalIgnoreCase) -or -not (Test-Path -LiteralPath $file -PathType Leaf)) {
            $res.StatusCode = 404
        } else {
            $ext = [IO.Path]::GetExtension($file).ToLower()
            if ($mime.ContainsKey($ext)) { $res.ContentType = $mime[$ext] } else { $res.ContentType = 'application/octet-stream' }
            $res.Headers.Add('Cache-Control', 'no-cache')
            $fs = [IO.File]::OpenRead($file)
            try {
                $res.ContentLength64 = $fs.Length
                $fs.CopyTo($res.OutputStream)
            } finally { $fs.Close() }
        }
    } catch {
        # 브라우저가 받다가 끊은 경우 등은 무시
    } finally {
        try { $res.OutputStream.Close() } catch {}
    }
}

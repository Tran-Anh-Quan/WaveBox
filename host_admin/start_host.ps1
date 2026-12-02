<#
  WaveBox - bật máy host (PostgreSQL + backend + GUI) bằng MỘT lệnh.

  Cách dùng:
    powershell -ExecutionPolicy Bypass -File host_admin\start_host.ps1
    powershell -ExecutionPolicy Bypass -File host_admin\start_host.ps1 -NoBrowser

  Script tự dừng tiến trình cũ đang chiếm port 8080/8899 trước khi bật lại,
  nên chạy lại nhiều lần không bị lỗi "port đã dùng".
#>
param(
    [switch]$NoBrowser,
    [int]$GuiPort = 8899,
    [switch]$Restart
)

$ErrorActionPreference = "Stop"
$Root = Split-Path -Parent $PSScriptRoot
$BackendDir = Join-Path $Root "backend"

function Say($msg)  { Write-Host $msg -ForegroundColor Cyan }
function Ok($msg)   { Write-Host $msg -ForegroundColor Green }
function Warn($msg) { Write-Host $msg -ForegroundColor Yellow }

# ------------------------------------------------- 1. Dọn tiến trình cũ
function Stop-Port($port) {
    $conns = Get-NetTCPConnection -LocalPort $port -State Listen -ErrorAction SilentlyContinue
    if (-not $conns) { return }
    $pids = $conns | Select-Object -ExpandProperty OwningProcess -Unique
    foreach ($procId in $pids) {
        if ($procId -and $procId -ne $PID) {
            try {
                Stop-Process -Id $procId -Force -ErrorAction Stop
                Write-Host "  Da dung tien trinh cu chiem port $port (PID $procId)." -ForegroundColor DarkGray
            } catch {
                Warn "  Khong dung duoc PID $procId tren port $port."
            }
        }
    }
    Start-Sleep -Seconds 1
}

Say "[1/3] Don tien trinh cu..."
if ($Restart) {
    Stop-Port 8080
    Stop-Port $GuiPort
} else {
    # Chỉ dừng nếu cổng thực sự bị chiếm (backend/GUI chưa chạy thì bỏ qua).
    Stop-Port 8080
    Stop-Port $GuiPort
}

# ---------------------------------------------------------- 2. PostgreSQL
$pg = Get-Service -ErrorAction SilentlyContinue |
      Where-Object { $_.Name -like "postgresql*" } | Select-Object -First 1
if ($pg -and $pg.Status -ne "Running") {
    Warn "  Bat dich PostgreSQL ($($pg.Name)) ..."
    Start-Service -Name $pg.Name
    Start-Sleep -Seconds 3
}
if ($pg) { Ok "  PostgreSQL: $($pg.Name) -> $($pg.Status)" }
else { Warn "  Khong tim thay service PostgreSQL (bo qua)" }

# --------------------------------------------------- 3. Tim ffmpeg (ALAC)
function Find-Ffmpeg {
    if ($env:WAVEBOX_FFMPEG -and (Test-Path $env:WAVEBOX_FFMPEG)) { return $env:WAVEBOX_FFMPEG }
    $cmd = Get-Command ffmpeg -ErrorAction SilentlyContinue
    if ($cmd) { return $cmd.Source }
    $py = (Get-Command python -ErrorAction SilentlyContinue).Source
    if (-not $py) { $py = (Get-Command py -ErrorAction SilentlyContinue).Source }
    if ($py) {
        try {
            $p = & $py -c "import imageio_ffmpeg; print(imageio_ffmpeg.get_ffmpeg_exe())" 2>$null
            if ($p -and (Test-Path ($p | Select-Object -First 1))) { return ($p | Select-Object -First 1) }
        } catch {}
    }
    return $null
}

# ------------------------------------------------------------ 4. Backend :8080
Say "[2/3] Bat backend Spring Boot (8080) ..."
$ffmpeg = Find-Ffmpeg
if ($ffmpeg) {
    $env:WAVEBOX_FFMPEG = $ffmpeg
    Ok "  ffmpeg: $ffmpeg (transcode ALAC -> AAC)"
} else {
    Warn "  Khong tim thay ffmpeg -> file .m4a ALAC se KHONG duoc transcode."
    Warn "  Cai: pip install imageio-ffmpeg"
}

$log = Join-Path $BackendDir "run.log"
$err = Join-Path $BackendDir "run.err"
Push-Location $BackendDir
try {
    $p = Start-Process -FilePath "mvn.cmd" `
        -ArgumentList "-o", "spring-boot:run" `
        -WorkingDirectory $BackendDir `
        -RedirectStandardOutput $log -RedirectStandardError $err `
        -WindowStyle Hidden -PassThru
} finally {
    Pop-Location
}
Ok "  Backend PID $($p.Id). Log: $log"

$up = $false
for ($i = 0; $i -lt 90; $i++) {
    Start-Sleep -Seconds 2
    if ($p.HasExited) {
        Warn "  Backend da dung ngay. Xem $err"
        break
    }
    try {
        $h = Invoke-WebRequest -Uri "http://127.0.0.1:8080/api/health" -UseBasicParsing -TimeoutSec 3
        if ($h.StatusCode -eq 200) { $up = $true; break }
    } catch {}
}
if ($up) { Ok "  Backend san sang." } else { Warn "  Backend CHUA len. Xem $log" }

# --------------------------------------------------------------- 5. GUI :8899
Say "[3/3] Bat GUI quan ly file nhac ($GuiPort) ..."
$py = (Get-Command python -ErrorAction SilentlyContinue).Source
if (-not $py) { $py = (Get-Command py -ErrorAction SilentlyContinue).Source }
if (-not $py) { throw "Khong tim thay python. Cai Python 3 truoc." }

$gargs = @("$PSScriptRoot\serve.py", "--port", "$GuiPort", "--host", "0.0.0.0")
if ($NoBrowser) { $gargs += "--no-browser" }
$gp = Start-Process -FilePath $py -ArgumentList $gargs -WorkingDirectory $PSScriptRoot -WindowStyle Hidden -PassThru
Ok "  GUI PID $($gp.Id)"

# ---------------------------------------------------------- 6. Dia chi Tailscale
$ts = Get-ChildItem "C:\Program Files\Tailscale", "$env:LOCALAPPDATA\Tailscale" `
        -Filter tailscale.exe -ErrorAction SilentlyContinue | Select-Object -First 1
$tsIp = $null
if ($ts) {
    try {
        $raw = & $ts.FullName ip -4 2>$null
        $m = [regex]::Match(($raw -join " "), "\d+\.\d+\.\d+\.\d+")
        if ($m.Success) { $tsIp = $m.Value }
    } catch {}
}
if (-not $tsIp) {
    $tsIp = Get-NetIPAddress -AddressFamily IPv4 -ErrorAction SilentlyContinue |
        Where-Object { $_.InterfaceAlias -match "Tailscale" } |
        Select-Object -ExpandProperty IPAddress -First 1
}

Write-Host ""
Write-Host ("=" * 62) -ForegroundColor Cyan
Write-Host "  WAVEBOX - MAY HOST DA CHAY" -ForegroundColor Green
Write-Host ("=" * 62) -ForegroundColor Cyan
Write-Host "  GUI tren may host : http://127.0.0.1:$GuiPort" -ForegroundColor White
Write-Host "  Backend API       : http://127.0.0.1:8080" -ForegroundColor White
if ($tsIp) {
    Write-Host "  Tu dien thoai     : http://${tsIp}:$GuiPort" -ForegroundColor Yellow
    Write-Host "  (GUI tu dong tro toi API ${tsIp}:8080)" -ForegroundColor DarkGray
}
Write-Host ("=" * 62) -ForegroundColor Cyan
Write-Host "  Tai khoan GUI : admin@wavebox.com / admin123" -ForegroundColor DarkGray
Write-Host "  App tren dien thoai: doi Server thanh http://${tsIp}:8080" -ForegroundColor DarkGray
Write-Host ""

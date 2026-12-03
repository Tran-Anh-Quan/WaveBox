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
    [switch]$Restart,
    [switch]$Offline,
    [switch]$Usb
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
else {
    # Fallback: cluster PostgreSQL chay thu cong trong .pgdata (khong cai
    # dich vu Windows). Tu bat bang pg_ctl neu chua chay.
    $pgLocalBin = Join-Path $Root ".pgtools\pgsql\bin"
    $pgLocalData = Join-Path $Root ".pgdata"
    if ((Test-Path $pgLocalBin) -and (Test-Path $pgLocalData)) {
        $ready = Test-NetConnection -ComputerName 127.0.0.1 -Port 5432 -WarningAction SilentlyContinue
        if ($ready.TcpTestSucceeded) {
            Ok "  PostgreSQL local (.pgdata): dang chay tren 5432"
        } else {
            Say "  Bat PostgreSQL local (.pgdata) ..."
            & (Join-Path $pgLocalBin "pg_ctl.exe") -D $pgLocalData `
                -l (Join-Path $pgLocalData "server.log") `
                -o "-p 5432 -h 127.0.0.1" start | Out-Null
            Start-Sleep -Seconds 3
            $ready = Test-NetConnection -ComputerName 127.0.0.1 -Port 5432 -WarningAction SilentlyContinue
            if ($ready.TcpTestSucceeded) { Ok "  PostgreSQL local (.pgdata): san sang" }
            else { Warn "  PostgreSQL local KHONG len. Xem .pgdata\server.log" }
        }
    } else {
        Warn "  Khong tim thay service PostgreSQL va khong co cluster local (.pgdata)."
        Warn "  Cai PostgreSQL 17 hoac chay backend tren may khac / dung API cloud."
    }
}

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

# .env bat buoc: thieu no thi backend fail ngay voi
# "Could not resolve placeholder 'JWT_SECRET' / 'DB_PASSWORD'".
$envFile = Join-Path $BackendDir ".env"
if (Test-Path $envFile) {
    Ok "  .env: $envFile"
} else {
    Warn "  THIEU backend\.env -> backend se khong khoi dong."
    Warn "  Tao file .env tu backend\.env.example (can DB_URL, DB_USERNAME,"
    Warn "  DB_PASSWORD, JWT_SECRET >= 32 byte). Xem HUONG_DAN_CHAY_WAVEBOX_CHO_NHOM.md"
}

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

# Maven chay online theo mac dinh: backend can parent POM spring-boot-starter-parent
# va cac dependency (mp3agic, AWS SDK S3) chua co san trong ~/.m2. Neu bat -o
# (offline) thi Maven khong tai duoc gi va backend fail ngay voi
# "Non-resolvable parent POM" -> GUI bao "Failed to fetch" khi goi API.
# Dung -Offline chi khi da tai dependency truoc do va khong co mang.
$mvnArgs = @()
if ($Offline) {
    $mvnArgs += "-o"
    Warn "  Che do offline (-o): backend se fail neu ~/.m2 thieu dependency."
}
$mvnArgs += "spring-boot:run"

Push-Location $BackendDir
try {
    $p = Start-Process -FilePath "mvn.cmd" `
        -ArgumentList $mvnArgs `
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
# Tailscale cap IP trong dai 100.64.0.0/10. Interface "Tailscale" tren Windows
# co the chi co dia chi link-local 169.254.x.x (APIPA) khi Tailscale chua
# ket noi -> dia chi do khong dung duoc de goi tu dien thoai, nen bo qua.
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
        Where-Object {
            $_.InterfaceAlias -match "Tailscale" -and
            $_.IPAddress -notlike "169.254.*" -and $_.IPAddress -notlike "127.*"
        } |
        Select-Object -ExpandProperty IPAddress -First 1
}
if (-not $tsIp) {
    Warn "  Tailscale chua ket noi -> khong co dia chi LAN Tailscale."
}

# ---------------------------------------------------------- 6b. Dia chi LAN Wi-Fi
# IP private (192.168.x.x / 10.x.x.x / 172.16-31.x.x) cua may host.
# Dien thoai cung mang Wi-Fi voi may host se dung duoc dia chi nay.
$lanIp = Get-NetIPAddress -AddressFamily IPv4 -ErrorAction SilentlyContinue |
    Where-Object {
        $_.InterfaceAlias -notmatch "Loopback|Tailscale|WSL|vEthernet|VMware|VirtualBox|Hyper-V|Docker" -and
        $_.IPAddress -notlike "127.*" -and $_.IPAddress -notlike "169.254.*"
    } |
    Select-Object -ExpandProperty IPAddress -First 1

# ------------------------------------------------------- 6c. adb reverse (USB)
# Khi dien thoai cam cap USB vao may host, chay "adb reverse" de app tren
# dien thoai goi duoc http://127.0.0.1:8080 (che do "Qua cap USB" trong app).
if ($Usb) {
    $adb = (Get-Command adb -ErrorAction SilentlyContinue).Source
    if (-not $adb) {
        $adb = Get-ChildItem "$env:LOCALAPPDATA\Android\Sdk\platform-tools", "C:\platform-tools" `
                -Filter adb.exe -ErrorAction SilentlyContinue | Select-Object -First 1 |
                Select-Object -ExpandProperty FullName
    }
    if ($adb) {
        try {
            $devices = & $adb devices | Select-Object -Skip 1 | Where-Object { $_ -match "\tdevice$" }
            if ($devices) {
                & $adb reverse "tcp:8080" "tcp:8080" | Out-Null
                & $adb reverse "tcp:$GuiPort" "tcp:$GuiPort" | Out-Null
                Ok "  adb reverse: da mo 8080 va $GuiPort cho $($devices.Count) thiet bi"
            } else {
                Warn "  adb: khong tim thay dien thoai nao da cam (bat USB debugging truoc)."
            }
        } catch {
            Warn "  adb reverse that bai: $($_.Exception.Message)"
        }
    } else {
        Warn "  Khong tim thay adb -> che do cap USB khong dung duoc."
    }
}

Write-Host ""
Write-Host ("=" * 62) -ForegroundColor Cyan
Write-Host "  WAVEBOX - MAY HOST DA CHAY" -ForegroundColor Green
Write-Host ("=" * 62) -ForegroundColor Cyan
Write-Host "  GUI tren may host : http://127.0.0.1:$GuiPort" -ForegroundColor White
Write-Host "  Backend API       : http://127.0.0.1:8080" -ForegroundColor White
if ($tsIp) {
    Write-Host "  LAN Tailscale     : http://${tsIp}:8080" -ForegroundColor Yellow
    Write-Host "  (GUI tren may host : http://${tsIp}:$GuiPort)" -ForegroundColor DarkGray
}
if ($lanIp) {
    Write-Host "  LAN cung Wi-Fi    : http://${lanIp}:8080" -ForegroundColor Yellow
}
if ($Usb) {
    Write-Host "  Qua cap USB       : http://127.0.0.1:8080" -ForegroundColor Yellow
    Write-Host "  (can 'adb reverse tcp:8080 tcp:8080')" -ForegroundColor DarkGray
}
Write-Host ("=" * 62) -ForegroundColor Cyan
Write-Host "  Tai khoan GUI : admin@wavebox.com / admin123" -ForegroundColor DarkGray
Write-Host "  App tren dien thoai: Ca nhan > Che do ket noi may host" -ForegroundColor DarkGray
Write-Host "  -> chon LAN Tailscale / LAN cung Wi-Fi / Qua cap USB" -ForegroundColor DarkGray
Write-Host ""

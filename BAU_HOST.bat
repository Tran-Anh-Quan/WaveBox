@echo off
REM ============================================================
REM  WaveBox - bat may host bang mot click (BAT file nay).
REM  Tuong duong: powershell -ExecutionPolicy Bypass -File host_admin\start_host.ps1
REM ============================================================
setlocal
cd /d "%~dp0"

echo.
echo   Bat may host WaveBox...
echo.

powershell -ExecutionPolicy Bypass -NoProfile -File "%~dp0host_admin\start_host.ps1"

echo.
echo   Nhan phim bat ky de dong cua so nay.
echo   (May host van chay nen - dung o cua so nay khong lam tat host.)
echo.
pause >nul
endlocal

@echo off
title WaveBox Spring Boot Backend (Backblaze B2)
echo ========================================================
echo  KHOI DONG WAVEBOX SPRING BOOT BACKEND + BACKBLAZE B2
echo ========================================================
echo.
cd /d "%~dp0backend"

REM Kiem tra neu nguoi dung muon truyen B2 credentials
REM set B2_KEY_ID=your_key_id
REM set B2_APPLICATION_KEY=your_app_key
REM set B2_BUCKET_NAME=your_bucket_name
REM set B2_ENDPOINT=https://s3.us-west-004.backblazeb2.com

echo Dang khoi chay Spring Boot tren cong 8080...
call mvn spring-boot:run
pause

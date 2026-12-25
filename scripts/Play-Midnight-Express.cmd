@echo off
setlocal
set "GAME=%~dp0..\dist\ConfettiAfterparty\ConfettiAfterparty.exe"
if not exist "%GAME%" (
    echo The local Confetti Afterparty Windows build is missing.
    pause
    exit /b 1
)
start "" "%GAME%" -- --express-playtest

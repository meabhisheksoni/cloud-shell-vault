@echo off
title Google Cloud Shell Shortcut Linker
set "PS_TARGET="
if exist "%~dp0cloudshell-ssh.ps1" (
    set "PS_TARGET=%~dp0cloudshell-ssh.ps1"
) else if exist "%USERPROFILE%\.cloudshell\cloudshell-ssh.ps1" (
    set "PS_TARGET=%USERPROFILE%\.cloudshell\cloudshell-ssh.ps1"
) else (
    echo [ERROR] cloudshell-ssh.ps1 not found in "%~dp0" or "%USERPROFILE%\.cloudshell".
    pause
    exit /b 1
)
where pwsh.exe >nul 2>&1
if %errorlevel%==0 (
    pwsh.exe -NoProfile -ExecutionPolicy Bypass -File "%PS_TARGET%" -Interactive
) else (
    powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%PS_TARGET%" -Interactive
)
if errorlevel 1 pause

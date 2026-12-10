@echo off
title Google Cloud Shell Shortcut Linker
cd /d "%~dp0"
if exist "%~dp0local-pc\cloudshell-ssh.ps1" (
    powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0local-pc\cloudshell-ssh.ps1" -Interactive
) else if exist "%USERPROFILE%\.cloudshell\cloudshell-ssh.ps1" (
    powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%USERPROFILE%\.cloudshell\cloudshell-ssh.ps1" -Interactive
) else (
    echo [ERROR] local-pc\cloudshell-ssh.ps1 not found.
    pause
    exit /b 1
)
if errorlevel 1 pause

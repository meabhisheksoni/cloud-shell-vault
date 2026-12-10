@echo off
title Google Cloud Shell Shortcut Linker
if exist "%~dp0cloudshell-ssh.ps1" (
    powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0cloudshell-ssh.ps1" -Interactive
) else if exist "%USERPROFILE%\.cloudshell\cloudshell-ssh.ps1" (
    powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%USERPROFILE%\.cloudshell\cloudshell-ssh.ps1" -Interactive
) else (
    echo [ERROR] cloudshell-ssh.ps1 not found in "%~dp0" or "%USERPROFILE%\.cloudshell".
    pause
    exit /b 1
)
if errorlevel 1 pause

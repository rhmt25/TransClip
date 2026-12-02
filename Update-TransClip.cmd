@echo off
rem Double-click: menu to install/update TransClip on this PC and on phones attached over USB.
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0scripts\update-devices.ps1"
if errorlevel 1 pause

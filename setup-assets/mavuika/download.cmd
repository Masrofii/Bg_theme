@echo off
rem Mavuika catalog:  download <youtube-id-or-link>
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0Download-Clip.ps1" %*

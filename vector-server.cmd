@echo off
rem Starts the online race server. Keep this window open while people play, close it to stop.
rem Players reach it through Tailscale Funnel, see "Online Races" in AGENTS.md.
setlocal
if not defined GODOT set "GODOT=C:\Program Files\Godot\Godot_v4.8-stable_win64_console.exe"
if not exist "%GODOT%" (
	echo Godot was not found at "%GODOT%". Set the GODOT variable to its path.
	pause
	exit /b 1
)
title Vector race server
cd /d "%~dp0"
rem Needed after every update of the code
"%GODOT%" --headless --import >nul 2>&1
"%GODOT%" --headless res://scenes/server.tscn -- %*
pause

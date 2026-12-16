@echo off
rem Lance le jeu avec Godot 4 place dans le dossier Godot\ a cote du projet
set "DIR=%~dp0"
if not exist "%DIR%Godot\Godot_v4.8-stable_win64.exe" (
  echo Godot introuvable : telecharge Godot 4 sur https://godotengine.org/download
  echo et mets Godot_v4.8-stable_win64.exe dans le dossier "%DIR%Godot"
  pause
  exit /b 1
)
start "" "%DIR%Godot\Godot_v4.8-stable_win64.exe" --path "%DIR%."

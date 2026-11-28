@echo off
chcp 65001 >nul
setlocal
if defined GODOT_BIN goto run
where godot.exe >nul 2>&1
if errorlevel 1 (echo 请安装 Godot 4.6.3 并设置 GODOT_BIN。 & pause & exit /b 1)
set "GODOT_BIN=godot.exe"
:run
pushd "%~dp0"
"%GODOT_BIN%" --path "." res://tools/gm/lab.tscn
popd

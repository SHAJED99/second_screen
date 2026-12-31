@echo off
setlocal
title TabBridge extended display
python -B "%~dp0project\prototypes\usb_mirror\h264.py" --list-displays
python -B "%~dp0project\prototypes\usb_mirror\h264.py" --adaptive --extended %*
if errorlevel 1 (
  pause
  exit /b 1
)

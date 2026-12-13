@echo off
setlocal
title TabBridge H.264 USB mirror
python -B "%~dp0project\prototypes\usb_mirror\h264.py" %*
if errorlevel 1 (
  echo Unlock the phone and check USB debugging, then try again.
  pause
  exit /b 1
)

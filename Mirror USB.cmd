@echo off
setlocal
title TabBridge USB mirror
python "%~dp0project\prototypes\usb_mirror\mirror.py" %*
if errorlevel 1 (
  echo Check the USB connection and authorise USB debugging on the phone.
  pause
  exit /b 1
)

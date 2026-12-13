@echo off
setlocal
title TabBridge USB reconnect
echo Connect and unlock the phone first. Close this window to stop watching.
call "%~dp0Extend USB.cmd" --watch

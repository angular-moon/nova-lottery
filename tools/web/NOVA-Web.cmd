@echo off
pushd "%~dp0.."
title NOVA Web
echo Keep this window open. Visit http://127.0.0.1:8765/ in Chrome or Edge.
node "%~dp0serve.cjs"
if errorlevel 1 pause
popd

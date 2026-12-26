@echo off
setlocal
pushd "%~dp0.."
title NOVA Mobile
echo Use only on a trusted Wi-Fi network. Select your PC's private IPv4 address below.
node "%~dp0serve.cjs" --addresses
set "NOVA_IP="
set /p "NOVA_IP=IPv4 (blank for local preview): "
node "%~dp0serve.cjs"
if errorlevel 1 pause
popd

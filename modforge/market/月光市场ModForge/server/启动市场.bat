@echo off
chcp 65001 >nul
cd /d "%~dp0"
echo ==================================================
echo   月光工坊 Mod 市场服务器
echo ==================================================
node server.mjs
echo.
echo 服务器已停止，按任意键关闭。
pause >nul

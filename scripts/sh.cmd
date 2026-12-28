@echo off
rem 종류: PC 차리기
for /f "tokens=2 delims=:." %%a in ('chcp') do set "_SHCP=%%a"
chcp 65001 >nul
rem Git Bash 의 bash 로 레포 스크립트를 실행한다 (PowerShell · cmd 에서 bash 가 WSL 로 잡히는 PC 용 · 선택).
rem   scripts\sh <스크립트 경로> [인자...]
rem   예) scripts\sh scripts/check-mix.sh issue/3-title-limit 3
setlocal
set "GITBASH="
if exist "%ProgramFiles%\Git\bin\bash.exe" set "GITBASH=%ProgramFiles%\Git\bin\bash.exe"
if not defined GITBASH if exist "%LocalAppData%\Programs\Git\bin\bash.exe" set "GITBASH=%LocalAppData%\Programs\Git\bin\bash.exe"
if not defined GITBASH (
  echo ERROR: Git Bash 를 찾지 못했습니다 - Git for Windows 를 설치하세요 1>&2
  chcp %_SHCP% >nul
  exit /b 2
)
if "%~1"=="" (
  call :say "사용법: scripts\sh 스크립트경로 [인자...]   예) scripts\sh scripts/check-mix.sh issue/3-title-limit 3"
  chcp %_SHCP% >nul
  exit /b 2
)
"%GITBASH%" %*
set "RC=%ERRORLEVEL%"
chcp %_SHCP% >nul
exit /b %RC%

:say
echo %~1
exit /b 0

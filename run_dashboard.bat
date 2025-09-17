@echo off
setlocal ENABLEEXTENSIONS ENABLEDELAYEDEXPANSION

REM Change to the directory of this script
cd /d "%~dp0"

echo ==============================================
echo   Sales Insights Dashboard - Quick Launcher
echo ==============================================

echo.
REM Verify required files
set "PBIX=Sales-Insights-Dashboard.pbix"
set "DUMP=db_dump_version_2.sql"
set "DBNAME=sales"

if not exist "%PBIX%" (
  echo [ERROR] Power BI file not found: %PBIX%
  echo Ensure the file exists in: %cd%
  goto :end
)

if not exist "%DUMP%" (
  echo [WARN] SQL dump not found: %DUMP%
  echo You can still open the dashboard, but database import will be skipped.
  set "SKIP_IMPORT=1"
) else (
  set "SKIP_IMPORT=0"
)

echo.
echo [Step] Locating MySQL client...
set "MYSQL=mysql"
where mysql >nul 2>&1
if errorlevel 1 (
  if exist "C:\Program Files\MySQL\MySQL Server 8.4\bin\mysql.exe" set "MYSQL=\"C:\Program Files\MySQL\MySQL Server 8.4\bin\mysql.exe\""
  if exist "C:\Program Files\MySQL\MySQL Server 8.0\bin\mysql.exe" set "MYSQL=\"C:\Program Files\MySQL\MySQL Server 8.0\bin\mysql.exe\""
  if exist "C:\Program Files\MySQL\MySQL Server 5.7\bin\mysql.exe" set "MYSQL=\"C:\Program Files\MySQL\MySQL Server 5.7\bin\mysql.exe\""
)

REM Check if mysql is callable
for /f "usebackq tokens=*" %%A in (`%MYSQL% --version 2^>nul`) do (
  set "MYSQL_VERSION=%%A"
  goto :mysql_found
)

echo [WARN] Could not find MySQL client. Database import will be skipped.
set "SKIP_IMPORT=1"
goto :after_mysql

:mysql_found
echo [OK] MySQL client found: !MYSQL_VERSION!

:after_mysql
if "%SKIP_IMPORT%"=="0" (
  echo.
  echo [Step] Checking MySQL service (if installed)...
  call :try_start_service MySQL80
  call :try_start_service MySQL57
  call :try_start_service mysql
  call :try_start_service mysqld

  echo.
  echo [Step] MySQL connection details (press Enter for defaults)
  set "DBHOST=127.0.0.1"
  set "DBPORT=3306"
  set "DBUSER=root"
  set /p DBHOST="  Host [127.0.0.1]: "
  if "%DBHOST%"=="" set "DBHOST=127.0.0.1"
  set /p DBPORT="  Port [3306]: "
  if "%DBPORT%"=="" set "DBPORT=3306"
  set /p DBUSER="  User [root]: "
  if "%DBUSER%"=="" set "DBUSER=root"

  echo.
  echo You will be prompted for the MySQL password securely by the client.
  echo.

  echo [Step] Checking if database '%DBNAME%' exists...
  set "TMPFILE=%TEMP%\sales_db_check_%RANDOM%.txt"
  (
    echo SHOW DATABASES LIKE '%DBNAME%';
  ) > "%TMPFILE%"

  for /f "usebackq tokens=*" %%L in (`%MYSQL% -h "%DBHOST%" -P %DBPORT% -u "%DBUSER%" -p -N ^< "%TMPFILE%" 2^>nul`) do (
    set "DB_FOUND=%%L"
  )
  del /q "%TMPFILE%" >nul 2>&1

  if not defined DB_FOUND (
    echo [INFO] Database '%DBNAME%' not found. Creating and importing dump...
    echo   - Creating database (if not exists)
    echo CREATE DATABASE IF NOT EXISTS `%DBNAME%`; | %MYSQL% -h "%DBHOST%" -P %DBPORT% -u "%DBUSER%" -p 1>nul

    echo   - Importing dump. This may take a few minutes...
    %MYSQL% -h "%DBHOST%" -P %DBPORT% -u "%DBUSER%" -p "%DBNAME%" < "%DUMP%"
    if errorlevel 1 (
      echo [ERROR] Import failed. Please verify credentials and that MySQL is running.
      echo You can still open the dashboard; data may not load.
    ) else (
      echo [OK] Import completed successfully.
    )
  ) else (
    echo [OK] Database '%DBNAME%' already exists. Skipping import.
  )
)

:launch_pbix
echo.
echo [Step] Launching Power BI Desktop with '%PBIX%'...
start "" "%PBIX%"
if errorlevel 1 (
  echo [WARN] File association failed. Trying default install path...
  if exist "C:\Program Files\Microsoft Power BI Desktop\bin\PBIDesktop.exe" (
    start "" "C:\Program Files\Microsoft Power BI Desktop\bin\PBIDesktop.exe" "%cd%\%PBIX%"
  ) else (
    echo [ERROR] Could not open Power BI Desktop automatically.
    echo Please open the file manually: %cd%\%PBIX%
  )
) else (
  echo [OK] Power BI launching. If prompted in Power BI, edit connections to point to your MySQL server.
)

echo.
:end
echo Done.
exit /b 0

REM ================= Helper routines =================
:try_start_service
setlocal
set "SVC=%~1"
sc query "%SVC%" >nul 2>&1 || (endlocal & goto :eof)
for /f "tokens=3" %%s in ('sc query "%SVC%" ^| findstr /i STATE') do set "STATE=%%s"
if /i "!STATE!"=="RUNNING" (
  echo   Service '%SVC%' is already running.
) else (
  echo   Attempting to start service '%SVC%'...
  net start "%SVC%" >nul 2>&1 && echo   Service '%SVC%' started. || echo   Could not start service '%SVC%'.
)
endlocal
exit /b 0

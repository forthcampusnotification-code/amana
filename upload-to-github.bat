@echo off
REM ============================================================
REM  One-time helper: turn C:\erp\back into a git repository.
REM  Needs Git for Windows (git-scm.com) OR use GitHub Desktop
REM  instead (easier - see DEPLOY-ONLINE-FREE.md Part 3).
REM ============================================================
git init
git add .
git commit -m "AmanaFreight ERP backend"
echo.
echo Now create an empty PRIVATE repository on github.com named amana-api,
echo then run the two lines it shows, e.g.:
echo    git remote add origin https://github.com/YOURNAME/amana-api.git
echo    git push -u origin main

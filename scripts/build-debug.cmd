@echo off
setlocal

rem DevEco Studio install path on this machine (change this line on another PC)
set "DEVECO_HOME=D:\deveco_studio_app\DevEco Studio"
set "DEVECO_SDK_HOME=%DEVECO_HOME%\sdk"
set "NODE_HOME=%DEVECO_HOME%\tools\node"
set "JAVA_HOME=%DEVECO_HOME%\jbr"
set "HVIGOR_USER_HOME=%~dp0..\.hvigor_user"

rem restool needs these SDK DLL directories when compiling new image resources
set "PATH=%DEVECO_HOME%\sdk\default\openharmony\previewer\common\bin;%DEVECO_HOME%\sdk\default\hms\toolchains\lib;%NODE_HOME%;%DEVECO_HOME%\jbr\bin;%PATH%"

call "%DEVECO_HOME%\tools\hvigor\bin\hvigorw.bat" %*
exit /b %errorlevel%

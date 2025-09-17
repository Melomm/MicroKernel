@echo off
setlocal ENABLEDELAYEDEXPANSION

REM === Config ===
set OUT=build\out
set IMG=%OUT%\os.img
set BOOT=%OUT%\boot.bin
set KERN=%OUT%\kernel.bin
set TARGET_SIZE=1474560

REM === Preparar pastas ===
if not exist build mkdir build
if not exist "%OUT%" mkdir "%OUT%"

echo [1/4] Montando bootloader...
nasm -f bin boot.asm -o "%BOOT%"
if errorlevel 1 goto :err

echo [2/4] Montando kernel...
nasm -f bin kernel.asm -o "%KERN%"
if errorlevel 1 goto :err

REM === Sanity check: boot.bin precisa ter 512 bytes ===
for %%F in ("%BOOT%") do set BOOTSIZE=%%~zF
if not "!BOOTSIZE!"=="512" (
  echo ERRO: boot.bin precisa ter exatamente 512 bytes. Achado: !BOOTSIZE!
  goto :err
)

echo [3/4] Gerando imagem de disquete (1.44MB)...
REM Passo 1: concatenar boot + kernel
copy /b "%BOOT%" + "%KERN%" "%IMG%" >NUL
if errorlevel 1 goto :err

REM Passo 2: preencher com zeros ate 1.44MB (via PowerShell)
powershell -Command "$img='%IMG%';$target=%TARGET_SIZE%;$len=(Get-Item $img).Length;if($len -gt $target){Write-Host 'ERRO: kernel.bin grande demais para 1.44MB.';exit 1};$pad=$target-$len;if($pad -gt 0){$fs=[IO.File]::OpenWrite($img);$fs.Seek(0,[IO.SeekOrigin]::End)|Out-Null;$buf=New-Object byte[]($pad);$fs.Write($buf,0,$pad);$fs.Close()}"

if errorlevel 1 goto :err

echo [4/4] Criando atalho de execucao (run.bat)...
(
  echo @echo off
  echo echo Rodando QEMU com os.img ...
  echo qemu-system-i386.exe -fda os.img -boot a -m 16
) > "%OUT%\run.bat"

echo.
echo ===========================
echo OK! Arquivos gerados em: %OUT%
echo   - boot.bin
echo   - kernel.bin
echo   - os.img   (1.44MB, bootavel)
echo   - run.bat  (atalho para executar)
echo ===========================
echo.
echo Para rodar:
echo   cd %OUT%
echo   run.bat
exit /b 0

:err
echo.
echo Build falhou. Confira as mensagens acima.
exit /b 1

# Ставит Lenta-Setup.exe как обычный человек и проверяет установленное: окно, музыку, саундпад, голос
$ErrorActionPreference = "Stop"
[Console]::OutputEncoding = [Text.Encoding]::UTF8
# на сервере запись с микрофона запрещена, у людей по умолчанию разрешена
$store = "Software\Microsoft\Windows\CurrentVersion\CapabilityAccessManager\ConsentStore\microphone"
foreach ($k in "HKCU:\$store", "HKCU:\$store\NonPackaged", "HKLM:\$store\NonPackaged") { New-Item $k -Force | Out-Null; Set-ItemProperty $k Value Allow }
pip install -q pillow lameenc numpy sounddevice
$root = (Get-Location).Path; $check = "$root/check"; New-Item -ItemType Directory -Force $check | Out-Null
$setup = Start-Process out/Lenta-Setup.exe "/VERYSILENT /SUPPRESSMSGBOXES /LOG=$check/setup.log" -Wait -PassThru
if ($setup.ExitCode) { throw "установщик вернул $($setup.ExitCode)" }
$exe = "$env:LOCALAPPDATA/Programs/Lenta/Lenta.exe"
if (-not (Test-Path $exe)) { throw "программа не установилась" }
python tests/demo.py $check/demo
# Qt из сборки не должен помогать: у людей его нет
$env:PATH = ($env:PATH -split ';' | Where-Object { $_ -notmatch 'Qt' }) -join ';'
Get-ChildItem env: | Where-Object { $_.Name -match '^(QT|QML)' } | ForEach-Object { Remove-Item "env:$($_.Name)" }
$env:QT_FORCE_STDERR_LOGGING = 1

function Play($name, $data, $music, $size, $steps, $listen) {
  $env:LENTA_DATA = "$check/$data"; $env:LENTA_MUSIC = $music; $env:LENTA_PAD = "$check/demo/pad"
  $env:LENTA_SIZE = $size; $env:LENTA_STEPS = $steps; $env:LENTA_SHOT = $check
  $app = Start-Process $exe -PassThru -RedirectStandardError "$check/$name.log" -RedirectStandardOutput "$check/$name.out"
  $null = $app.Handle
  $heard = 0
  if ($listen) { python tests/listen.py @listen | Out-Host; $heard = $LASTEXITCODE }
  if (-not $app.WaitForExit(40000)) { $app.Kill(); throw "${name}: программа не закрылась" }
  Get-Content "$check/$name.log" -Encoding utf8 | Where-Object { $_ -match 'qml|PAD|BARS|rror|fail|не ' } | Out-Host
  if ($app.ExitCode) { throw "${name}: код $($app.ExitCode)" }
  if ($heard) { throw "${name}: проверка звука не прошла" }
  if (Select-String -Path "$check/$name.log" -Pattern 'TypeError|ReferenceError|is not installed|нет шрифта' -Quiet) { throw "${name}: ошибки интерфейса" }
}
Write-Host "== окно, музыка и звук саундпада"
# других колонок тут нет, поэтому «громкость тебе» на нуле: услышать можно только то, что ушло друзьям
New-Item -ItemType Directory -Force "$check/d1" | Out-Null
Set-Content "$check/d1/pad.json" '{"mine":0,"theirs":1}' -Encoding utf8NoBOM
Play sound d1 "$check/demo/music" 1600x900 "wait:7000 pad:2 wait:5000 track:2 wait:3000 pad:ears snap:player page:pad wait:900 snap:pad pad:say" @("sound", "330", "14")
if (-not (Select-String -Path "$check/sound.log" -Pattern 'BARS 64 max 0\.[1-9]|BARS 64 max 1' -Quiet)) { throw "визуализатор не слышит музыку" }
Write-Host "== голос через плеер"
$env:LENTA_TEST_MIC = "CABLE Output"
Play voice d2 "$check/demo/music" 1256x670 "wait:3000 page:pad wait:600 snap:pad-small wait:12000 pad:ears" @("voice")
Remove-Item env:LENTA_TEST_MIC
Write-Host "== первый запуск без музыки"
New-Item -ItemType Directory -Force "$check/empty" | Out-Null
Play empty d3 "$check/empty" 1000x640 "wait:2000 snap:empty page:pad wait:900 snap:pad-narrow"
Remove-Item -Recurse "$check/demo"

# Unpacks the zip and tries the app on the test songs: tool/try_windows.ps1 ZIP DIRECTORY
# It writes to the user's music folder, so it is for CI.
param([string]$Zip, [string]$Out)
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Windows.Forms, System.Drawing

New-Item -ItemType Directory -Force $Out | Out-Null
$app = Join-Path $env:RUNNER_TEMP 'nazuna'
Remove-Item -Recurse -Force $app -ErrorAction Ignore
Expand-Archive $Zip $app
$exe = Join-Path $app 'nazuna.exe'
foreach ($dll in 'msvcp140.dll', 'vcruntime140.dll', 'vcruntime140_1.dll') {
  if (-not (Test-Path (Join-Path $app $dll))) { throw "The zip lacks $dll." }
}

$music = Join-Path ([Environment]::GetFolderPath('MyMusic')) 'Nazuna 試聴'
New-Item -ItemType Directory -Force $music | Out-Null
Copy-Item test/fixtures/* $music

function Wait-Until([string]$What, [scriptblock]$Done) {
  $clock = [Diagnostics.Stopwatch]::StartNew()
  while (-not (& $Done)) {
    if ($clock.Elapsed.TotalSeconds -gt 60) { throw "Timed out: $What." }
    Start-Sleep -Milliseconds 300
  }
  Write-Output "ok: $What"
}

function Save-Screen([string]$Name) {
  $bounds = [Windows.Forms.Screen]::PrimaryScreen.Bounds
  $bitmap = [Drawing.Bitmap]::new($bounds.Width, $bounds.Height)
  $graphics = [Drawing.Graphics]::FromImage($bitmap)
  $graphics.CopyFromScreen($bounds.Location, [Drawing.Point]::Empty, $bounds.Size)
  $path = Join-Path (Resolve-Path $Out) $Name
  $bitmap.Save($path)
  $graphics.Dispose()
  $bitmap.Dispose()
  (Get-FileHash $path).Hash
}

# Windows leaves a dump of a crash here
$dumps = Join-Path $env:RUNNER_TEMP 'dumps'
$key = 'HKLM:\SOFTWARE\Microsoft\Windows\Windows Error Reporting\LocalDumps\nazuna.exe'
New-Item -Force $key | Out-Null
Set-ItemProperty $key DumpFolder $dumps
Set-ItemProperty $key DumpType 2

$first = Start-Process $exe -PassThru `
  -RedirectStandardOutput (Join-Path $Out 'app.log') `
  -RedirectStandardError (Join-Path $Out 'errors.log')
# Kept so that the exit code can be read later
$null = $first.Handle
try {
  Wait-Until 'the window is there' {
    $first.Refresh()
    if ($first.HasExited) { throw "The app ended with $($first.ExitCode)." }
    $first.MainWindowHandle -ne 0
  }
  $library = Join-Path $env:LOCALAPPDATA 'Nazuna/library.json'
  Wait-Until 'the library is scanned' { Test-Path $library }
  $script:last = ''
  Wait-Until 'the screen is still' {
    $now = Save-Screen 'screen.png'
    $still = $now -eq $script:last
    $script:last = $now
    $still
  }
  $songs = @(Get-Content $library -Raw | ConvertFrom-Json).Count
  Write-Output "ok: $songs songs"
  if ($songs -eq 0) { throw 'The library is empty.' }

  $second = Start-Process $exe -PassThru
  $null = $second.Handle
  if (-not $second.WaitForExit(30000)) { throw 'The second start did not end.' }
  if ($second.ExitCode) { throw "The second start ended with $($second.ExitCode)." }
  $left = @(Get-Process nazuna)
  if ($left.Count -ne 1 -or $left[0].Id -ne $first.Id) {
    throw "A second start leaves $($left.Count) processes."
  }
  Write-Output 'ok: a second start leaves one process'

  if (-not $first.CloseMainWindow()) { throw 'The window takes no close.' }
  if (-not $first.WaitForExit(30000)) { throw 'Closing the idle window does not end the app.' }
  if ($first.ExitCode) { throw "The app ended with $($first.ExitCode)." }
  Write-Output 'ok: closing the idle window ends the app'
} finally {
  Save-Screen 'last.png' | Out-Null
  Get-Process nazuna -ErrorAction Ignore | Stop-Process -Force
  Get-Content (Join-Path $Out 'app.log'), (Join-Path $Out 'errors.log')
  $cdb = "${env:ProgramFiles(x86)}\Windows Kits\10\Debuggers\x64\cdb.exe"
  Get-ChildItem $dumps -Filter *.dmp -ErrorAction Ignore | ForEach-Object {
    & $cdb -z $_.FullName -y 'srv*https://msdl.microsoft.com/download/symbols' -c '.ecxr; kn 40; ~*kn 15; q'
  }
}

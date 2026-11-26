# Easyclip one-click installer for Windows (PowerShell 5.1+, no admin needed, no Python install required).
# Downloads the official compiled Easyclip release and verifies SHA256SUMS.txt before installation.
# Everything lands in one folder (default: %LOCALAPPDATA%\Easyclip). Delete that folder to uninstall.
param(
    [string]$InstallDir = (Join-Path $env:LOCALAPPDATA 'Easyclip'),
    [string]$PackageUrl = 'https://github.com/abhaysaini108/easyclip/releases/latest/download/Easyclip-Portable-Windows.zip',
    [string]$SumsUrl = 'https://github.com/abhaysaini108/easyclip/releases/latest/download/SHA256SUMS.txt',
    [string]$SigUrl = 'https://github.com/abhaysaini108/easyclip/releases/latest/download/SHA256SUMS.txt.sig',
    [string]$SourceDir = '',          # offline/testing: install from an already-built dist/ or bundle folder
    [switch]$NoStart,                 # install only, do not start the app
    [switch]$Yes,                     # answer "yes" to optional questions (Ollama)
    [switch]$SkipOptional,            # answer "no" to optional questions
    [switch]$NoShortcut               # do not create Desktop shortcuts (testing)
)

$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
try { [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12 } catch {}

function Say($m)  { Write-Host "  $m" }
function Step($m) { Write-Host ""; Write-Host "==> $m" -ForegroundColor Cyan }
function Ok($m)   { Write-Host "  OK  $m" -ForegroundColor Green }
function Warn($m) { Write-Host "  !!  $m" -ForegroundColor Yellow }
function Ask($q) {
    if ($Yes) { return $true }
    if ($SkipOptional) { return $false }
    $a = Read-Host "  $q (y/n)"
    return ($a -match '^(y|Y|h|H)')
}
function Refresh-Path {
    $env:Path = [Environment]::GetEnvironmentVariable('Path', 'Machine') + ';' + [Environment]::GetEnvironmentVariable('Path', 'User')
}
function Download($url, $out) {
    Say "downloading $([IO.Path]::GetFileName($out)) ..."
    Invoke-WebRequest -UseBasicParsing -Uri $url -OutFile $out
}
function Find-ExistingFfmpegBin {
    $cmd = Get-Command ffmpeg -ErrorAction SilentlyContinue
    $cmdP = Get-Command ffprobe -ErrorAction SilentlyContinue
    if ($cmd -and $cmdP) { return (Split-Path -Parent $cmd.Source) }
    $cands = @(
        (Join-Path $InstallDir 'ffmpeg\bin'),
        (Join-Path $env:LOCALAPPDATA 'Easyclip\ffmpeg\bin'),
        (Join-Path $env:LOCALAPPDATA 'NeonClipping\ffmpeg\bin'),
        'C:\ffmpeg\bin',
        (Join-Path $env:ProgramFiles 'ffmpeg\bin')
    )
    $winget = Join-Path $env:LOCALAPPDATA 'Microsoft\WinGet\Packages'
    if (Test-Path $winget) {
        $found = Get-ChildItem $winget -Directory -Filter 'Gyan.FFmpeg*' -ErrorAction SilentlyContinue |
            Sort-Object Name -Descending | ForEach-Object {
                Get-ChildItem $_.FullName -Recurse -Filter 'ffmpeg.exe' -ErrorAction SilentlyContinue | Select-Object -First 1
            } | Select-Object -First 1
        if ($found) { $cands = @($found.DirectoryName) + $cands }
    }
    foreach ($c in $cands) {
        if ((Test-Path (Join-Path $c 'ffmpeg.exe')) -and (Test-Path (Join-Path $c 'ffprobe.exe'))) { return $c }
    }
    return ''
}
function Verify-ZipSha256($zipPath, $sumsText, $assetName) {
    $expected = ''
    foreach ($line in ($sumsText -split "`r?`n")) {
        $trimmed = $line.Trim()
        if ($trimmed -match '^([a-fA-F0-9]{64})\s+\*?(.+)$') {
            $hash = $Matches[1].ToLower()
            $name = [IO.Path]::GetFileName($Matches[2].Trim())
            if ($name -eq $assetName) { $expected = $hash; break }
        }
    }
    if (-not $expected) { throw "SHA256SUMS.txt missing digest entry for $assetName." }
    $actual = (Get-FileHash -Path $zipPath -Algorithm SHA256).Hash.ToLower()
    if ($actual -ne $expected) {
        throw "Release integrity verification failed for $assetName! Expected $expected, got $actual."
    }
    Ok "SHA-256 verified: $assetName ($actual)"
}

New-Item -ItemType Directory -Force -Path $InstallDir | Out-Null
$log = Join-Path $InstallDir 'install.log'
try { Start-Transcript -Path $log -Append | Out-Null } catch {}

Write-Host ""
Write-Host "  EASYCLIP SETUP" -ForegroundColor Green
Write-Host "  Long videos. Short clips. Made easy. Maintained by Abhay Saini (MIT)"
Write-Host "  Install folder: $InstallDir"

try {
    Step "Step 1/5 - Checking Windows PC"
    if (-not [Environment]::Is64BitOperatingSystem) { throw "Easyclip requires 64-bit Windows." }
    $drive = (Get-Item $InstallDir).PSDrive
    $freeGB = [math]::Round($drive.Free / 1GB, 1)
    Say ("Windows: " + [Environment]::OSVersion.VersionString + " | free disk on " + $drive.Name + ": " + $freeGB + " GB")
    if ($freeGB -lt 6) { throw "At least 6 GB free disk space is required ($freeGB GB available)." }
    if (Get-Command nvidia-smi -ErrorAction SilentlyContinue) {
        $g = & nvidia-smi --query-gpu=name,memory.total --format=csv,noheader 2>$null
        if ($LASTEXITCODE -eq 0 -and $g) { Say "NVIDIA GPU: $g" }
    }

    Step "Step 2/5 - Checking FFmpeg & FFprobe"
    $ffbin = Find-ExistingFfmpegBin
    if ($ffbin) {
        Ok "Reusing existing FFmpeg: $ffbin"
    } else {
        $zip = Join-Path $env:TEMP 'ffmpeg-essentials.zip'
        Download 'https://www.gyan.dev/ffmpeg/builds/ffmpeg-release-essentials.zip' $zip
        $tmp = Join-Path $env:TEMP 'ffmpeg-unpack'
        if (Test-Path $tmp) { Remove-Item $tmp -Recurse -Force }
        Expand-Archive -Path $zip -DestinationPath $tmp -Force
        $root = Get-ChildItem $tmp -Directory | Select-Object -First 1
        New-Item -ItemType Directory -Force -Path (Join-Path $InstallDir 'ffmpeg') | Out-Null
        Copy-Item (Join-Path $root.FullName 'bin') (Join-Path $InstallDir 'ffmpeg') -Recurse -Force
        Remove-Item $zip, $tmp -Recurse -Force -ErrorAction SilentlyContinue
        $ffbin = Join-Path $InstallDir 'ffmpeg\bin'
        Ok "Installed portable FFmpeg into $ffbin"
    }

    if (-not (Get-Command deno -ErrorAction SilentlyContinue) -and -not (Get-Command node -ErrorAction SilentlyContinue)) {
        if (Get-Command winget -ErrorAction SilentlyContinue) {
            Say "Installing Deno JS runtime for YouTube quality selection..."
            try { & winget install -e --id DenoLand.Deno --scope user --silent --accept-package-agreements --accept-source-agreements | Out-Null; Refresh-Path } catch { Warn "Deno could not be installed; continuing." }
        }
    }

    Step "Step 3/5 - Installing & verifying compiled Easyclip package"
    $pkgName = 'Easyclip-Portable-Windows.zip'
    if ($SourceDir -and (Test-Path (Join-Path $SourceDir 'Easyclip.exe'))) {
        Get-ChildItem $SourceDir -Force | Where-Object { $_.Name -notin @('data', 'models', 'logs') } | ForEach-Object { Copy-Item $_.FullName $InstallDir -Recurse -Force }
        Ok "Installed compiled bundle from $SourceDir"
    } else {
        $tmpStage = Join-Path $env:TEMP ("easyclip-stage-" + [Guid]::NewGuid().ToString('N'))
        New-Item -ItemType Directory -Force -Path $tmpStage | Out-Null
        $PublicSigningKeyXml = '<RSAKeyValue><Modulus>2JMr7K70jsBsXl/zDbCszY0wn6OUTLYkK6JcBb3561Y+SWg3CtDRxpivxweawT4+APqFYoA0PYEeiod28QLSYiGSUhUf0qC0Cxk/FhAi4fRLY5lS9L1iwwNYd6QYJPBs2AxnUjamkmbUh7MoendL/g4nJJOQ+/t4sJ1ell5VpAjL2xhp3NvLCf4WINf+tfluxAHK3k/q2hfS24DaD91n+0Bx4EgWxRyPbEXJitHvOYSOgfq57EWB9bwfE+NkVyDSeaXtSyvBfgos1JcYdotzlburwfigsWB7Jj2NrVtZfaoI1/SLaoHcPSmMqqOGbcBAboDSX1no1vMJevjjy6DB6Q==</Modulus><Exponent>AQAB</Exponent></RSAKeyValue>'
        function Verify-ManifestSignature([string]$SumsPath, [string]$SigPath) {
            if (-not (Test-Path $SigPath)) {
                throw "Official release signature (SHA256SUMS.txt.sig) is missing."
            }
            $sumsBytes = [System.IO.File]::ReadAllBytes($SumsPath)
            $sigBytes = [System.IO.File]::ReadAllBytes($SigPath)
            if ($sigBytes.Length -ne 256) {
                $sigB64 = [System.Text.Encoding]::UTF8.GetString($sigBytes).Trim()
                $sigBytes = [Convert]::FromBase64String($sigB64)
            }
            $rsa = New-Object System.Security.Cryptography.RSACryptoServiceProvider
            try {
                $rsa.FromXmlString($PublicSigningKeyXml)
                $sha256Oid = [System.Security.Cryptography.CryptoConfig]::MapNameToOID('SHA256')
                if (-not $rsa.VerifyData($sumsBytes, $sha256Oid, $sigBytes)) {
                    throw "Release manifest RSA-2048 signature verification failed."
                }
            } finally {
                $rsa.Clear()
            }
        }
        $zipFile = Join-Path $tmpStage $pkgName
        $sumsFile = Join-Path $tmpStage 'SHA256SUMS.txt'
        $sigFile = Join-Path $tmpStage 'SHA256SUMS.txt.sig'
        if ($SourceDir -and (Test-Path (Join-Path $SourceDir $pkgName)) -and (Test-Path (Join-Path $SourceDir 'SHA256SUMS.txt'))) {
            Copy-Item (Join-Path $SourceDir $pkgName) $zipFile -Force
            Copy-Item (Join-Path $SourceDir 'SHA256SUMS.txt') $sumsFile -Force
            if (-not (Test-Path (Join-Path $SourceDir 'SHA256SUMS.txt.sig'))) {
                throw "Official release signature (SHA256SUMS.txt.sig) is missing in $SourceDir."
            }
            Copy-Item (Join-Path $SourceDir 'SHA256SUMS.txt.sig') $sigFile -Force
        } else {
            Download $SumsUrl $sumsFile
            Download $SigUrl $sigFile
            Download $PackageUrl $zipFile
        }
        Verify-ManifestSignature $sumsFile $sigFile
        $sumsText = Get-Content -Path $sumsFile -Raw -Encoding UTF8
        Verify-ZipSha256 $zipFile $sumsText $pkgName
        $unpack = Join-Path $tmpStage 'unpack'
        Add-Type -AssemblyName System.IO.Compression.FileSystem
        [System.IO.Compression.ZipFile]::ExtractToDirectory($zipFile, $unpack)
        $inner = Get-ChildItem $unpack -Directory | Select-Object -First 1
        $srcRoot = if ($inner -and (Test-Path (Join-Path $inner.FullName 'Easyclip.exe'))) { $inner.FullName } else { $unpack }
        Get-ChildItem $srcRoot -Force | Where-Object { $_.Name -notin @('data', 'models') } | ForEach-Object { Copy-Item $_.FullName $InstallDir -Recurse -Force }
        if (Test-Path (Join-Path $srcRoot 'models')) {
            New-Item -ItemType Directory -Force -Path (Join-Path $InstallDir 'models') | Out-Null
            Get-ChildItem (Join-Path $srcRoot 'models') -File | ForEach-Object {
                $dstModel = Join-Path $InstallDir ('models\' + $_.Name)
                if (-not (Test-Path $dstModel)) { Copy-Item $_.FullName $dstModel -Force }
            }
        }
        Remove-Item $tmpStage -Recurse -Force -ErrorAction SilentlyContinue
    }
    $exe = Join-Path $InstallDir 'Easyclip.exe'
    if (-not (Test-Path $exe)) { throw "Easyclip.exe missing after installation." }

    Step "Step 4/5 - Verifying Easyclip runtime"
    $env:NEONCLIPPING_PORT = '8771'
    $env:NEONCLIPPING_DATA_DIR = Join-Path $InstallDir 'data\instances\8771'
    & $exe --check
    if ($LASTEXITCODE -ne 0) {
        Warn "Runtime check failed; installing Microsoft Visual C++ runtime..."
        if (Get-Command winget -ErrorAction SilentlyContinue) { & winget install -e --id Microsoft.VCRedist.2015+.x64 --silent --accept-package-agreements --accept-source-agreements | Out-Null }
        else { $vc = Join-Path $env:TEMP 'vc_redist.x64.exe'; Download 'https://aka.ms/vs/17/release/vc_redist.x64.exe' $vc; Start-Process $vc -ArgumentList '/install','/quiet','/norestart' -Wait }
        & $exe --check
        if ($LASTEXITCODE -ne 0) { throw "Easyclip.exe --check failed even after VC++ runtime install." }
    }
    Ok "Easyclip runtime verified."

    $hasOllama = [bool](Get-Command ollama -ErrorAction SilentlyContinue)
    $wantModel = $false
    if (-not $hasOllama) {
        if (Ask "Install optional local AI (Ollama + llama3.2:3b, ~2.5 GB) for AI titles and hooks?") {
            if (Get-Command winget -ErrorAction SilentlyContinue) {
                & winget install -e --id Ollama.Ollama --silent --accept-package-agreements --accept-source-agreements | Out-Null
                Refresh-Path
            }
            $hasOllama = [bool](Get-Command ollama -ErrorAction SilentlyContinue)
            $wantModel = $true
        }
    } else {
        $have = (& ollama list 2>$null) -join "`n"
        if ($have -match 'llama3\.2:3b') { Ok "Existing Ollama and llama3.2:3b preserved." }
        elseif (Ask "Ollama found. Download llama3.2:3b (~2 GB) for local AI scoring?") { $wantModel = $true }
    }
    if ($wantModel -and $hasOllama) {
        try { & ollama pull llama3.2:3b; Ok "AI model ready." } catch { Warn "Run later: ollama pull llama3.2:3b" }
    }

    Step "Step 5/5 - Creating launchers & shortcuts"
    $startBat = Join-Path $InstallDir 'Start_Easyclip.bat'
    $phoneBat = Join-Path $InstallDir 'Start-Easyclip-Phone.bat'
    Set-Content -Path $phoneBat -Value @(
        '@echo off',
        'setlocal',
        'set NEONCLIPPING_LAN=1',
        'call "%~dp0Start_Easyclip.bat"'
    ) -Encoding ASCII

    if (-not $NoShortcut) {
        try {
            $desk = [Environment]::GetFolderPath('Desktop')
            $ico = Join-Path $InstallDir 'assets\brand\easyclip.ico'
            $sh = (New-Object -ComObject WScript.Shell).CreateShortcut((Join-Path $desk 'Easyclip.lnk'))
            $sh.TargetPath = $startBat; $sh.WorkingDirectory = $InstallDir; $sh.Description = 'Easyclip - Long videos. Short clips. Made easy.'
            if (Test-Path $ico) { $sh.IconLocation = $ico }
            $sh.Save()
            $sh2 = (New-Object -ComObject WScript.Shell).CreateShortcut((Join-Path $desk 'Easyclip (phone access).lnk'))
            $sh2.TargetPath = $phoneBat; $sh2.WorkingDirectory = $InstallDir; $sh2.Description = 'Easyclip with phone remote (same Wi-Fi, PIN)'
            if (Test-Path $ico) { $sh2.IconLocation = $ico }
            $sh2.Save()
            Ok "Desktop shortcuts created."
        } catch { Warn "Desktop shortcut creation failed; use $startBat" }
    }

    Stop-Transcript | Out-Null
    Write-Host ""
    Write-Host "  EASYCLIP SETUP COMPLETE" -ForegroundColor Green
    Write-Host "  Start: $startBat | Check: Check_Easyclip.bat | Stop: Stop_Easyclip.bat"
    if (-not $NoStart) {
        Start-Process -FilePath $startBat -WorkingDirectory $InstallDir -WindowStyle Minimized
    }
} catch {
    try { Stop-Transcript | Out-Null } catch {}
    Write-Host ""
    Write-Host "  SETUP FAILED: $($_.Exception.Message)" -ForegroundColor Red
    Write-Host "  Log file: $log"
    exit 1
}

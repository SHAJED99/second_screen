param([switch]$SkipUIBuild, [switch]$SkipSend, [switch]$TabletTest, [switch]$PublicRelease)
if ($PublicRelease -and $TabletTest) { throw 'Select only one build type' }
$ErrorActionPreference = 'Stop'
$root = (Resolve-Path "$PSScriptRoot\..\..\..").Path
$out = "$root\build\windows"
$bundle = "$out\dist\TabBridge"
$flutter = "$root\project\flutter"
if (-not $SkipUIBuild) {
    Push-Location $flutter
    try {
        & ".\.fvm\flutter_sdk\bin\flutter.bat" build windows --release --no-pub -t lib/usb_desktop.dart
        if ($LASTEXITCODE) {throw 'Could not build dashboard'}
    } finally {Pop-Location}
}
$release = "$flutter\build\windows\x64\runner\Release"
$crt = Get-ChildItem 'C:\Program Files\Microsoft Visual Studio\*\*\VC\Redist\MSVC\*\x64\Microsoft.VC*.CRT' -Directory | Sort-Object FullName -Descending | Select-Object -First 1
if (!$crt) {throw 'Visual C++ redistributable runtime not found'}
$src = "$root\project\prototypes\usb_mirror"
$csc = "$env:WINDIR\Microsoft.NET\Framework64\v4.0.30319\csc.exe"
$mtt = "$root\build\mtt.zip"
if (!(Test-Path $mtt)) {
    Invoke-WebRequest -UseBasicParsing -Uri 'https://github.com/VirtualDrivers/Virtual-Display-Driver/releases/download/26.12.3/VirtualDisplayDriver-x64.Driver.Only.zip' -OutFile $mtt
}
if ((Get-FileHash $mtt).Hash -ne '9238068C6288E05445381E7BFB111D71E1A554D44F5F9293D5156D181C83C066') {throw 'Unexpected MttVDD archive'}
$archive = "$root\Amyuni-usbmmidd_v2.zip"
$ffmpeg = (Get-Command ffmpeg.exe).Source
$apk = "$src\viewer\build\outputs\apk\debug\viewer-debug.apk"
if ($PublicRelease) { $apk = "$src\viewer\build\outputs\apk\release\viewer-release.apk" }
if ((Get-FileHash $archive).Hash -ne '629B51E9944762BAE73948171C65D09A79595CF4C771A82EBC003FBBA5B24F51') {throw 'Unexpected Amyuni archive'}
if ((Get-FileHash $ffmpeg).Hash -ne '1D35E1B0D9E7374662035D71997F4EB2BFD8157AA3271CF5D5554B4889DFC2BE') {throw 'Unexpected FFmpeg build'}
New-Item -ItemType Directory -Path $out -Force | Out-Null
& "$root\build\setup-env\Scripts\python.exe" -m PyInstaller --noconfirm --onedir --name TabBridge --paths $src --workpath "$out\work" --distpath "$out\dist" --specpath "$out" "$PSScriptRoot\app.py"
if ($LASTEXITCODE) {throw 'Failed to freeze sender'}
$common = @('/nologo','/optimize+','/platform:x64','/r:System.IO.Compression.dll','/r:System.IO.Compression.FileSystem.dll')
& $csc @common /r:System.Management.dll /r:System.Windows.Forms.dll "/out:$bundle\DisplaySetup.exe" "$PSScriptRoot\AdapterCheck.cs" "/resource:$archive,driver" "/resource:$mtt,mtt" /r:System.Xml.dll "$PSScriptRoot\MttSetup.cs" "$PSScriptRoot\DisplaySetup.cs" "$PSScriptRoot\AmyuniSetup.cs"
if ($LASTEXITCODE) {throw 'Failed to build driver helper'}
if ($TabletTest) {
    & $csc @common "/out:$bundle\TabletTest.exe" "$PSScriptRoot\TabletTest.cs"
    if ($LASTEXITCODE) {throw 'Test runner compile failed'}
    & "$bundle\TabletTest.exe" --test
    if ($LASTEXITCODE) {throw 'Test runner checks failed'}
}
Copy-Item "$root\project\packaging\adb\vendor\*" $bundle
Copy-Item $apk "$bundle\TabBridge.apk"
if (!$PublicRelease) { Copy-Item $ffmpeg "$bundle\ffmpeg.exe" }
Copy-Item "$(Split-Path (Split-Path $ffmpeg))\LICENSE.txt" "$bundle\FFmpeg-License.txt"
$pythonRoot = & "$root\build\setup-env\Scripts\python.exe" -c "import sys; print(sys.base_prefix)"
Copy-Item "$pythonRoot\LICENSE.txt" "$bundle\Python-License.txt"
Copy-Item "$pythonRoot\Lib\site-packages\pywin32-312.dist-info\licenses" "$bundle\pywin32-licenses" -Recurse
Add-Type -AssemblyName System.IO.Compression.FileSystem
$zip = [IO.Compression.ZipFile]::OpenRead($archive)
try { [IO.Compression.ZipFileExtensions]::ExtractToFile($zip.GetEntry('usbmmidd_v2/License.txt'), "$bundle\Amyuni-License.txt", $true) } finally { $zip.Dispose() }
Copy-Item "$PSScriptRoot\MttVDD-License.txt" $bundle
Copy-Item "$PSScriptRoot\NOTICE.txt" $bundle
$package = "$out\package-$([guid]::NewGuid().ToString('N'))"
New-Item -ItemType Directory -Path $package | Out-Null
Copy-Item "$release\*" $package -Recurse
Copy-Item "$($crt.FullName)\*.dll" $package
Move-Item -LiteralPath $bundle -Destination "$package\engine"
$payload = "$out\payload.zip"
if (Test-Path $payload) {Remove-Item -LiteralPath $payload}
[IO.Compression.ZipFile]::CreateFromDirectory($package,$payload,[IO.Compression.CompressionLevel]::Fastest,$false)
$hash = (Get-FileHash $payload).Hash
('class Payload { public const string Hash = "' + $hash + '"; }') | Set-Content "$out\Payload.cs"
$setupName = 'TabBridge-Setup.exe'
if ($PublicRelease) {
    $common += '/define:PUBLIC_RELEASE'
    $setupName = 'TabBridge-Setup-Windows-x64.exe'
}
if ($TabletTest) {
    $common += '/define:TABLET_TEST'
    $setupName = 'PC4-Repair-Test.exe'
}
& $csc @common /target:winexe "/win32icon:$flutter\windows\runner\resources\app_icon.ico" /r:System.Drawing.dll /r:System.Windows.Forms.dll /r:Microsoft.CSharp.dll "/out:$root\build\$setupName" "/resource:$payload,payload" "$PSScriptRoot\Setup.cs" "$out\Payload.cs"
if ($LASTEXITCODE) {throw 'Failed to compile setup'}
Get-Item "$root\build\$setupName" | Select-Object FullName,Length

# Only send builds when this checkout has an explicit local destination.
if (-not $TabletTest -and -not $SkipSend -and (Test-Path "$root\.git") -and (Get-Command git -ErrorAction SilentlyContinue)) {
    $target = git -C $root config --local --default= --get tabbridge.taildropTarget
    if ($target) {
        if ($target -notmatch '^[a-zA-Z0-9][a-zA-Z0-9.-]*$') { throw 'Invalid Taildrop destination' }
        $name = "TabBridge-Setup-$(Get-Date -Format yyyyMMdd-HHmmss)-$($hash.Substring(0,8)).exe"
        Write-Host "Sending $name to $target via Taildrop"
        & tailscale file cp "--name=$name" "$root\build\$setupName" "${target}:"
        if ($LASTEXITCODE) { throw "Installer built but delivery to $target failed" }
    }
}

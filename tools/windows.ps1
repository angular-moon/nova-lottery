#requires -Version 5.1
[CmdletBinding()]
param(
    [switch] $FetchTemplate,
    [string] $Console = "godot_console.exe"
)
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$build = Join-Path $root 'build'
$cache = Join-Path $build '.cache'
$outName = 'NOVA-Live-Windows-x64'
$out = Join-Path $build $outName
$target = 'windows_release_x86_64.exe'
$templateHash = '582330ED96D4981BC408E6DB5CF2C46033C5E46C43254F229A6AB1EE1711F9EB'
$utf8 = New-Object System.Text.UTF8Encoding($false)
Add-Type -AssemblyName System.IO.Compression
Add-Type -AssemblyName System.IO.Compression.FileSystem

function New-NovaFolder([string] $Path) {
    [void] [IO.Directory]::CreateDirectory($Path)
    if ((Get-Item -LiteralPath $Path -Force).Attributes -band [IO.FileAttributes]::ReparsePoint) {
        throw "Refusing a linked build directory: $Path"
    }
}

function Resolve-NovaTemplate {
    $local = Join-Path $cache $target
    $installed = Join-Path $env:APPDATA "Godot\export_templates\4.8.stable\$target"
    foreach ($file in @($local, $installed)) {
        if ((Test-Path -LiteralPath $file -PathType Leaf) -and
            (Get-FileHash -LiteralPath $file -Algorithm SHA256).Hash -eq $templateHash) {
            return $file
        }
    }
    if (!$FetchTemplate) {
        throw "Godot 4.8 stable x64 release template not found or unexpected SHA256. Run with -FetchTemplate to cache the official release in build/.cache."
    }
    # Pinned 4.8-stable export_templates.tpz, last ZIP entry. Read only the
    # Windows release binary (37 MB compressed) instead of the 1.35 GB archive.
    $url = 'https://godot-releases.nbg1.your-objectstorage.com/4.8-stable/Godot_v4.8-stable_export_templates.tpz'
    $zip = Join-Path $cache 'windows-template.zip'
    & curl.exe -fsSL --proto '=https' --max-time 240 --retry 2 --range '1313683665-' --max-filesize 37354608 --output $zip $url
    if ($LASTEXITCODE -ne 0 -or (Get-FileHash -LiteralPath $zip -Algorithm SHA256).Hash -ne '57F8B05A3CBC8D31F55A69D57EF0F60E86CCB30E85D93CA73CE9E0352C34DA24') {
        throw "Unexpected official archive response. No binary was installed."
    }
    $stream = [IO.File]::OpenRead($zip)
    try {
        # Verified local header is 30 + 36 name + 28 extra bytes, raw DEFLATE.
        $stream.Position = 94
        $inflater = New-Object IO.Compression.DeflateStream($stream, [IO.Compression.CompressionMode]::Decompress)
        try {
            $binary = [IO.File]::Create("$local.tmp")
            try { $inflater.CopyTo($binary) } finally { $binary.Dispose() }
        } finally { $inflater.Dispose() }
    } finally { $stream.Dispose() }
    if ((Get-FileHash -LiteralPath "$local.tmp" -Algorithm SHA256).Hash -ne $templateHash) {
        throw "The release template failed its checksum."
    }
    Move-Item -LiteralPath "$local.tmp" -Destination $local -Force
    Remove-Item -LiteralPath $zip
    return $local
}

function Invoke-NovaExport([string] $Log, [string[]] $Options) {
    $file = Join-Path $cache $Log
    & $engine --headless --path $stage --log-file $file @Options | Out-Null
    if ($LASTEXITCODE -ne 0 -or !(Test-Path -LiteralPath $file) -or
        (Select-String -LiteralPath $file -Pattern 'ERROR:|SCRIPT ERROR:|SHADER ERROR:' -Quiet)) {
        if (Test-Path -LiteralPath $file) { Get-Content -Tail 28 -LiteralPath $file | Write-Host }
        throw "Godot export failed. See $file."
    }
}

New-NovaFolder $build
New-NovaFolder $cache
[IO.File]::WriteAllText((Join-Path $build '.gdignore'), '', $utf8)
if (!(Test-Path -LiteralPath (Join-Path $build '.gitignore'))) {
    [IO.File]::WriteAllText((Join-Path $build '.gitignore'), '*', $utf8)
}
$template = Resolve-NovaTemplate
$source = Get-Item -LiteralPath (Get-Command $Console -CommandType Application).Source
if ($source.LinkType) { $source = Get-Item -LiteralPath @($source.Target)[0] }
$exe = $source.Name -replace '_console\.exe$', '.exe'
if ($exe -eq $source.Name) { throw 'Specify the official Godot 4.8 *_console.exe with -Console.' }
$work = Join-Path $cache ([guid]::NewGuid().ToString('N'))
$stage = Join-Path $work 'project'
$package = Join-Path $work $outName
$engine = Join-Path $work $source.Name
try {
    New-NovaFolder $work
    New-NovaFolder $stage
    New-NovaFolder $package
    # Self-contained editor settings prevent headless imports from changing
    # the installed editor configuration or leaving .import files in source.
    Copy-Item -LiteralPath $source.FullName -Destination $engine
    Copy-Item -LiteralPath (Join-Path $source.DirectoryName $exe) -Destination $work
    [IO.File]::WriteAllText((Join-Path $work '_sc_'), '', $utf8)
    $version = & $engine --version
    if ($version -notmatch '^4\.8\.stable\.official\.') { throw "Expected official Godot 4.8 stable, found $version." }
    Write-Host "Godot $version / Windows x64 Release"

    # Only files explicitly selected here may enter the export.
    foreach ($name in @('project.godot', 'stage.tscn')) {
        Copy-Item -LiteralPath (Join-Path $root $name) -Destination $stage
    }
    foreach ($name in @('scripts','shaders','art')) { New-NovaFolder (Join-Path $stage $name) }
    Get-ChildItem -LiteralPath (Join-Path $root 'scripts') -File -Filter '*.gd' |
        Copy-Item -Destination (Join-Path $stage 'scripts')
    Get-ChildItem -LiteralPath (Join-Path $root 'shaders') -File |
        Where-Object { $_.Extension -in @('.gdshader','.gdshaderinc') -and $_.BaseName -notin @('sun','halo') } |
        Copy-Item -Destination (Join-Path $stage 'shaders')
    foreach ($series in @('knights','myths','navigators')) {
        foreach ($set in @('','_2','_3','_4')) {
            Copy-Item -LiteralPath (Join-Path $root "art\$series$set.png") -Destination (Join-Path $stage 'art')
        }
    }
    $preset = @"
[preset.0]
name="NOVA"
platform="Windows Desktop"
runnable=true
export_filter="all_resources"
script_export_mode=2
include_filter=""
exclude_filter=""

[preset.0.options]
custom_template/release="$($template.Replace('\','/'))"
binary_format/architecture="x86_64"
binary_format/embed_pck=true
debug/export_console_wrapper=0
application/modify_resources=false
application/export_angle=2
application/export_d3d12=2
texture_format/s3tc_bptc=true
texture_format/etc2_astc=false
"@
    [IO.File]::WriteAllText((Join-Path $stage 'export_presets.cfg'), $preset, $utf8)
    $notices = Join-Path $work 'GODOT_NOTICES.txt'
    $example = Join-Path $work 'employees.example.csv'
    Invoke-NovaExport 'notices.log' @('--quit-after','2','--script',(Join-Path $PSScriptRoot 'write_notices.gd'),'--',$notices,$example)
    Invoke-NovaExport 'check.log' @('--check-only','--script','res://scripts/app.gd')
    $release = Join-Path $package 'NOVA.exe'
    Invoke-NovaExport 'windows.log' @('--export-release','NOVA',$release)
    # The template hash was verified before export. Embedding changes the executable.
    if (@(Get-ChildItem -Force -LiteralPath $package).Count -ne 1 -or
        (Get-Item -LiteralPath $release).Length -lt ((Get-Item -LiteralPath $template).Length + 10000000)) {
        throw 'Expected a standalone NOVA.exe with embedded project textures.'
    }
    $smoke = Start-Process -FilePath $release -WorkingDirectory $package -WindowStyle Hidden -PassThru -Wait -ArgumentList '--headless --log-file ../smoke.log --quit-after 2 -- --demo'
    $log = Join-Path $work 'smoke.log'
    Copy-Item -LiteralPath $log -Destination $cache -Force
    if ($smoke.ExitCode -ne 0 -or
        !(Select-String -LiteralPath $log -Pattern 'Godot Engine' -Quiet) -or
        (Select-String -LiteralPath $log -Pattern 'ERROR:|SCRIPT ERROR:|SHADER ERROR:' -Quiet)) {
        throw 'Headless release smoke test failed. See build/.cache/smoke.log.'
    }
    Write-Host 'Standalone EXE smoke test passed.'
    Move-Item -LiteralPath $notices,$example -Destination $package
    Copy-Item -LiteralPath (Join-Path $root 'docs\NOVA-Windows.txt') -Destination $package
    $entries = @('NOVA.exe','GODOT_NOTICES.txt','NOVA-Windows.txt','employees.example.csv')
    if ((Get-ChildItem -Force -LiteralPath $package).Count -ne $entries.Count) { throw 'Unexpected files in package.' }
    foreach ($name in $entries) {
        if ((Get-Item -LiteralPath (Join-Path $package $name)).Length -lt 100) { throw "Incomplete export: $name" }
    }
    $zip = Join-Path $work "$outName.zip"
    $archive = [IO.Compression.ZipFile]::Open($zip, [IO.Compression.ZipArchiveMode]::Create)
    try {
        foreach ($name in $entries) {
            [void] [IO.Compression.ZipFileExtensions]::CreateEntryFromFile(
                $archive, (Join-Path $package $name), "$outName/$name", [IO.Compression.CompressionLevel]::Optimal)
        }
    } finally { $archive.Dispose() }
    New-NovaFolder $out
    foreach ($name in $entries) {
        Copy-Item -LiteralPath (Join-Path $package $name) -Destination $out -Force
    }
    $oldPack = Join-Path $out 'NOVA.pck'
    if (Test-Path -LiteralPath $oldPack -PathType Leaf) {
        Remove-Item -LiteralPath $oldPack
    }
    Copy-Item -LiteralPath $zip -Destination $build -Force
    Write-Host "Launch: $out\NOVA.exe"
    Write-Host "Archive: $build\$outName.zip"
} finally {
    if (Test-Path -LiteralPath $work) {
        $checked = (Resolve-Path -LiteralPath $work).ProviderPath
        if ((Split-Path -Parent $checked) -eq (Resolve-Path -LiteralPath $cache).ProviderPath -and
            (Split-Path -Leaf $checked) -match '^[a-f0-9]{32}$' -and
            !((Get-Item -LiteralPath $checked).Attributes -band [IO.FileAttributes]::ReparsePoint)) {
            Remove-Item -LiteralPath $checked -Recurse -Force
        }
    }
}

# Run locally on the Windows account which created the signing identity.
# No passphrases on the command line or in tracked files.
[CmdletBinding()]
param([string]$BackupTo)

$ErrorActionPreference = 'Stop'
$root = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '../..')).Path
$dir = Join-Path $env:LOCALAPPDATA 'NOVA-Lottery\signing'
$store = Join-Path $dir 'nova-release.p12'
$protected = Join-Path $dir 'nova-release.dpapi'
if (!(Test-Path -LiteralPath $store -PathType Leaf) -or !(Test-Path -LiteralPath $protected -PathType Leaf)) {
    throw 'The local NOVA signing identity was not found. See docs/build.md.'
}
$jdk = if ($env:JAVA_HOME) { $env:JAVA_HOME } else { Join-Path $root '.tmp\android-tools\java' }
$keytool = Join-Path $jdk 'bin\keytool.exe'
$pass = ConvertTo-SecureString -String (Get-Content -LiteralPath $protected -Raw)
$prior = @{}
foreach ($name in @('NOVA_ANDROID_STORE_PASS','NOVA_ANDROID_KEY_PASS','NOVA_ANDROID_KEYSTORE',
        'NOVA_ANDROID_ALIAS','NOVA_ANDROID_RELEASE','NOVA_ANDROID_VERSION_CODE')) {
    $prior[$name] = [Environment]::GetEnvironmentVariable($name)
}
try {
    $env:NOVA_ANDROID_KEYSTORE = $store
    $env:NOVA_ANDROID_ALIAS = 'nova-release'
    $env:NOVA_ANDROID_RELEASE = '1'
    $env:NOVA_ANDROID_VERSION_CODE = $null
    $env:NOVA_ANDROID_KEY_PASS = $null
    $env:NOVA_ANDROID_STORE_PASS = [Net.NetworkCredential]::new('', $pass).Password
    if ($BackupTo) {
        $destination = [IO.Path]::GetFullPath($BackupTo, (Get-Location).Path)
        if ($destination.StartsWith($root + '\', [StringComparison]::OrdinalIgnoreCase) -or
                (Test-Path -LiteralPath $destination) -or [IO.Path]::GetExtension($destination) -ne '.p12') {
            throw 'Choose a new .p12 backup path outside the repository.'
        }
        $backupPass = Read-Host 'New portable backup password (at least 16 characters)' -AsSecureString
        try {
            if ($backupPass.Length -lt 16) { throw 'Use at least 16 characters.' }
            $env:NOVA_BACKUP_PASSWORD = [Net.NetworkCredential]::new('', $backupPass).Password
            & $keytool -importkeystore -srckeystore $store -srcstoretype PKCS12 -srcalias nova-release -srcstorepass:env NOVA_ANDROID_STORE_PASS -destkeystore $destination -deststoretype PKCS12 -destalias nova-release -deststorepass:env NOVA_BACKUP_PASSWORD -destkeypass:env NOVA_BACKUP_PASSWORD
            if ($LASTEXITCODE -ne 0) { throw 'Could not export the backup.' }
        } finally {
            $env:NOVA_BACKUP_PASSWORD = $null
            $backupPass.Dispose()
        }
        # Re-enter the password to verify that the portable copy is readable.
        & $keytool -list -keystore $destination -alias nova-release
        if ($LASTEXITCODE -ne 0) { throw 'Could not verify the backup.' }
    } else {
        & node (Join-Path $root 'nova.js') build android
        if ($LASTEXITCODE -ne 0) { throw 'Signed Android build failed.' }
    }
} finally {
    $pass.Dispose()
    foreach ($name in $prior.Keys) {
        [Environment]::SetEnvironmentVariable($name, $prior[$name], 'Process')
    }
}

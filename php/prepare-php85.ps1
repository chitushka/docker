[CmdletBinding()]
param(
    [string]$MqseriesSource = 'D:\workspace\CLionProjects\mqseries\mqseries-0.15.0',
    [string]$ArtemisSource = 'D:\workspace\CLionProjects\php-artemis',
    [string]$LeptonicaSource = 'D:\workspace\CLionProjects\php-leptonica',
    [string]$OracleSdk = '',
    [string]$IbmMqSdk = 'C:\Users\User\Downloads\10.0.0.5-IBM-MQC-Redist-LinuxX64.tar.gz'
)
$ErrorActionPreference = 'Stop'
if (!$OracleSdk) { $OracleSdk = Join-Path $PSScriptRoot 'oracle' }
$sources = @{ mqseries = $MqseriesSource; artemis = $ArtemisSource; leptonica = $LeptonicaSource }
$archives = @{
    'oracle-basic.zip' = (Join-Path $OracleSdk 'instantclient-basic-linux.x64-21.11.0.0.0dbru.zip')
    'oracle-sdk.zip' = (Join-Path $OracleSdk 'instantclient-sdk-linux.x64-21.11.0.0.0dbru.zip')
    'ibm-mq.tar.gz' = $IbmMqSdk
}
foreach ($source in $sources.Values) {
    if (!(Test-Path -LiteralPath (Join-Path $source 'config.m4') -PathType Leaf)) { throw "Нет config.m4: $source" }
}
foreach ($archive in $archives.Values) {
    if (!(Test-Path -LiteralPath $archive -PathType Leaf)) { throw "Нет SDK: $archive" }
}
$target = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '.build/php85'))
$allowed = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '.build')) + [IO.Path]::DirectorySeparatorChar
if (!$target.StartsWith($allowed, [StringComparison]::OrdinalIgnoreCase)) { throw 'Небезопасный путь подготовки' }
if (Test-Path -LiteralPath $target) { Remove-Item -LiteralPath $target -Recurse -Force }
New-Item -ItemType Directory -Path $target | Out-Null
# Копируются рабочие файлы, включая незакоммиченные; продукты phpize не нужны.
$excludedDirs = @('.git', '.idea', '.cache', '.codex', '.claude', 'autom4te.cache', '.libs', '.deps', 'build', 'modules', 'sdk', 'vendor', 'node_modules')
$excludedFiles = @('Makefile', 'Makefile.objects', 'Makefile.fragments', 'config.h', 'config.h.in', 'config.log', 'config.status', 'config.nice', 'configure', 'configure.ac', 'libtool', 'run-tests.php', '*.lo', '*.la', '*.o', '*.so', '*.dep', '*.out', '*.diff', '*.exp')
foreach ($name in $sources.Keys) {
    $dest = Join-Path $target $name
    & robocopy $sources[$name] $dest /E /NFL /NDL /NJH /NJS /NP /XD $excludedDirs /XF $excludedFiles
    if ($LASTEXITCODE -ge 8) { throw "Ошибка копирования $name : $LASTEXITCODE" }
}
$manifest = @()
foreach ($name in $archives.Keys) {
    Copy-Item -LiteralPath $archives[$name] -Destination (Join-Path $target $name)
    $manifest += "$((Get-FileHash -LiteralPath (Join-Path $target $name) -Algorithm SHA256).Hash.ToLower())  $name"
}
[IO.File]::WriteAllLines((Join-Path $target 'SHA256SUMS'), $manifest, [Text.UTF8Encoding]::new($false))
Write-Host "Контекст подготовлен: $target"
Write-Host 'docker build --platform linux/amd64 -f php/Dockerfile.php8.5-fpm -t chitushka/php:8.5-fpm php'
exit 0

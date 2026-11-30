param(
    [string]$PluginPath = 'C:\ProgramData\aviutl2\Plugin\SYNC_Ranking\SYNC_Ranking.auf2',
    [string]$ImageDirectory
)

# 本番 AUF2 を検査 EXE から読み込む。
$ErrorActionPreference = 'Stop'
$projectDirectory = Split-Path -Parent $PSScriptRoot
$outputDirectory = Join-Path $projectDirectory 'Win64\Verification'
$dcuDirectory = Join-Path $outputDirectory 'DCU'
if (-not $ImageDirectory) { $ImageDirectory = Join-Path $outputDirectory 'Images' }
$PluginPath = [IO.Path]::GetFullPath($PluginPath)
$ImageDirectory = [IO.Path]::GetFullPath($ImageDirectory)
New-Item -ItemType Directory -Path $dcuDirectory -Force | Out-Null
$delphi = 'C:\Program Files (x86)\Embarcadero\Studio\37.0'
$compiler = Join-Path $delphi 'bin\dcc64.exe'
$libraryDirectory = Join-Path $delphi 'lib\Win64\release'
Push-Location $PSScriptRoot
try {
    & $compiler '--no-config' '-B' '-Q' '-TX.exe' '-$R+' '-$Q+' `
        "-U$libraryDirectory;$libraryDirectory\JA" "-E$outputDirectory" "-NU$dcuDirectory" 'Ranking_RenderTests.dpr'
    if ($LASTEXITCODE -ne 0) { throw 'Ranking verification build failed.' }
    & (Join-Path $outputDirectory 'Ranking_RenderTests.exe') $PluginPath $ImageDirectory
    if ($LASTEXITCODE -ne 0) { throw 'Production AUF2 verification failed.' }
}
finally { Pop-Location }

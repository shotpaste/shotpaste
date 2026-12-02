param(
    [ValidateSet("Debug", "Release")]
    [string]$Configuration = "Debug",
    [switch]$Publish
)

$ErrorActionPreference = "Stop"
$repositoryRoot = Split-Path -Parent $PSScriptRoot
$solution = Join-Path $repositoryRoot "platforms/windows/ShotPaste.Windows.sln"
$project = Join-Path $repositoryRoot "platforms/windows/src/ShotPaste.Windows/ShotPaste.Windows.csproj"

function Get-ShotPasteBuildProperty {
    param([Parameter(Mandatory = $true)][string]$Name)

    $result = & dotnet msbuild $project -nologo -p:Configuration=$Configuration -p:Platform=x64 "-getProperty:$Name"
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
    $value = ($result | Where-Object { -not [string]::IsNullOrWhiteSpace($_) } | Select-Object -Last 1).Trim()
    if ([string]::IsNullOrWhiteSpace($value)) { throw "MSBuild property '$Name' is empty." }
    return $value
}

function Test-ShotPasteBuildIdentity {
    param([Parameter(Mandatory = $true)][string]$Executable)

    if (-not (Test-Path -LiteralPath $Executable -PathType Leaf)) {
        throw "ShotPaste app artifact was not found: $Executable"
    }
    $process = Start-Process -FilePath $Executable -ArgumentList "--verify-build-identity" -PassThru
    if (-not $process.WaitForExit(30000)) {
        try { $process.Kill() } catch [System.InvalidOperationException] { }
        throw "ShotPaste build identity verification timed out: $Executable"
    }
    if ($process.ExitCode -ne 0) {
        throw "ShotPaste build identity verification failed with exit code $($process.ExitCode): $Executable"
    }
    Write-Host "Verified $Configuration app identity: $Executable"
}

dotnet restore $solution -p:Platform=x64
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
# dotnet test builds test projects and their dependencies, but not the standalone
# E2E executables. Build the solution explicitly so -SkipBuild desktop gates use
# artifacts from this exact source revision, including on a fresh checkout.
dotnet build $solution -c $Configuration -p:Platform=x64 --no-restore
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
$targetDirectory = Get-ShotPasteBuildProperty -Name "TargetDir"
$assemblyName = Get-ShotPasteBuildProperty -Name "AssemblyName"
$application = Join-Path $targetDirectory "$assemblyName.exe"
Test-ShotPasteBuildIdentity -Executable $application

# The parity runner owns each test execution and its current-run evidence.
# Real desktop E2E is orchestrated
# by test-windows-parity.ps1 -Tier Interactive on the dedicated Windows node.
& (Join-Path $PSScriptRoot "test-windows-parity.ps1") `
    -Configuration $Configuration `
    -Tier Headless `
    -FullSuite `
    -ProductExecutable $application `
    -SkipBuild
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

if ($Publish) {
    dotnet publish $project -c $Configuration -r win-x64 --self-contained true -p:Platform=x64 -p:PublishSingleFile=true
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
    $publishDirectory = Join-Path $targetDirectory "publish"
    Test-ShotPasteBuildIdentity -Executable (Join-Path $publishDirectory "$assemblyName.exe")
    $recorderPackage = Get-ShotPasteBuildProperty -Name "PkgScreenRecorderLib"
    $packageDll = Join-Path $recorderPackage "build\x64\ScreenRecorderLib.dll"
    $publishedDll = Join-Path $publishDirectory "ScreenRecorderLib.dll"
    if ((Get-FileHash -LiteralPath $publishedDll).Hash -ne (Get-FileHash -LiteralPath $packageDll).Hash) {
        throw "Published ScreenRecorderLib.dll differs from the restored x64 package."
    }
    Write-Host "Verified published ScreenRecorderLib.dll against the restored x64 package."
}

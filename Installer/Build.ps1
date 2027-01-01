#requires -Version 7.0
[CmdletBinding()]
param([Parameter(Mandatory)][string]$UE4SSArchive,[switch]$WithTests)
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
Add-Type -AssemblyName System.IO.Compression.FileSystem
$project=(Get-Item -LiteralPath $PSScriptRoot).Parent.FullName
$work=Join-Path $project '.share-qa'
[void][IO.Directory]::CreateDirectory($work)
if((Get-Item -LiteralPath $work).Attributes -band [IO.FileAttributes]::ReparsePoint){throw 'Unexpected link'}
$pkg=(Get-Item -LiteralPath $UE4SSArchive).FullName
# https://github.com/UE4SS-RE/RE-UE4SS/releases/expanded_assets/v4.0.0
if((Get-FileHash -LiteralPath $pkg).Hash -ne '251AD0D1381A241750E036F5918CBF2B5D7EC58EBC608CB2DD09D459D0C81E45'){ throw 'Expected official UE4SS_v4.0.0.zip' }
$base=Join-Path $project 'TJMultiplayerSave'
if(-not (Select-String -LiteralPath "$base\Scripts\main.lua" -SimpleMatch 'local MOD_VERSION = "1.3.0"' -Quiet)){throw 'Wrong mod version'}
$utf=[Text.UTF8Encoding]::new($false)
$utfBom=[Text.UTF8Encoding]::new($true)
$payload=Join-Path $work 'payload.zip'
$manifest=Join-Path $work 'Manifest.cs'
$runtime=@('dwmapi.dll','ue4ss/UE4SS.dll','ue4ss/UE4SS-settings.ini','ue4ss/LICENSE','ue4ss/Mods/shared/UEHelpers/UEHelpers.lua')
$release=@('Scripts/crew.lua','Scripts/flightdesk.lua','Scripts/FlightMenu.dll','Scripts/json.lua','Scripts/main.lua','NOTICE.txt','使用说明.md')
$records=[Collections.Generic.List[string]]::new()
function Write-ZipEntry([IO.Compression.ZipArchive]$Zip,[string]$Name,[byte[]]$Data){
    $entry=$Zip.CreateEntry($Name,[IO.Compression.CompressionLevel]::Optimal)
    $target=$entry.Open()
    try{ $target.Write($Data,0,$Data.Length) }finally{ $target.Dispose() }
}
function Write-InstallerResource([string]$Name,[byte[]]$Data){
    Write-ZipEntry $dest $Name $Data
    $record='            {@"'+$Name.Replace('/','\')+'","'+[Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($Data))+'"},'
    $records.Add($record)
}
$zip=[IO.Compression.ZipFile]::OpenRead($pkg)
$stream=[IO.File]::Create($payload)
$dest=[IO.Compression.ZipArchive]::new($stream,[IO.Compression.ZipArchiveMode]::Create,$false,$utf)
try{
    foreach($name in $runtime){
        $s=$zip.GetEntry($name).Open()
        $m=[IO.MemoryStream]::new()
        try{$s.CopyTo($m);$bytes=$m.ToArray()}finally{$s.Dispose();$m.Dispose()}
        if($name -eq 'ue4ss/LICENSE'){$license=$bytes}
        Write-InstallerResource $name $bytes
    }
    foreach($item in $release){
       $file=Join-Path $base $item
       if((Get-Item -LiteralPath $file -Force).Attributes -band [IO.FileAttributes]::ReparsePoint){throw 'Payload link refused'}
       $data=[IO.File]::ReadAllBytes($file)
       if($item -eq 'Scripts/flightdesk.lua'){
           $originalLine='    local fn,why=package.loadlib(dir.."FlightMenu.dll","ReadFlightMenu")'
           $lua=$utf.GetString($data)
           if(-not $lua.Contains($originalLine)){throw 'Check path binding code before packaging'}
           $fix=[IO.File]::ReadAllText("$PSScriptRoot\WindowsPath.lua").TrimEnd()
           $data=$utf.GetBytes($lua.Replace($originalLine,$fix))
       }
       Write-InstallerResource ("ue4ss/Mods/TJMultiplayerSave/"+$item) $data
    }
} finally { $dest.Dispose();$stream.Dispose();$zip.Dispose() }
$lines=@('using System.Collections.Generic;','namespace FlightDeskSetup { internal static class Manifest {','internal static readonly Dictionary<string,string> Files = new Dictionary<string,string> {') + $records.ToArray() + @('}; } }')
[IO.File]::WriteAllLines($manifest,[string[]]$lines,$utfBom)
$compiler=Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\csc.exe'
$manualDir=Join-Path $work 'manual'
if((Test-Path -LiteralPath $manualDir) -and ((Get-Item -LiteralPath $manualDir).Attributes -band [IO.FileAttributes]::ReparsePoint)){throw 'Unexpected manual directory link'}
& $compiler '/target:exe' '/nologo' '/codepage:65001' '/platform:x64' '/optimize+' '/debug-' '/warnaserror+' '/r:System.Drawing.dll' "/out:$work\Manual.exe" "$PSScriptRoot\Manual.cs"
if($LASTEXITCODE -ne 0){throw 'Manual failed to compile'}
& "$work\Manual.exe" $project
if($LASTEXITCODE -ne 0){throw 'Manual layout failed'}
$exe=Join-Path $work '航班存档安装器.exe'
$cargs=@('/nologo','/codepage:65001','/platform:x64','/optimize+','/debug-','/warn:4','/warnaserror+','/r:System.Core.dll','/r:System.Windows.Forms.dll','/r:System.Drawing.dll','/r:System.IO.Compression.dll',"/resource:$payload,FlightDesk.files",$manifest,"$PSScriptRoot\Package.cs","$PSScriptRoot\FlightForm.cs")
& $compiler '/target:winexe' "/win32icon:$manualDir\FlightDesk.ico" "/out:$exe" @cargs
if($LASTEXITCODE -ne 0){throw 'C# compilation failed'}
if($WithTests) {
    & $compiler '/target:exe' '/main:FlightDeskSetup.InstallTests' "/out:$work\Tests.exe" @cargs "$PSScriptRoot\InstallTests.cs"
    if($LASTEXITCODE -ne 0){throw 'Tests failed to compile'}
}
$help=Join-Path $work '先看这里.txt'
[IO.File]::WriteAllText($help,([IO.File]::ReadAllText("$PSScriptRoot\Guide.txt").ReplaceLineEndings([Environment]::NewLine)),$utfBom)
$bundle=Join-Path $work '航班存档-房主安装包-1.3.0.zip'
$stream=[IO.File]::Create($bundle)
$outer=[IO.Compression.ZipArchive]::new($stream,[IO.Compression.ZipArchiveMode]::Create,$false,$utf)
try{
    Write-ZipEntry $outer '航班存档安装器.exe' ([IO.File]::ReadAllBytes($exe))
    Write-ZipEntry $outer '先看这里.txt' ([IO.File]::ReadAllBytes($help))
    Write-ZipEntry $outer '新手图解.png' ([IO.File]::ReadAllBytes("$manualDir\航班存档-新手图解.png"))
    foreach($part in '1-安装到电脑.png','2-第一次保存.png','3-下次继续玩.png'){
        Write-ZipEntry $outer "分步图解/$part" ([IO.File]::ReadAllBytes("$manualDir\$part"))
    }
    Write-ZipEntry $outer '许可/UE4SS-LICENSE.txt' $license
    Write-ZipEntry $outer '许可/NOTICE.txt' ([IO.File]::ReadAllBytes("$base\NOTICE.txt"))
}finally{$outer.Dispose();$stream.Dispose()}
Get-Item -LiteralPath $exe,$bundle|Select-Object Name,Length

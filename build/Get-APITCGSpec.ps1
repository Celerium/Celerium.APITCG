<#
.NOTES
    Copyright 1990-2027 Celerium

    NAME: Get-APITCGSpec.ps1
    Type: PowerShell

        AUTHOR:  David Schulte
        DATE:    2026-11-21
        EMAIL:   celerium@Celerium.org
        Updated: 2026-12-03

    TODO:

.SYNOPSIS
    Downloads the latest online APITCG OpenAPI spec to the docs folder

.DESCRIPTION
    The Get-APITCGSpec.ps1 script downloads the public OpenAPI spec of the APITCG REST API
    (https://docs.apitcg.com/openapi.json) and saves it as docs\apitcg.json, which is the spec
    New-PublicFunctions.ps1 generates the public functions from & Invoke-ModuleBuild.ps1 copies into
    the built module

    The spec is public, no API key is needed to download it. The spec is saved exactly as it is
    downloaded (without a byte order mark) so that it always matches the vendor's spec

    The script never overwrites a different file without keeping it. When docs\apitcg.json already
    exists & is different, the existing file is copied to build\Archive\<date> first. When the
    existing file is the same (line endings & trailing whitespace are ignored) nothing is changed

    After a download that replaced the spec, run Compare-APITCGSpec.ps1 to review the differences &
    New-PublicFunctions.ps1 to regenerate the functions

    The script works on Windows PowerShell 5.1, PowerShell 7+, Linux, & macOS

.PARAMETER Uri
    Url of the online OpenAPI spec

    Default value: https://docs.apitcg.com/openapi.json

.PARAMETER ReferencePath
    Uses a local spec file instead of downloading one, helpful for testing or offline use

.PARAMETER Path
    The file to save the spec as

    Default value: docs\apitcg.json in the repository

.EXAMPLE
    .\Get-APITCGSpec.ps1

    Downloads the online spec & saves it as docs\apitcg.json

.EXAMPLE
    .\Get-APITCGSpec.ps1 -ReferencePath .\openapi.json -Verbose

    Saves a local copy of the spec & shows the progress

.EXAMPLE
    .\Get-APITCGSpec.ps1 -WhatIf

    Shows what would be saved without writing any files

.INPUTS
    N/A

.OUTPUTS
    PSCustomObject

.LINK
    https://celerium.org

#>

<############################################################################################
                                        Code
############################################################################################>
#Requires -Version 5.1

#Region     [ Parameters ]

[CmdletBinding(DefaultParameterSetName = 'Online', SupportsShouldProcess = $true)]
    param (
        [Parameter(Mandatory = $false, ParameterSetName = 'Online')]
        [ValidateNotNullOrEmpty()]
        [string]$Uri = 'https://docs.apitcg.com/openapi.json',

        [Parameter(Mandatory = $true, ParameterSetName = 'File')]
        [ValidateNotNullOrEmpty()]
        [string]$ReferencePath,

        [Parameter(Mandatory = $false)]
        [ValidateNotNullOrEmpty()]
        [string]$Path
    )

#EndRegion  [ Parameters ]

Write-Verbose ''
Write-Verbose "START - $(Get-Date -Format yyyy-MM-dd-HH:mm)"
Write-Verbose ''

$StartDate = Get-Date

#Region     [ Prerequisites ]

$RootPath = Split-Path -Path $PSScriptRoot -Parent
if (-not $Path) { $Path = Join-Path -Path (Join-Path -Path $RootPath -ChildPath 'docs') -ChildPath 'apitcg.json' }

function ConvertFrom-SpecJson {
    # Reads a JSON spec into dictionaries & arrays, objects can have property names that only differ by case
    param ([string]$Text, [string]$Source)

    try {
        if ($PSVersionTable.PSVersion.Major -ge 7) {
            return (ConvertFrom-Json -InputObject $Text -AsHashtable -Depth 200 -ErrorAction Stop)
        }

        Add-Type -AssemblyName System.Web.Extensions
        $Serializer = New-Object -TypeName System.Web.Script.Serialization.JavaScriptSerializer
        $Serializer.MaxJsonLength   = [int]::MaxValue
        $Serializer.RecursionLimit  = 1000
        return ,$Serializer.DeserializeObject($Text)
    }
    catch { throw "The spec from [ $Source ] is not valid JSON - $($_.Exception.Message)" }
}

function Get-DictionaryValue {
    # Case sensitive value lookup that returns $null when the key is missing or the object is not a dictionary
    param ($Dictionary, [string]$Key)

    if ($Dictionary -isnot [System.Collections.IDictionary]) { return $null }
    if (@($Dictionary.Keys) -ccontains $Key) { return $Dictionary[$Key] }
    return $null
}

function Get-EndpointCount {
    # The number of endpoints (an HTTP method of a path) in the spec
    param ($PathDictionary)

    $Count = 0
    foreach ($PathItem in $PathDictionary.Values) {
        if ($PathItem -isnot [System.Collections.IDictionary]) { continue }
        foreach ($Method in 'get', 'post', 'put', 'patch', 'delete', 'head', 'options') {
            if (@($PathItem.Keys) -ccontains $Method) { $Count++ }
        }
    }
    return $Count
}

#EndRegion  [ Prerequisites ]

#Region     [ Download ]

Write-Verbose " - (1/3) - $(Get-Date -Format MM-dd-HH:mm) - Getting the spec"

if ($PSCmdlet.ParameterSetName -eq 'File') {

    if (-not (Test-Path -Path $ReferencePath -PathType Leaf)) { throw "The reference spec was not found at [ $ReferencePath ]" }

    $Source = (Resolve-Path -Path $ReferencePath).ProviderPath
    $Bytes  = [System.IO.File]::ReadAllBytes($Source)

}
else {

    $Source = $Uri

    # Windows PowerShell does not always negotiate TLS 1.2 by default
    if ($PSEdition -eq 'Desktop') {
        [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
    }

    try { $Response = Invoke-WebRequest -Uri $Uri -Method GET -UseBasicParsing -ErrorAction Stop }
    catch { throw "Unable to download the spec from [ $Uri ] - $($_.Exception.Message)" }

    # The raw bytes are used, Windows PowerShell can not decode a response without a charset reliably
    $Stream = $Response.RawContentStream
    $Bytes  = if ($Stream -is [System.IO.MemoryStream]) { $Stream.ToArray() } else { [System.Text.Encoding]::UTF8.GetBytes([string]$Response.Content) }

}

$Text = [System.Text.Encoding]::UTF8.GetString($Bytes).TrimStart([char]0xFEFF)

#EndRegion  [ Download ]

#Region     [ Validate ]

Write-Verbose " - (2/3) - $(Get-Date -Format MM-dd-HH:mm) - Validating the spec"

if ($Text.TrimStart() -notmatch '^\{') { throw "The spec from [ $Source ] is not a JSON document" }

$Spec = ConvertFrom-SpecJson -Text $Text -Source $Source

if (-not (Get-DictionaryValue -Dictionary $Spec -Key 'openapi') -and -not (Get-DictionaryValue -Dictionary $Spec -Key 'swagger')) { throw "The file from [ $Source ] is not an OpenAPI spec, it does not have an openapi or swagger property" }

$Paths = Get-DictionaryValue -Dictionary $Spec -Key 'paths'
if ($Paths -isnot [System.Collections.IDictionary] -or $Paths.Count -eq 0) { throw "The spec from [ $Source ] does not have any paths" }

$Info = Get-DictionaryValue -Dictionary $Spec -Key 'info'
if (-not (Get-DictionaryValue -Dictionary $Info -Key 'version')) { throw "The spec from [ $Source ] does not have an info.version value" }

$SpecVersion = ("$($Info['version'])").Trim()

# The spec is saved as it was downloaded, without a byte order mark
$Bytes = [System.Text.UTF8Encoding]::new($false).GetBytes($Text)

#EndRegion  [ Validate ]

#Region     [ Save ]

Write-Verbose " - (3/3) - $(Get-Date -Format MM-dd-HH:mm) - Saving [ $Path ]"

$Status      = 'Created'
$ArchiveFile = $null

if (Test-Path -Path $Path -PathType Leaf) {

    # Line endings & trailing whitespace at the end of the file are not a difference
    $ExistingText   = [System.IO.File]::ReadAllText($Path).TrimStart([char]0xFEFF) -replace "`r`n", "`n"
    $SameFile       = $ExistingText.TrimEnd() -ceq (($Text -replace "`r`n", "`n").TrimEnd())

    $Status = if ($SameFile) { 'Unchanged' } else { 'Replaced' }

}

$FileName = Split-Path -Path $Path -Leaf

if ($Status -eq 'Replaced') {

    # The previous file is kept so that nothing is lost
    $ArchiveFolder  = Join-Path -Path (Join-Path -Path (Join-Path -Path $RootPath -ChildPath 'build') -ChildPath 'Archive') -ChildPath (Get-Date -Format 'yyyyMMdd-HHmmss')
    $ArchiveFile    = Join-Path -Path $ArchiveFolder -ChildPath $FileName

    if ($PSCmdlet.ShouldProcess($Path, "Replace with the new spec (the existing file is copied to [ $ArchiveFile ])")) {
        New-Item -Path $ArchiveFolder -ItemType Directory -Force > $null
        Copy-Item -Path $Path -Destination $ArchiveFile -Force
        [System.IO.File]::WriteAllBytes($Path, $Bytes)
    }
    else { $ArchiveFile = $null }

}
elseif ($Status -eq 'Created') {

    if ($PSCmdlet.ShouldProcess($Path, 'Save the spec')) {
        $Folder = Split-Path -Path $Path -Parent
        if ($Folder -and -not (Test-Path -Path $Folder -PathType Container)) { New-Item -Path $Folder -ItemType Directory -Force > $null }
        [System.IO.File]::WriteAllBytes($Path, $Bytes)
    }

}

#EndRegion  [ Save ]

Write-Verbose ''
Write-Verbose "END - $(Get-Date -Format yyyy-MM-dd-HH:mm)"
Write-Verbose ''

$TimeToComplete = New-TimeSpan -Start $StartDate -End (Get-Date)
Write-Verbose 'Time to complete'
Write-Verbose ($TimeToComplete | Select-Object * -ExcludeProperty Ticks,Total*,Milli* | Out-String)

[PSCustomObject]@{
    Status      = $Status
    Path        = $Path
    SpecVersion = $SpecVersion
    Title       = "$(Get-DictionaryValue -Dictionary $Info -Key 'title')"
    Endpoints   = Get-EndpointCount -PathDictionary $Paths
    Source      = $Source
    ArchivePath = $ArchiveFile
}

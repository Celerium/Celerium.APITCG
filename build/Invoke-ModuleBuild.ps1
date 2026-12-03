<#
.NOTES
    Copyright 1990-2027 Celerium

    NAME: Invoke-ModuleBuild.ps1
    Type: PowerShell

        AUTHOR:  David Schulte
        DATE:    2023-04-1
        EMAIL:   celerium@Celerium.org
        Updated: 2026-11-21

    TODO:

.SYNOPSIS
    Builds & prepares a PowerShell module for deployment

.DESCRIPTION
    The Invoke-ModuleBuild.ps1 script builds & prepares a PowerShell
    module for deployment

    The built module (build\<ModuleName>\<Version>) contains the module manifest, a single
    .psm1 file with every private & public function, & the OpenAPI spec (docspitcg.json) the functions are generated from

.PARAMETER ModuleName
    The name of the module to build

    Example: Celerium.APITCG

.PARAMETER Version
    The module version (must be a valid System.Version such as PowerShell supports for modules)

.PARAMETER UnversionedOutputDirectory
    Overrides the VersionedOutputDirectory, producing an OutputDirectory without a version number as the last folder

.EXAMPLE
    .\Invoke-ModuleBuild.ps1 -Version 1.2.3

    Compiles the module files located in ..\moduleName and builds
    a combined module in ...\build\moduleName\1.2.3

.INPUTS
    N/A

.OUTPUTS
    N/A

.LINK
    https://celerium.org

#>

<############################################################################################
                                        Code
############################################################################################>
#Requires -Version 5.1
#Requires -Modules @{ ModuleName="ModuleBuilder";   ModuleVersion="3.2.18" }

#Region  [ Parameters ]

[CmdletBinding(SupportsShouldProcess = $true)]
    param (
        [Parameter(Mandatory = $false)]
        [ValidateNotNullOrEmpty()]
        [string]$ModuleName = 'Celerium.APITCG',

        [Parameter(Mandatory=$true)]
        [ValidateNotNullOrEmpty()]
        [string]$Version,

        [Parameter(Mandatory=$false)]
        [switch]$UnversionedOutputDirectory
    )

#EndRegion  [ Parameters ]

Write-Verbose ''
Write-Verbose "START - $(Get-Date -Format yyyy-MM-dd-HH:mm)"
Write-Verbose ''

#Region     [ Prerequisites ]

$StartDate = Get-Date

#EndRegion  [ Prerequisites ]

#Region     [ Build Module ]

try {

    $RootPath = Split-Path -Path $PSScriptRoot -Parent

    $ModulePath         = Join-Path -Path $RootPath -ChildPath $ModuleName
    $SourcePath         = Join-Path -Path $ModulePath -ChildPath "$ModuleName.psd1"
    $OutputDirectory    = Join-Path -Path $RootPath -ChildPath "build"

    $Params = @{
        SourcePath      = $SourcePath
        OutputDirectory = $OutputDirectory
        Version         = $Version
        PublicFilter    = Join-Path -Path 'Private','Public' -ChildPath "*.ps1"
        UnversionedOutputDirectory = $UnversionedOutputDirectory
    }

    Build-Module @Params

    #Replace & comment out NestedModules from nonBuilt module
    $ModulePathBuilt = if ($UnversionedOutputDirectory) { Join-Path -Path (Join-Path -Path $OutputDirectory -ChildPath $ModuleName) -ChildPath "$ModuleName.psd1" }
                        else { Join-Path -Path (Join-Path -Path (Join-Path -Path $OutputDirectory -ChildPath $ModuleName) -ChildPath $Version) -ChildPath "$ModuleName.psd1" }
    Update-Metadata -Path $ModulePathBuilt -PropertyName NestedModules -Value  @()
    # Written with a byte order mark so Windows PowerShell 5.1 reads any non ASCII characters correctly
    $ManifestText = [System.IO.File]::ReadAllText($ModulePathBuilt) -replace 'NestedModules = @\(\)', '# NestedModules = @()'
    [System.IO.File]::WriteAllText($ModulePathBuilt, $ManifestText, [System.Text.UTF8Encoding]::new($true))

    # The OpenAPI spec (docspitcg.json) the public functions are generated from is part of the built module
    $SpecFile = Join-Path -Path (Join-Path -Path $RootPath -ChildPath 'docs') -ChildPath 'apitcg.json'

    if (-not (Test-Path -Path $SpecFile -PathType Leaf)) { throw "The OpenAPI spec was not found at [ $SpecFile ], run build\Get-APITCGSpec.ps1" }

    Copy-Item -Path $SpecFile -Destination (Split-Path -Path $ModulePathBuilt -Parent) -Force
    Write-Verbose "Copied the OpenAPI spec [ apitcg.json ] to the built module"

}
catch {
    Write-Error $_
    exit 1
}

#EndRegion  [ Build Module ]

Write-Verbose ''
Write-Verbose "END - $(Get-Date -Format yyyy-MM-dd-HH:mm)"
Write-Verbose ''

$TimeToComplete = New-TimeSpan -Start $StartDate -End (Get-Date)
Write-Verbose 'Time to complete'
Write-Verbose ($TimeToComplete | Select-Object * -ExcludeProperty Ticks,Total*,Milli* | Out-String)
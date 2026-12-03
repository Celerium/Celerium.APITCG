<#
.NOTES
    Copyright 1990-2027 Celerium

    NAME: Publish-CeleriumModule.ps1
    Type: PowerShell

        AUTHOR:  David Schulte
        DATE:    2023-09-11
        EMAIL:   celerium@celerium.org
        Updated: 2026-12-03

    TODO:

.SYNOPSIS
    Publishes a built PowerShell module to the PowerShell Gallery & creates the matching GitHub release

.DESCRIPTION
    The Publish-CeleriumModule script publishes a built PowerShell module (build\<ModuleName>\<Version>)
    to the PowerShell Gallery & creates the GitHub release v<Version> of the same version. The two always
    go together: a version is never published without a release & a release is never created for a
    version that is not on the PowerShell Gallery

    Pre-flight checks (nothing is published when one fails)
        1. The built module manifest passes Test-ModuleManifest & has the requested version
        2. The built module can be zipped (the zip is attached to the GitHub release)
        3. The GitHub release can be created: the GitHub CLI (gh) is authenticated, or the GITHUB_TOKEN /
           GH_TOKEN environment variable can be used with the GitHub REST API. The repository comes from
           -Repository, GITHUB_REPOSITORY, or the git origin remote
        4. The version is not already on the PowerShell Gallery (otherwise see Resuming)

    Publishing
        1. Publish-Module publishes the built module (respects -WhatIf)
        2. The release v<Version> is created for the current commit (GITHUB_SHA or HEAD) with generated
           release notes & the zipped module (Celerium.APITCG-<Version>.zip) attached

    Resuming a failed run
        When the version is already on the PowerShell Gallery but the release (or its zip) is missing,
        only the release is created. This happens automatically, or explicitly with -ReleaseOnly. When
        a release already exists for the tag (such as one that was created in the GitHub UI) the zip is
        attached to it instead of creating a new release

    -SkipGitHubRelease publishes to the PowerShell Gallery only & skips every GitHub check, it should
    only be used for local or emergency publishing

    The PowerShell Gallery API key is read from -NuGetApiKey or the PSGALLERY_API_KEY environment
    variable. The GitHub token is only read from the environment & is never written to the output

.PARAMETER ModuleName
    The name of the module to publish

    Default value: Celerium.APITCG

.PARAMETER Version
    The build version to publish

.PARAMETER NuGetApiKey
    The PowerShell Gallery API key with permissions to publish modules

    Default value: the PSGALLERY_API_KEY environment variable

.PARAMETER Repository
    The PowerShell repository to publish to

    Default value: PSGallery

.PARAMETER GitHubRepository
    The GitHub repository (owner/name) the release is created in

    Default value: the GITHUB_REPOSITORY environment variable, then the git origin remote

.PARAMETER SkipGitHubRelease
    Publishes to the PowerShell Gallery only, no GitHub release is created

.PARAMETER ReleaseOnly
    Does not publish, only creates the GitHub release of a version that is already on the PowerShell Gallery

.EXAMPLE
    .\Publish-CeleriumModule.ps1 -Version 1.0.0 -NuGetApiKey 12345 -WhatIf -Verbose

    Shows what would happen: the pre-flight checks run, nothing is published & no release is created

.EXAMPLE
    .\Publish-CeleriumModule.ps1 -Version 1.0.0

    Publishes the module to the PowerShell Gallery (API key from PSGALLERY_API_KEY) & creates
    the GitHub release v1.0.0 with the zipped module attached

.EXAMPLE
    .\Publish-CeleriumModule.ps1 -Version 1.0.0 -ReleaseOnly

    Creates the GitHub release of a version that was already published to the PowerShell Gallery

.INPUTS
    N/A

.OUTPUTS
    PSCustomObject

.LINK
    https://celerium.org

#>

#Requires -Version 5.1

[CmdletBinding(SupportsShouldProcess)]
param (
    [Parameter(Mandatory=$false)]
    [ValidateNotNullOrEmpty()]
    [string]$ModuleName = 'Celerium.APITCG',

    [Parameter(Mandatory=$true)]
    [ValidateNotNullOrEmpty()]
    [string]$Version,

    [Parameter(Mandatory=$false)]
    [string]$NuGetApiKey = $env:PSGALLERY_API_KEY,

    [Parameter(Mandatory=$false)]
    [ValidateNotNullOrEmpty()]
    [string]$Repository = 'PSGallery',

    [Parameter(Mandatory=$false)]
    [ValidatePattern('^[\w.-]+/[\w.-]+$')]
    [string]$GitHubRepository,

    [Parameter(Mandatory=$false)]
    [switch]$SkipGitHubRelease,

    [Parameter(Mandatory=$false)]
    [switch]$ReleaseOnly
)

if ($PSEdition -eq 'Desktop') {
    [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
}

if ($ReleaseOnly -and $SkipGitHubRelease) { throw '-ReleaseOnly can not be combined with -SkipGitHubRelease' }

$RootPath = Split-Path -Path $PSScriptRoot -Parent

$ModulePath = Join-Path -Path (Join-Path -Path (Join-Path -Path $RootPath -ChildPath 'build') -ChildPath $ModuleName) -ChildPath $Version
$ModulePsd1 = Join-Path -Path $ModulePath -ChildPath "$ModuleName.psd1"

# GITHUB_API_URL is set by GitHub Actions (it differs for GitHub Enterprise)
$ApiBase    = if ($env:GITHUB_API_URL) { $env:GITHUB_API_URL.TrimEnd('/') } else { 'https://api.github.com' }

$ExplicitRepository = $GitHubRepository

#Region     [ Helper Functions ]

function Invoke-NativeCommand {
    # Runs an executable & returns the exit code & the combined output without throwing on stderr output (Windows PowerShell 5.1 turns stderr into errors)
    param ([string]$Command, [string[]]$Arguments)

    $SavedPreference = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try {
        $Output = & $Command @Arguments 2>&1 | ForEach-Object { "$_" }
        return [PSCustomObject]@{ ExitCode = $LASTEXITCODE; Output = (@($Output) -join "`n").Trim() }
    }
    finally { $ErrorActionPreference = $SavedPreference }
}

function Get-GitHubRepositoryName {
    if ($ExplicitRepository) { return $ExplicitRepository }
    if ($env:GITHUB_REPOSITORY -match '^[\w.-]+/[\w.-]+$') { return $env:GITHUB_REPOSITORY }

    if (Get-Command -Name git -CommandType Application -ErrorAction SilentlyContinue) {
        $Remote = Invoke-NativeCommand -Command 'git' -Arguments '-C', $RootPath, 'remote', 'get-url', 'origin'
        if ($Remote.ExitCode -eq 0 -and $Remote.Output -match 'github\.com[:/](?<Owner>[\w.-]+)/(?<Name>[\w.-]+?)(\.git)?/?$') {
            return "$($Matches.Owner)/$($Matches.Name)"
        }
    }
    return $null
}

function Get-GitHubTargetCommit {
    if ($env:GITHUB_SHA -match '^[0-9a-fA-F]{40}$') { return $env:GITHUB_SHA }

    if (Get-Command -Name git -CommandType Application -ErrorAction SilentlyContinue) {
        $Head = Invoke-NativeCommand -Command 'git' -Arguments '-C', $RootPath, 'rev-parse', 'HEAD'
        if ($Head.ExitCode -eq 0 -and $Head.Output -match '^[0-9a-fA-F]{40}$') { return $Head.Output }
    }
    return $null
}

function Invoke-GitHubRestApi {
    # GitHub REST API call with the token from the environment, used when the GitHub CLI is not available
    param (
        [string]$Method = 'GET',
        [string]$Uri,
        $Body,
        [string]$InFile,
        [string]$ContentType
    )

    $Token = if ($env:GH_TOKEN) { $env:GH_TOKEN } else { $env:GITHUB_TOKEN }

    $Request = @{
        Method      = $Method
        Uri         = $Uri
        ErrorAction = 'Stop'
        Headers     = @{
            Authorization           = "Bearer $Token"
            Accept                  = 'application/vnd.github+json'
            'X-GitHub-Api-Version'  = '2022-11-28'
            'User-Agent'            = 'Celerium-Publish'
        }
    }
    if ($null -ne $Body)    { $Request.Body = ($Body | ConvertTo-Json -Depth 5); $Request.ContentType = 'application/json' }
    if ($InFile)            { $Request.InFile = $InFile; $Request.ContentType = $ContentType }

    return (Invoke-RestMethod @Request)
}

function Get-StatusCodeFromError {
    param ($ErrorRecord)
    try { return [int]$ErrorRecord.Exception.Response.StatusCode } catch { return 0 }
}

function Get-GitHubReleaseState {
    # Returns $null when the release of the tag does not exist, otherwise the id & the names of the attached files
    param ([string]$Mechanism, [string]$Name)

    if ($Mechanism -eq 'gh') {

        $Result = Invoke-NativeCommand -Command 'gh' -Arguments 'api', "repos/$Name/releases/tags/$Tag"
        if ($Result.ExitCode -ne 0) {
            if ($Result.Output -match 'HTTP 404|Not Found') { return $null }
            throw "Unable to look up the GitHub release [ $Tag ] in [ $Name ] with the GitHub CLI - $($Result.Output)"
        }
        $Release = $Result.Output | ConvertFrom-Json

    }
    else {

        try { $Release = Invoke-GitHubRestApi -Uri "$ApiBase/repos/$Name/releases/tags/$Tag" }
        catch {
            if ((Get-StatusCodeFromError -ErrorRecord $_) -eq 404) { return $null }
            throw "Unable to look up the GitHub release [ $Tag ] in [ $Name ] - $($_.Exception.Message)"
        }

    }

    return [PSCustomObject]@{ Id = $Release.id; Url = $Release.html_url; UploadUrl = $Release.upload_url; Assets = @($Release.assets | ForEach-Object { [PSCustomObject]@{ Id = $_.id; Name = $_.name } }) }
}

function Compress-ModuleFolder {
    # Zips the built module with forward slashes in the entry names (Compress-Archive on Windows PowerShell 5.1 uses backslashes)
    param ([string]$SourceFolder, [string]$Destination)

    Add-Type -AssemblyName System.IO.Compression
    Add-Type -AssemblyName System.IO.Compression.FileSystem

    if (Test-Path -Path $Destination) { Remove-Item -Path $Destination -Force -WhatIf:$false }

    $Root       = (Resolve-Path -Path $SourceFolder).ProviderPath.TrimEnd('\', '/')
    $Archive    = [System.IO.Compression.ZipFile]::Open($Destination, [System.IO.Compression.ZipArchiveMode]::Create)
    try {
        foreach ($File in Get-ChildItem -Path $Root -Recurse -File -Force) {
            $EntryName = $File.FullName.Substring($Root.Length + 1).Replace('\', '/')
            [void][System.IO.Compression.ZipFileExtensions]::CreateEntryFromFile($Archive, $File.FullName, $EntryName, [System.IO.Compression.CompressionLevel]::Optimal)
        }
    }
    finally { $Archive.Dispose() }
}

#EndRegion  [ Helper Functions ]

$TempFolder = Join-Path -Path ([System.IO.Path]::GetTempPath()) -ChildPath "$ModuleName-publish-$([guid]::NewGuid().ToString('N'))"

try {

    #Region     [ Pre-flight ]

    Write-Verbose " - (1/4) - $(Get-Date -Format MM-dd-HH:mm) - Pre-flight checks"

    # 1. The built module
    if (-not (Test-Path -Path $ModulePsd1 -PathType Leaf)) { throw "The built module was not found at [ $ModulePsd1 ], run build\Invoke-ModuleBuild.ps1 -Version $Version" }

    try { $Manifest = Test-ModuleManifest -Path $ModulePsd1 -ErrorAction Stop -WarningAction SilentlyContinue }
    catch { throw "The [ $ModuleName ] module failed Test-ModuleManifest - $($_.Exception.Message)" }

    if ($Manifest.Version -ne [version]$Version) { throw "The built manifest version [ $($Manifest.Version) ] does not match the requested version [ $Version ]" }

    $Prerelease     = [string]$Manifest.PrivateData.PSData.Prerelease
    $GalleryVersion = if ($Prerelease) { "$Version-$Prerelease" } else { $Version }

    # The tag & the zip include the prerelease label, v1.2.0 or v1.2.0-beta1
    $Tag        = "v$GalleryVersion"
    $AssetName  = "$ModuleName-$GalleryVersion.zip"

    # 2. The zip that is attached to the release
    $ArchivePath = Join-Path -Path $TempFolder -ChildPath $AssetName
    if (-not $SkipGitHubRelease) {
        [void][System.IO.Directory]::CreateDirectory($TempFolder)
        Compress-ModuleFolder -SourceFolder $ModulePath -Destination $ArchivePath
        Write-Verbose "Created the release archive [ $AssetName ] ($([math]::Round((Get-Item -Path $ArchivePath).Length / 1KB)) KB)"
    }

    # 3. The PowerShell Gallery state of this version
    $FindParams = @{ Name = $ModuleName; RequiredVersion = $Manifest.Version.ToString(); Repository = $Repository; ErrorAction = 'Stop' }
    if ($Prerelease) { $FindParams.RequiredVersion = $GalleryVersion; $FindParams.AllowPrerelease = $true }

    $OnGallery = $false
    try { $null = Find-Module @FindParams -WarningAction SilentlyContinue; $OnGallery = $true }
    catch {
        if ($_.FullyQualifiedErrorId -notlike 'NoMatchFound*' -and $_.Exception.Message -notmatch 'No match was found') {
            throw "Unable to check if [ $ModuleName $GalleryVersion ] is already on [ $Repository ] - $($_.Exception.Message)"
        }
    }

    # 4. The GitHub release mechanism
    $Mechanism      = $null
    $GitHubName     = $null
    $ReleaseState   = $null

    if (-not $SkipGitHubRelease) {

        $GitHubName = Get-GitHubRepositoryName
        if (-not $GitHubName) { throw 'The GitHub repository could not be determined, use -GitHubRepository owner/name, set GITHUB_REPOSITORY, or add a GitHub origin remote (use -SkipGitHubRelease to publish without a release)' }

        if (Get-Command -Name gh -CommandType Application -ErrorAction SilentlyContinue) {
            $Auth = Invoke-NativeCommand -Command 'gh' -Arguments 'auth', 'status'
            if ($Auth.ExitCode -eq 0) { $Mechanism = 'gh' }
            else { Write-Verbose 'The GitHub CLI is installed but not authenticated' }
        }

        if (-not $Mechanism -and ($env:GH_TOKEN -or $env:GITHUB_TOKEN)) { $Mechanism = 'rest' }

        if (-not $Mechanism) { throw 'A GitHub release can not be created: authenticate the GitHub CLI (gh auth login) or set the GITHUB_TOKEN / GH_TOKEN environment variable (use -SkipGitHubRelease to publish without a release)' }

        # Confirms that the repository can be reached with the credentials
        if ($Mechanism -eq 'gh') {
            $Check = Invoke-NativeCommand -Command 'gh' -Arguments 'api', "repos/$GitHubName", '--jq', '.full_name'
            if ($Check.ExitCode -ne 0) { throw "The GitHub repository [ $GitHubName ] can not be reached with the GitHub CLI - $($Check.Output)" }
        }
        else {
            try { $null = Invoke-GitHubRestApi -Uri "$ApiBase/repos/$GitHubName" }
            catch { throw "The GitHub repository [ $GitHubName ] can not be reached with the GitHub token - $($_.Exception.Message)" }
        }

        $ReleaseState = Get-GitHubReleaseState -Mechanism $Mechanism -Name $GitHubName

    }

    $ReleaseComplete = $ReleaseState -and ($ReleaseState.Assets.Name -contains $AssetName)

    # What needs to happen
    if ($ReleaseOnly -and -not $OnGallery) {
        throw "-ReleaseOnly can only be used for a version that is on [ $Repository ], [ $ModuleName $GalleryVersion ] was not found"
    }

    $DoPublish = (-not $ReleaseOnly) -and (-not $OnGallery)

    if ($OnGallery -and $SkipGitHubRelease)  { throw "[ $ModuleName $GalleryVersion ] is already on [ $Repository ], nothing to do" }
    if ($OnGallery -and $ReleaseComplete)    { throw "[ $ModuleName $GalleryVersion ] is already on [ $Repository ] & the GitHub release [ $Tag ] already has [ $AssetName ], nothing to do. Increase the module version to publish a new version" }

    if ($OnGallery) { Write-Warning "[ $ModuleName $GalleryVersion ] is already on [ $Repository ], only the GitHub release [ $Tag ] is created" }

    if ($DoPublish -and -not $NuGetApiKey) {
        if ($WhatIfPreference) { Write-Warning 'No PowerShell Gallery API key was provided (-NuGetApiKey or PSGALLERY_API_KEY), it is required to publish' }
        else { throw 'No PowerShell Gallery API key was provided, use -NuGetApiKey or the PSGALLERY_API_KEY environment variable' }
    }

    #EndRegion  [ Pre-flight ]

    #Region     [ Publish ]

    Write-Verbose " - (2/4) - $(Get-Date -Format MM-dd-HH:mm) - Publishing to [ $Repository ]"

    $Published = $false
    if ($DoPublish) {

        if ($PSCmdlet.ShouldProcess("$ModuleName $GalleryVersion", "Publish to the PowerShell repository [ $Repository ]")) {
            # -Force & -Confirm:$false so that nothing prompts in CI (such as the NuGet client download)
            Publish-Module -Path $ModulePath -NuGetApiKey $NuGetApiKey -Repository $Repository -Force -Confirm:$false -ErrorAction Stop
            $Published = $true
            Write-Verbose "Published [ $ModuleName $GalleryVersion ] to [ $Repository ]"
        }

    }

    #EndRegion  [ Publish ]

    #Region     [ GitHub Release ]

    Write-Verbose " - (3/4) - $(Get-Date -Format MM-dd-HH:mm) - GitHub release"

    $ReleaseUrl     = $null
    $ReleaseAction  = 'None'

    if (-not $SkipGitHubRelease) {

        $Target = Get-GitHubTargetCommit

        if ($ReleaseState) {

            # The release exists (such as created in the GitHub UI), the module zip is attached to it
            $ReleaseAction = 'Upload'
            if ($PSCmdlet.ShouldProcess("$GitHubName $Tag", "Attach [ $AssetName ] to the existing GitHub release")) {

                if ($Mechanism -eq 'gh') {
                    $Result = Invoke-NativeCommand -Command 'gh' -Arguments 'release', 'upload', $Tag, $ArchivePath, '--clobber', '--repo', $GitHubName
                    if ($Result.ExitCode -ne 0) { throw "Unable to attach [ $AssetName ] to the release [ $Tag ] - $($Result.Output)" }
                }
                else {
                    # An asset with the same name is replaced
                    foreach ($Asset in @($ReleaseState.Assets | Where-Object { $_.Name -eq $AssetName })) {
                        Invoke-GitHubRestApi -Method DELETE -Uri "$ApiBase/repos/$GitHubName/releases/assets/$($Asset.Id)" | Out-Null
                    }
                    $UploadUri = ($ReleaseState.UploadUrl -replace '\{.*$', '') + "?name=$([uri]::EscapeDataString($AssetName))"
                    Invoke-GitHubRestApi -Method POST -Uri $UploadUri -InFile $ArchivePath -ContentType 'application/zip' | Out-Null
                }

                $ReleaseUrl = $ReleaseState.Url
            }

        }
        else {

            $ReleaseAction = 'Create'
            if ($PSCmdlet.ShouldProcess("$GitHubName $Tag", "Create the GitHub release (target [ $Target ]) with [ $AssetName ] attached")) {

                if ($Mechanism -eq 'gh') {
                    $Arguments = @('release', 'create', $Tag, $ArchivePath, '--repo', $GitHubName, '--title', $Tag, '--generate-notes')
                    if ($Target)        { $Arguments += '--target', $Target }
                    if ($Prerelease)    { $Arguments += '--prerelease' }

                    $Result = Invoke-NativeCommand -Command 'gh' -Arguments $Arguments
                    if ($Result.ExitCode -ne 0) { throw "Unable to create the GitHub release [ $Tag ] - $($Result.Output)" }
                    $ReleaseUrl = ($Result.Output -split "`n" | Where-Object { $_ -match '^https://' } | Select-Object -Last 1)
                }
                else {
                    $Body = @{ tag_name = $Tag; name = $Tag; generate_release_notes = $true; prerelease = [bool]$Prerelease; draft = $false }
                    if ($Target) { $Body.target_commitish = $Target }

                    $Release = Invoke-GitHubRestApi -Method POST -Uri "$ApiBase/repos/$GitHubName/releases" -Body $Body
                    $UploadUri = ($Release.upload_url -replace '\{.*$', '') + "?name=$([uri]::EscapeDataString($AssetName))"
                    Invoke-GitHubRestApi -Method POST -Uri $UploadUri -InFile $ArchivePath -ContentType 'application/zip' | Out-Null
                    $ReleaseUrl = $Release.html_url
                }

            }

        }

        if ($ReleaseUrl) { Write-Verbose "GitHub release [ $Tag ]: $ReleaseUrl" }

    }

    #EndRegion  [ GitHub Release ]

    Write-Verbose " - (4/4) - $(Get-Date -Format MM-dd-HH:mm) - Done"

    [PSCustomObject]@{
        ModuleName      = $ModuleName
        Version         = $GalleryVersion
        Repository      = $Repository
        Published       = $Published
        ReleaseTag      = if ($SkipGitHubRelease) { $null } else { $Tag }
        ReleaseAction   = $ReleaseAction
        ReleaseUrl      = $ReleaseUrl
        WhatIf          = [bool]$WhatIfPreference
    }

}
catch {
    Write-Error $_
    exit 1
}
finally {
    if (Test-Path -Path $TempFolder) { Remove-Item -Path $TempFolder -Recurse -Force -WhatIf:$false -ErrorAction SilentlyContinue }
}


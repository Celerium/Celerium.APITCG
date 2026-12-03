<#
.NOTES
    Copyright 1990-2027 Celerium

    NAME: Save-APITCGCardImage.ps1
    Type: PowerShell

        AUTHOR:  David Schulte
        DATE:    2026-12-03
        EMAIL:   celerium@Celerium.org

.SYNOPSIS
    Downloads the card images of one or more games (or sets) from the APITCG API

.DESCRIPTION
    The Save-APITCGCardImage script reads the products of the API with Get-APITCGProduct -AllResults
    (a cursor sorted by _id, up to 100 products per request) & downloads their images to a folder
    structure, then writes a manifest.csv with the result of every image

    Because every page of products is an API request that counts against the monthly quota of the
    API key (the Free plan has 1,000 requests per month), the script first makes one small request
    per game (Get-APITCGProduct -Limit 1 -Raw) to read the total number of products, estimates the
    number of API requests (total / 100, rounded up) & asks for confirmation before anything is
    downloaded. Use -WhatIf to only see the estimate, or -Confirm:$false to skip the question

    Images are downloaded from the image hosts of the API (mostly the TCGplayer CDN). The API key is
    NEVER sent to an image host. Products that have no photo point to a silhouette (an svg served by
    the API itself), silhouettes are skipped unless -IncludeSilhouette is used

    Files that already exist are skipped (so the script can be run again to continue), use -Force to
    download them again. Images are first saved with a .part extension & renamed when complete.
    Failed downloads are retried. The folder & file names are sanitized

    Folder layout:
        <OutputPath>\<tcg>\<set _id or 'no-set'>\<_id>_<code>_<name>[_<n>][_<size>].<ext>

        _<n> is added to the second & next images of a product, _<size> is added when -Size All is used
        manifest.csv is saved in <OutputPath>, results of earlier runs for other games are kept

    On PowerShell 7+ the images are downloaded in parallel (-ThrottleLimit), on Windows PowerShell
    5.1 (or with -ThrottleLimit 1) they are downloaded one after the other

    API requests used: 1 per game & set to estimate + about total / 100 per game & set to read the
    products (+ 1 to list the games when -Tcg & -Set are not used). Rate limits are handled by the module

    The API key can be defined with the -ApiKey parameter, the Add-APITCGAPIKey cmdlet, a saved
    configuration (Export-APITCGModuleSettings), or the APITCG_API_KEY environment variable

    The Celerium.APITCG module is imported from the repository when it is not installed

.PARAMETER Tcg
    The slug(s) of the game(s) to download, such as one-piece

    Default value: every game returned by Get-APITCGTcg (when -Set is not used)

.PARAMETER Set
    The set _id(s) to download, such as one-piece-pillars-of-strength (see Get-APITCGSet)

    Set IDs include the game, so -Tcg is not needed. When both are used every combination is requested

.PARAMETER Type
    The product type to download

    Allowed values: 'card', 'sealed', 'accessory', 'other'

    Default value: card

.PARAMETER Size
    The image size to download, 'All' downloads small, medium, & large

    Allowed values: 'small', 'medium', 'large', 'All'

    Default value: large

.PARAMETER OutputPath
    The folder to save the images & manifest.csv to

    Default value: .\APITCG-CardImages

.PARAMETER IncludeSilhouette
    Also download silhouettes, the placeholder images of products that have no photo

.PARAMETER Force
    Download & replace files that already exist

.PARAMETER ThrottleLimit
    The number of images that are downloaded at the same time on PowerShell 7+, ignored on Windows PowerShell 5.1

    Default value: 4

.PARAMETER RetryCount
    The number of times a failed download is retried

    Default value: 3

.PARAMETER RetryDelaySeconds
    The seconds to wait before the first retry, doubled for each next retry

    Default value: 2

.PARAMETER ApiKey
    The APITCG API key as a SecureString

.EXAMPLE
    .\Save-APITCGCardImage.ps1 -Tcg 'one-piece' -WhatIf

    Shows the estimated number of products & API requests for One Piece without downloading anything

.EXAMPLE
    .\Save-APITCGCardImage.ps1 -Tcg 'one-piece' -Set 'one-piece-pillars-of-strength' -Size small -OutputPath C:\Images

    Downloads the small images of one set, after the estimate is confirmed

.EXAMPLE
    .\Save-APITCGCardImage.ps1 -Tcg 'lorcana', 'riftbound' -Size All -ThrottleLimit 8 -Confirm:$false -Verbose

    Downloads every image size of two games without asking for confirmation

.EXAMPLE
    .\Save-APITCGCardImage.ps1 -Tcg 'pokemon' -Type sealed -IncludeSilhouette -Force

    Downloads the sealed Pokemon products (including silhouettes) & replaces existing files

.INPUTS
    N/A

.OUTPUTS
    PSCustomObject

.LINK
    https://github.com/Celerium/Celerium.APITCG

#>

#Requires -Version 5.1

#Region     [ Parameters ]

    [CmdletBinding(SupportsShouldProcess = $true, ConfirmImpact = 'High')]
    param (
        [Parameter()]
        [ValidateNotNullOrEmpty()]
        [ValidatePattern('^[A-Za-z0-9][A-Za-z0-9_-]*$')]
        [string[]]$Tcg,

        [Parameter()]
        [ValidateNotNullOrEmpty()]
        [ValidatePattern('^[A-Za-z0-9][A-Za-z0-9_-]*$')]
        [string[]]$Set,

        [Parameter()]
        [ValidateSet('card', 'sealed', 'accessory', 'other')]
        [string]$Type = 'card',

        [Parameter()]
        [ValidateSet('small', 'medium', 'large', 'All')]
        [string]$Size = 'large',

        [Parameter()]
        [ValidateNotNullOrEmpty()]
        [string]$OutputPath = (Join-Path -Path (Get-Location).Path -ChildPath 'APITCG-CardImages'),

        [Parameter()]
        [switch]$IncludeSilhouette,

        [Parameter()]
        [switch]$Force,

        [Parameter()]
        [ValidateRange(1, 16)]
        [int]$ThrottleLimit = 4,

        [Parameter()]
        [ValidateRange(0, 10)]
        [int]$RetryCount = 3,

        [Parameter()]
        [ValidateRange(0, 60)]
        [double]$RetryDelaySeconds = 2,

        [Parameter()]
        [securestring]$ApiKey
    )

#EndRegion  [ Parameters ]

    Write-Verbose ''
    Write-Verbose "START - $(Get-Date -Format yyyy-MM-dd-HH:mm)"
    Write-Verbose ''
    Write-Verbose " - (0/4) - $(Get-Date -Format MM-dd-HH:mm) - Setting up prerequisites"

#Region     [ Prerequisites ]

    # Use the module that is already loaded, then an installed module, then the module of this repository
    if (-not (Get-Module -Name Celerium.APITCG)) {
        if (Get-Module -Name Celerium.APITCG -ListAvailable) {
            Import-Module -Name Celerium.APITCG -Verbose:$false
        }
        else {
            $RepoModule = Join-Path -Path (Join-Path -Path (Split-Path -Path $PSScriptRoot -Parent) -ChildPath 'Celerium.APITCG') -ChildPath 'Celerium.APITCG.psd1'
            Import-Module -Name $RepoModule -Verbose:$false
        }
    }

    if ($ApiKey) { Add-APITCGAPIKey -ApiKeySecureString $ApiKey }

    if (-not (Get-APITCGAPIKey -WarningAction SilentlyContinue)) {
        throw 'The APITCG API key is not set. Run Add-APITCGAPIKey, use -ApiKey, or set the APITCG_API_KEY environment variable'
    }

    # .NET uses its own current directory, so the path is resolved with the PowerShell location
    $OutputPath     = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($OutputPath)
    $ManifestPath   = Join-Path -Path $OutputPath -ChildPath 'manifest.csv'

    $ImageSizes     = if ($Size -eq 'All') { @('small', 'medium', 'large') } else { @($Size) }
    $UseParallel    = ($PSVersionTable.PSVersion.Major -ge 7) -and ($ThrottleLimit -gt 1)

#EndRegion  [ Prerequisites ]

#Region     [ Helper Code ]

    function ConvertTo-SafeName {
        # Makes text safe to use as a file or folder name on Windows, Linux, & macOS
        param (
            [string]$Text,
            [int]$MaxLength = 60,
            [string]$Fallback = 'unnamed'
        )

        $Safe = [string]$Text

        # Everything that is not a letter, number, dash, underscore, dot or space is replaced (this covers \ / : * ? " < > | & control characters)
        $Safe = $Safe -replace '[^\p{L}\p{N}\-_. ]', '_'
        $Safe = $Safe -replace '\s+', '_'
        $Safe = $Safe -replace '_{2,}', '_'
        $Safe = $Safe.Trim('_', '.', ' ', '-')

        if ($Safe.Length -gt $MaxLength) { $Safe = $Safe.Substring(0, $MaxLength).Trim('_', '.', ' ', '-') }
        if (-not $Safe) { return $Fallback }

        # Reserved device names on Windows
        if ($Safe -match '^(CON|PRN|AUX|NUL|COM\d|LPT\d)(\..*)?$') { $Safe = "_$Safe" }

        return $Safe
    }

    function Get-IdOrValue {
        # The tcg & set of a product are full documents with an _id, but could also be a plain id
        param ($Reference)

        if ($null -eq $Reference) { return $null }
        if ($Reference -is [string]) { return $Reference }
        return $Reference._id
    }

    # The download code is a script block, so it can be used on the current runspace & in parallel runspaces
    $DownloadScript = {
        param (
            [string]$Url,
            [string]$Path,
            [bool]$Force,
            [int]$RetryCount,
            [double]$RetryDelaySeconds
        )

        $ProgressPreference = 'SilentlyContinue'

        if ((Test-Path -LiteralPath $Path -PathType Leaf) -and -not $Force) {
            if ((Get-Item -LiteralPath $Path).Length -gt 0) { return [PSCustomObject]@{ Status = 'Exists'; Message = $null } }
        }

        $PartPath   = "$Path.part"
        $Message    = $null

        try {
            $Uri = [System.Uri]$Url
            if ($Uri.Scheme -ne 'https') { throw "Only https image urls are downloaded, not [ $($Uri.Scheme) ]" }

            $Folder = Split-Path -Path $Path -Parent
            if (-not (Test-Path -LiteralPath $Folder -PathType Container)) { $null = New-Item -Path $Folder -ItemType Directory -Force }
        }
        catch {
            return [PSCustomObject]@{ Status = 'Failed'; Message = $_.Exception.Message }
        }

        for ($Attempt = 0; $Attempt -le $RetryCount; $Attempt++) {

            if ($Attempt -gt 0) { Start-Sleep -Seconds ($RetryDelaySeconds * [math]::Pow(2, $Attempt - 1)) }

            try {
                # Image hosts are public, the x-api-key header is intentionally never sent
                $WebParams = @{
                    Uri         = $Url
                    OutFile     = $PartPath
                    UserAgent   = 'Celerium.APITCG-ExampleImageDownloader'
                    ErrorAction = 'Stop'
                }
                if ($PSVersionTable.PSEdition -eq 'Desktop') { $WebParams['UseBasicParsing'] = $true }

                Invoke-WebRequest @WebParams

                if (-not (Test-Path -LiteralPath $PartPath -PathType Leaf) -or (Get-Item -LiteralPath $PartPath).Length -eq 0) { throw 'The downloaded file is empty' }

                Move-Item -LiteralPath $PartPath -Destination $Path -Force
                return [PSCustomObject]@{ Status = 'Downloaded'; Message = $null }
            }
            catch {
                $Message = $_.Exception.Message
                Remove-Item -LiteralPath $PartPath -Force -ErrorAction SilentlyContinue

                # A missing or forbidden image will not appear by retrying
                $StatusCode = $null
                if ($_.Exception.PSObject.Properties['Response'] -and $_.Exception.Response) { try { $StatusCode = [int]$_.Exception.Response.StatusCode } catch { $StatusCode = $null } }
                if ($StatusCode -in 400, 401, 403, 404, 410) { break }
            }

        }

        return [PSCustomObject]@{ Status = 'Failed'; Message = $Message }
    }

    $DownloadScriptText = $DownloadScript.ToString()

#EndRegion  [ Helper Code ]

    Write-Verbose " - (1/4) - $(Get-Date -Format MM-dd-HH:mm) - Estimating the API requests"

#Region     [ Example Code ]

    # What to download: every combination of game & set, a set id already includes its game
    if ($Tcg)       { $TcgList = @($Tcg) }
    elseif ($Set)   { $TcgList = @($null) }
    else            { $TcgList = @(Get-APITCGTcg | ForEach-Object { $_._id }) }

    $SetList = @($null)
    if ($Set) { $SetList = @($Set) }

    $Queries = foreach ($TcgSlug in $TcgList) {
        foreach ($SetId in $SetList) {

            $Filter = @{ Type = $Type }
            if ($TcgSlug)   { $Filter['Tcg'] = $TcgSlug }
            if ($SetId)     { $Filter['Set'] = $SetId }

            [PSCustomObject]@{
                Tcg         = $TcgSlug
                Set         = $SetId
                Filter      = $Filter
                Products    = 0
                Requests    = 0
            }

        }
    }
    $Queries = @($Queries)

    foreach ($Query in $Queries) {

        $Filter = $Query.Filter
        $Label  = (@($Query.Tcg, $Query.Set) | Where-Object { $_ }) -join ' / '

        try {
            # One small request that only returns the total number of products
            $Estimate = Get-APITCGProduct @Filter -Limit 1 -Raw -ErrorAction Stop
        }
        catch {
            Write-Error "Failed to estimate [ $Label ]: $($_.Exception.Message)"
            continue
        }

        $Query.Products = if ($Estimate -and $null -ne $Estimate.total) { [long]$Estimate.total } else { [long]@($Estimate.data).Count }
        $Query.Requests = if ($Query.Products -gt 0) { [long][math]::Ceiling($Query.Products / 100) } else { 0 }

        Write-Information "[ $Label ] $($Query.Products) products, about $($Query.Requests) API requests" -InformationAction Continue
    }

    $QueriesToRun   = @($Queries | Where-Object { $_.Products -gt 0 })
    $TotalProducts  = [long](($QueriesToRun | Measure-Object -Property Products -Sum).Sum)
    $TotalRequests  = [long](($QueriesToRun | Measure-Object -Property Requests -Sum).Sum)

    if ($TotalRequests -ge 1000) {
        Write-Warning "About [ $TotalRequests ] API requests are needed, the Free plan of the API has 1,000 requests per month"
    }

    $Summary = [PSCustomObject]@{
        Queries         = $Queries.Count
        Products        = 0
        Images          = 0
        Downloaded      = 0
        Existing        = 0
        SkippedSilhouette = 0
        NoImage         = 0
        Failed          = 0
        EstimatedProducts   = $TotalProducts
        EstimatedRequests   = $TotalRequests
        OutputPath      = $OutputPath
        ManifestPath    = $ManifestPath
    }

    $Target = "$($QueriesToRun.Count) game/set query(ies) with about $TotalProducts products & $TotalRequests API requests"
    if (-not $QueriesToRun -or -not $PSCmdlet.ShouldProcess($Target, "Download $($ImageSizes -join ', ') images to [ $OutputPath ]")) {
        Write-Verbose " - (4/4) - $(Get-Date -Format MM-dd-HH:mm) - Nothing was downloaded"
        return $Summary
    }

    Write-Verbose " - (2/4) - $(Get-Date -Format MM-dd-HH:mm) - Downloading the images of [ $($QueriesToRun.Count) ] game/set query(ies)"

    $ForceFlag = [bool]$Force

    foreach ($Query in $QueriesToRun) {

        $Filter = $Query.Filter
        $Label  = (@($Query.Tcg, $Query.Set) | Where-Object { $_ }) -join ' / '

        try {
            # The products are read with a cursor (sorted by _id) 100 at a time
            $Products = @(Get-APITCGProduct @Filter -AllResults -ErrorAction Stop)
        }
        catch {
            Write-Error "Failed to get the products of [ $Label ]: $($_.Exception.Message)"

            # The monthly quota can't be retried, so there is no point in trying the next game
            if ($_.Exception.Message -match 'limit reached|quota|month') { break }
            continue
        }

        Write-Verbose "[ $Label ] got [ $($Products.Count) ] products"
        $Summary.Products += $Products.Count

        # Step 1 - Every image of every product becomes a task
        $Tasks = New-Object -TypeName System.Collections.Generic.List[object]

        foreach ($Product in $Products) {

            $ProductTcg = Get-IdOrValue -Reference $Product.tcg
            if (-not $ProductTcg) { $ProductTcg = $Query.Tcg }
            $ProductSet = Get-IdOrValue -Reference $Product.set

            $TcgFolder  = ConvertTo-SafeName -Text $ProductTcg -Fallback 'unknown-tcg'
            $SetFolder  = ConvertTo-SafeName -Text $ProductSet -MaxLength 100 -Fallback 'no-set'
            $BaseName   = (@([string]$Product._id, (ConvertTo-SafeName -Text $Product.code -MaxLength 40 -Fallback ''), (ConvertTo-SafeName -Text $Product.name -MaxLength 60 -Fallback '')) | Where-Object { $_ }) -join '_'
            if (-not $BaseName) { $BaseName = 'unnamed' }

            $Images = @($Product.images | Where-Object { $_ })
            $Added  = 0

            for ($ImageIndex = 0; $ImageIndex -lt $Images.Count; $ImageIndex++) {

                $SeenUrls = @{}

                foreach ($ImageSize in $ImageSizes) {

                    $Url = [string]$Images[$ImageIndex].$ImageSize
                    if (-not $Url -or $SeenUrls.ContainsKey($Url)) { continue }
                    $SeenUrls[$Url] = $true

                    $IsSilhouette = $false
                    $Extension    = '.jpg'

                    try {
                        $UrlPath        = ([System.Uri]$Url).AbsolutePath
                        $IsSilhouette   = $UrlPath -like '/api/silhouettes/*'
                        $UrlExtension   = [System.IO.Path]::GetExtension($UrlPath).ToLowerInvariant()
                        if ($UrlExtension -match '^\.[a-z0-9]{2,5}$') { $Extension = $UrlExtension }
                    }
                    catch { Write-Verbose "[ $Label ] product [ $($Product._id) ] has an invalid url [ $Url ]" }

                    $FileName = $BaseName
                    if ($ImageIndex -gt 0)          { $FileName += "_$($ImageIndex + 1)" }
                    if ($Size -eq 'All')            { $FileName += "_$ImageSize" }
                    $FileName += $Extension

                    $Added++
                    $Tasks.Add([PSCustomObject]@{
                        ProductId   = $Product._id
                        Name        = $Product.name
                        Code        = $Product.code
                        Tcg         = $ProductTcg
                        Set         = $ProductSet
                        Url         = $Url
                        Path        = Join-Path -Path (Join-Path -Path (Join-Path -Path $OutputPath -ChildPath $TcgFolder) -ChildPath $SetFolder) -ChildPath $FileName
                        Status      = $(if ($IsSilhouette -and -not $IncludeSilhouette) { 'SkippedSilhouette' } else { 'Pending' })
                        Message     = $null
                    })

                }
            }

            if ($Added -eq 0) {
                $Tasks.Add([PSCustomObject]@{
                    ProductId   = $Product._id
                    Name        = $Product.name
                    Code        = $Product.code
                    Tcg         = $ProductTcg
                    Set         = $ProductSet
                    Url         = $null
                    Path        = $null
                    Status      = 'NoImage'
                    Message     = $null
                })
            }

        }

        # Step 2 - Download the pending images in chunks, so progress can be shown & parallel work stays bounded
        $Pending    = @($Tasks | Where-Object { $_.Status -eq 'Pending' })
        $ChunkSize  = 100

        for ($Start = 0; $Start -lt $Pending.Count; $Start += $ChunkSize) {

            $End    = [math]::Min($Start + $ChunkSize, $Pending.Count) - 1
            $Chunk  = @($Pending[$Start..$End])

            Write-Progress -Activity "Downloading images - $Label" -Status "$Start of $($Pending.Count)" -PercentComplete ([int](100 * $Start / $Pending.Count))

            if ($UseParallel) {
                $Done = $Chunk | ForEach-Object -ThrottleLimit $ThrottleLimit -Parallel {
                    $Download = [scriptblock]::Create($using:DownloadScriptText)
                    [PSCustomObject]@{
                        Task    = $_
                        Result  = & $Download -Url $_.Url -Path $_.Path -Force $using:ForceFlag -RetryCount $using:RetryCount -RetryDelaySeconds $using:RetryDelaySeconds
                    }
                }
            }
            else {
                $Done = foreach ($Task in $Chunk) {
                    [PSCustomObject]@{
                        Task    = $Task
                        Result  = & $DownloadScript -Url $Task.Url -Path $Task.Path -Force $ForceFlag -RetryCount $RetryCount -RetryDelaySeconds $RetryDelaySeconds
                    }
                }
            }

            foreach ($Item in @($Done)) {
                $Item.Task.Status   = $Item.Result.Status
                $Item.Task.Message  = $Item.Result.Message
            }

        }

        Write-Progress -Activity "Downloading images - $Label" -Completed

        # Step 3 - Count, report failures & save the manifest
        foreach ($Task in $Tasks) {
            switch ($Task.Status) {
                'Downloaded'        { $Summary.Downloaded++ }
                'Exists'            { $Summary.Existing++ }
                'SkippedSilhouette' { $Summary.SkippedSilhouette++ }
                'NoImage'           { $Summary.NoImage++ }
                'Failed'            { $Summary.Failed++; Write-Warning "Failed to download [ $($Task.Url) ]: $($Task.Message)" }
            }
            if ($Task.Url) { $Summary.Images++ }
        }

        $Rows = @($Tasks | Select-Object -Property ProductId, Name, Code, Tcg, Set, Url, Path, Status)

        if (-not (Test-Path -LiteralPath $OutputPath -PathType Container)) { $null = New-Item -Path $OutputPath -ItemType Directory -Force }

        # Rows of earlier runs are kept unless this run has the same product & image
        $Kept = @()
        if (Test-Path -LiteralPath $ManifestPath -PathType Leaf) {
            $NewKeys = @{}
            foreach ($Row in $Rows) { $NewKeys["$($Row.ProductId)|$($Row.Url)"] = $true }
            $Kept = @(Import-Csv -LiteralPath $ManifestPath | Where-Object { -not $NewKeys.ContainsKey("$($_.ProductId)|$($_.Url)") })
        }

        @($Kept) + $Rows | Select-Object -Property ProductId, Name, Code, Tcg, Set, Url, Path, Status | Export-Csv -LiteralPath $ManifestPath -NoTypeInformation -Encoding UTF8

        Write-Information "[ $Label ] downloaded $(@($Tasks | Where-Object Status -eq 'Downloaded').Count), existing $(@($Tasks | Where-Object Status -eq 'Exists').Count), failed $(@($Tasks | Where-Object Status -eq 'Failed').Count)" -InformationAction Continue

    }

#EndRegion  [ Example Code ]

    Write-Verbose " - (4/4) - $(Get-Date -Format MM-dd-HH:mm) - Done, downloaded [ $($Summary.Downloaded) ] images"

    $Summary

Write-Verbose ''
Write-Verbose "END - $(Get-Date -Format yyyy-MM-dd-HH:mm)"
Write-Verbose ''

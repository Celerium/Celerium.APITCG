function Add-APITCGBaseURI {
<#
    .SYNOPSIS
        Sets the base URI for the APITCG API connection

    .DESCRIPTION
        The Add-APITCGBaseURI cmdlet sets the base URI which is used
        to construct the full URI for all API calls

        APITCG has a single production host (https://api.apitcg.com) which is used when no
        base URI is defined. A different base URI is only needed for a proxy or a mock server

        Only the scheme and host of the URL are kept, the API paths (/api/products, etc.) are
        part of each function

    .PARAMETER BaseUri
        Sets the base URI for the APITCG API connection

        The URL must use https

        Default value: https://api.apitcg.com

    .EXAMPLE
        Add-APITCGBaseURI

        The base URI will use https://api.apitcg.com

    .EXAMPLE
        Add-APITCGBaseURI -BaseUri 'https://apitcg.gateway.example.org'

        The base URI will use https://apitcg.gateway.example.org

    .EXAMPLE
        'https://apitcg.gateway.example.org' | Add-APITCGBaseURI

        The base URI is passed in from the pipeline and will use https://apitcg.gateway.example.org

    .NOTES
        N/A

    .LINK
        https://celerium.github.io/Celerium.APITCG/site/Internal/Add-APITCGBaseURI.html
#>

    [CmdletBinding()]
    [Alias('Set-APITCGBaseURI')]
    Param (
        [Parameter(Mandatory = $false, ValueFromPipeline = $true, Position = 0)]
        [ValidateNotNullOrEmpty()]
        [string]$BaseUri = 'https://api.apitcg.com'
    )

    begin {}

    process {

        $ParsedUri = $null
        if (-not [System.Uri]::TryCreate($BaseUri.Trim(), [System.UriKind]::Absolute, [ref]$ParsedUri) -or $ParsedUri.Scheme -ne 'https') {
            throw "The base URI [ $BaseUri ] is not valid, it must be an absolute https url such as https://api.apitcg.com"
        }

        $NormalizedUri = $ParsedUri.GetLeftPart([System.UriPartial]::Authority)

        Write-Verbose "Using URI: [ $NormalizedUri ]"
        Set-Variable -Name 'APITCGModuleBaseUri' -Value $NormalizedUri -Option ReadOnly -Scope Global -Force

    }

    end {}

}

function Get-APITCGBaseURI {
<#
    .SYNOPSIS
        Shows the APITCG base URI

    .DESCRIPTION
        The Get-APITCGBaseURI cmdlet shows the APITCG base URI from
        the global variable

    .EXAMPLE
        Get-APITCGBaseURI

        Shows the APITCG base URI value defined in the global variable

    .NOTES
        N/A

    .LINK
        https://celerium.github.io/Celerium.APITCG/site/Internal/Get-APITCGBaseURI.html
#>

    [CmdletBinding(DefaultParameterSetName = 'Index')]
    Param ()

    begin {}

    process {

        if ([bool]$APITCGModuleBaseUri) { $APITCGModuleBaseUri }
        else { Write-Warning "The APITCG base URI is not set. Run Add-APITCGBaseURI to set the base URI." }

    }

    end {}

}

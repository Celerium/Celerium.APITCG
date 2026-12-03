function Remove-APITCGAPIKey {
<#
    .SYNOPSIS
        Removes the API key from the global variables

    .DESCRIPTION
        The Remove-APITCGAPIKey cmdlet removes the API key from the global variables

    .EXAMPLE
        Remove-APITCGAPIKey

        Removes the API key from the global variables

    .NOTES
        N/A

    .LINK
        https://celerium.github.io/Celerium.APITCG/site/Internal/Remove-APITCGAPIKey.html
#>

    [CmdletBinding(DefaultParameterSetName = 'Destroy', SupportsShouldProcess, ConfirmImpact = 'None')]
    Param ()

    begin {}

    process {

        if ([bool]$APITCGModuleApiKey) {
            if ($PSCmdlet.ShouldProcess('APITCGModuleApiKey')) {
                Remove-Variable -Name 'APITCGModuleApiKey' -Scope Global -Force -ErrorAction SilentlyContinue
            }
        }
        else { Write-Warning "The APITCG API key is not set. Nothing to remove" }

    }

    end {}

}

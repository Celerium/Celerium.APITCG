function Remove-APITCGBaseURI {
<#
    .SYNOPSIS
        Removes the APITCG base URI global variable

    .DESCRIPTION
        The Remove-APITCGBaseURI cmdlet removes the APITCG base URI
        from the global variables

    .EXAMPLE
        Remove-APITCGBaseURI

        Removes the APITCG base URI value from the global variable

    .NOTES
        N/A

    .LINK
        https://celerium.github.io/Celerium.APITCG/site/Internal/Remove-APITCGBaseURI.html
#>

    [CmdletBinding(DefaultParameterSetName = 'Destroy', SupportsShouldProcess, ConfirmImpact = 'None')]
    Param ()

    begin {}

    process {

        switch ([bool]$APITCGModuleBaseUri) {

            $true   {
                if ($PSCmdlet.ShouldProcess('APITCGModuleBaseUri')) {
                    Remove-Variable -Name 'APITCGModuleBaseUri' -Scope Global -Force
                }
            }
            $false  { Write-Warning "The APITCG base URI variable is not set. Nothing to remove" }

        }

    }

    end {}

}

function Get-APITCGAPIKey {
<#
    .SYNOPSIS
        Gets the APITCG API key

    .DESCRIPTION
        The Get-APITCGAPIKey cmdlet gets the APITCG API key from the global variable

        By default the API key is returned as a SecureString

    .PARAMETER AsPlainText
        Decrypt and return the API key as plain text

    .EXAMPLE
        Get-APITCGAPIKey

        Gets the API key and returns it as a SecureString

    .EXAMPLE
        Get-APITCGAPIKey -AsPlainText

        Gets the API key and returns it as plain text

    .NOTES
        N/A

    .LINK
        https://celerium.github.io/Celerium.APITCG/site/Internal/Get-APITCGAPIKey.html
#>

    [CmdletBinding(DefaultParameterSetName = 'Index')]
    Param (
        [Parameter(Mandatory = $false)]
        [switch]$AsPlainText
    )

    begin {}

    process {

        $BSTR = [System.IntPtr]::Zero

        try {

            if ($APITCGModuleApiKey) {

                if ($AsPlainText) {
                    $BSTR = [System.Runtime.InteropServices.Marshal]::SecureStringToBSTR($APITCGModuleApiKey)
                    [System.Runtime.InteropServices.Marshal]::PtrToStringBSTR($BSTR)
                }
                else { $APITCGModuleApiKey }

            }
            else { Write-Warning "The APITCG API key is not set. Run Add-APITCGAPIKey to set the API key" }

        }
        catch {
            Write-Error $_
        }
        finally {
            if ($BSTR -ne [System.IntPtr]::Zero) { [System.Runtime.InteropServices.Marshal]::ZeroFreeBSTR($BSTR) }
        }

    }

    end {}

}

function Remove-APITCGModuleSettings {
<#
    .SYNOPSIS
        Removes the stored APITCG configuration folder

    .DESCRIPTION
        The Remove-APITCGModuleSettings cmdlet removes the APITCG folder and its files
        This cmdlet also has the option to remove sensitive APITCG variables as well

        By default configuration files are stored in the following location and will be removed:
            $env:USERPROFILE\Celerium.APITCG

    .PARAMETER APITCGConfigPath
        Define the location of the APITCG configuration folder

        By default the configuration folder is located at:
            $env:USERPROFILE\Celerium.APITCG

    .PARAMETER AndVariables
        Define if sensitive APITCG variables should be removed as well

        By default the variables are not removed

    .EXAMPLE
        Remove-APITCGModuleSettings

        Checks to see if the default configuration folder exists and removes it if it does

        The default location of the APITCG configuration folder is:
            $env:USERPROFILE\Celerium.APITCG

    .EXAMPLE
        Remove-APITCGModuleSettings -APITCGConfigPath C:\Celerium.APITCG -AndVariables

        Checks to see if the defined configuration folder exists and removes it if it does
        If sensitive APITCG variables exist then they are removed as well

        The location of the APITCG configuration folder in this example is:
            C:\Celerium.APITCG

    .NOTES
        N/A

    .LINK
        https://celerium.github.io/Celerium.APITCG/site/Internal/Remove-APITCGModuleSettings.html
#>

    [CmdletBinding(DefaultParameterSetName = 'Destroy',SupportsShouldProcess, ConfirmImpact = 'None')]
    Param (
        [Parameter()]
        [Alias('APITCGConfPath')]
        [string]$APITCGConfigPath = $(Join-Path -Path $home -ChildPath $(if ($IsWindows -or $PSEdition -eq 'Desktop') {"Celerium.APITCG"}else{".Celerium.APITCG"}) ),

        [Parameter()]
        [switch]$AndVariables
    )

    begin {}

    process {

        if(Test-Path $APITCGConfigPath)  {

            if ($PSCmdlet.ShouldProcess($APITCGConfigPath, 'Remove the Celerium.APITCG configuration folder')) {

                try {
                    Remove-Item -Path $APITCGConfigPath -Recurse -Force -ErrorAction Stop
                }
                catch {
                    Write-Error "The Celerium.APITCG configuration folder could not be removed from [ $APITCGConfigPath ]: $($_.Exception.Message)"
                    return
                }

                if ($AndVariables) {
                    Remove-APITCGAPIKey
                    Remove-APITCGBaseURI
                }

                if (!(Test-Path $APITCGConfigPath)) {
                    Write-Output "The Celerium.APITCG configuration folder has been removed successfully from [ $APITCGConfigPath ]"
                }
                else {
                    Write-Error "The Celerium.APITCG configuration folder could not be removed from [ $APITCGConfigPath ]"
                }

            }

        }
        else {
            Write-Warning "No configuration folder found at [ $APITCGConfigPath ]"
        }

    }

    end {}

}
<h1 align="center">
  <br>
  <a href="http://Celerium.org"><img src="https://raw.githubusercontent.com/Celerium/Celerium.APITCG/refs/heads/main/.github/images/PoSHGallery_Celerium.APITCG.png" alt="_CeleriumDemo" width="200"></a>
  <br>
  Celerium.APITCG_Examples
  <br>
</h1>

---

## Examples

- :book: Project documentation can be found on [Github Pages](https://celerium.github.io/Celerium.APITCG/)
- :book: The APITCG REST API documentation can be found at [docs.apitcg.com](https://docs.apitcg.com/)

Every example in this folder only uses read-only (GET) requests, needs version 1.0.0 or later of the module, & works on Windows PowerShell 5.1 and PowerShell 7+. When the module is not installed the examples import it from this repository.

|Script                                                                          |Description                                                                          |
|--------------------------------------------------------------------------------|-------------------------------------------------------------------------------------|
|[Invoke-ExampleAPITCGTcg.ps1](Invoke-ExampleAPITCGTcg.ps1)                      |Checks the API status (`Get-APITCGHealth`), lists the games & their sets             |
|[Invoke-ExampleAPITCGProduct.ps1](Invoke-ExampleAPITCGProduct.ps1)              |Searches products by name or code, the released Naruto cards, sealed products & their descriptions, or syncs the products that changed since a date (`-UpdatedSince` with `-AllResults`) |
|[Invoke-ExampleAPITCGPriceHistory.ps1](Invoke-ExampleAPITCGPriceHistory.ps1)    |Finds a product, returns its daily prices (`Get-APITCGHistoryPrice`) & saves them to a CSV file |
|[Save-APITCGCardImage.ps1](Save-APITCGCardImage.ps1)                            |Downloads the card images of one or more games or sets                               |

## API key & requests

Every example except the health check needs an API key. The key can come from the `-ApiKey` parameter (a `SecureString`), `Add-APITCGAPIKey`, a saved configuration (`Export-APITCGModuleSettings`), or the `APITCG_API_KEY` environment variable.

Every request that succeeds counts against the monthly request quota of the key (the Free plan has 1,000 requests per month) and `-AllResults` uses one request per 100 items. The help of each script lists the requests it makes (`Get-Help .\Invoke-ExampleAPITCGTcg.ps1 -Full`).

```posh
# The key can also be set with the environment or Add-APITCGAPIKey
$env:APITCG_API_KEY = '<your key>'

.\Invoke-ExampleAPITCGTcg.ps1 -Tcg 'one-piece' -Verbose

.\Invoke-ExampleAPITCGProduct.ps1 -Scenario Name -Tcg 'pokemon' -Name 'charizard' -Limit 25

.\Invoke-ExampleAPITCGProduct.ps1 -Scenario Sync -Days 1 -Path .\ProductsChanged.csv

.\Invoke-ExampleAPITCGPriceHistory.ps1 -Tcg 'one-piece' -Name 'luffy' -Days 90 -Path .\PriceHistory.csv
```

## Download the card images

`Save-APITCGCardImage.ps1` reads the products of a game (or set) with `Get-APITCGProduct -AllResults` and downloads their images.

```posh
# 1. How many products & API requests would it take? Nothing is downloaded
.\Save-APITCGCardImage.ps1 -Tcg 'one-piece' -WhatIf

# 2. Download the small images of a single set (the set ids are listed by Get-APITCGSet)
.\Save-APITCGCardImage.ps1 -Tcg 'one-piece' -Set 'one-piece-pillars-of-strength' -Size small -OutputPath C:\Images

# 3. Download all sizes of two games without a confirmation question
.\Save-APITCGCardImage.ps1 -Tcg 'lorcana', 'riftbound' -Size All -ThrottleLimit 8 -Confirm:$false
```

- **Estimate first.** The script makes one small request per game (and set) to read the number of products, estimates the API requests (`products / 100`, rounded up) and asks for confirmation. Use `-WhatIf` to only see the estimate or `-Confirm:$false` to skip the question. Without `-Tcg` and `-Set` every game is downloaded, which is far more than 1,000 requests
- **The API key is never sent to the image servers.** The images come from public hosts (mostly the TCGplayer CDN)
- **Silhouettes are skipped.** A product without a photo has a silhouette (an svg served by the API) as image. Use `-IncludeSilhouette` to download them too
- **Existing files are skipped**, so an interrupted run can be started again. Use `-Force` to download them again
- **Parallel downloads** (`-ThrottleLimit`, default 4) on PowerShell 7+, one at a time on Windows PowerShell 5.1. Failed downloads are retried (`-RetryCount`, `-RetryDelaySeconds`)
- Images are saved to `<OutputPath>\<tcg>\<set>\<id>_<code>_<name>[_<n>][_<size>].<ext>` (default `.\APITCG-CardImages`). Characters that are not allowed in file names are replaced, `_<n>` is added to the second and next images of a product and `_<size>` when `-Size All` is used
- A `manifest.csv` in the output folder lists every image with the columns `ProductId`, `Name`, `Code`, `Tcg`, `Set`, `Url`, `Path`, and `Status` (`Downloaded`, `Exists`, `SkippedSilhouette`, `NoImage`, or `Failed`)
- The images belong to their owners, check the terms of the API and the image hosts before you use them

:warning: Please note that the following examples are provided **"AS IS"** and only serve as a proof of concept to show possible uses of the [Celerium.APITCG](https://github.com/Celerium/Celerium.APITCG) PowerShell wrapper

---

## Buy me a coffee

Whether you use this project, have learned something from it, or just like it, please consider supporting it by buying me a coffee, so I can dedicate more time on open-source projects like this :)

<a href="https://www.buymeacoffee.com/Celerium" target="_blank"><img src="https://www.buymeacoffee.com/assets/img/guidelines/download-assets-sm-2.svg" alt="Buy Me A Coffee" style="width:150px;height:50px;"></a>

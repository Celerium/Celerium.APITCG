---
title: Tracking CSV
parent: Home
nav_order: 2
---

# Tracking CSV

When updating the documentation for this project, the tracking CSV plays a huge part in organizing of the markdown documents. Any new functions or endpoints should be added to the tracking CSV when publishing an updated module or documentation version.

{: .warning }
I recommend downloading the CSV from the link provided rather then viewing the table below.

[Tracking CSV](https://github.com/Celerium/Celerium.APITCG/blob/main/docs/endpoints.csv)

---

## CSV markdown table

|Category|EndpointUri|Method|Function|Example|Complete|Notes|
|--------|-----------|------|--------|-------|--------|-----|
|Internal||GET|ConvertTo-APITCGQueryString|N/A|Yes||
|Internal||GET|Get-APITCGResponseHeader|N/A|Yes||
|Internal||GET|Get-APITCGUriParameter|N/A|Yes||
|Internal||GET|Invoke-APITCGRequest|N/A|Yes||
|Internal||PUT|Add-APITCGAPIKey|N/A|Yes||
|Internal||GET|Get-APITCGAPIKey|N/A|Yes||
|Internal||DELETE|Remove-APITCGAPIKey|N/A|Yes||
|Internal||GET|Test-APITCGAPIKey|N/A|Yes||
|Internal||PUT|Add-APITCGBaseURI|N/A|Yes||
|Internal||GET|Get-APITCGBaseURI|N/A|Yes||
|Internal||DELETE|Remove-APITCGBaseURI|N/A|Yes||
|Internal||PUT|Export-APITCGModuleSettings|N/A|Yes||
|Internal||GET|Get-APITCGModuleSettings|N/A|Yes||
|Internal||GET|Import-APITCGModuleSettings|N/A|Yes||
|Internal||DELETE|Remove-APITCGModuleSettings|N/A|Yes||
|Internal||GET|ConvertTo-APITCGRateLimit|N/A|Yes||
|Internal||GET|Get-APITCGRateLimit|N/A|Yes||
|Health|/|GET|Get-APITCGHealth|Invoke-ExampleAPITCGTcg|Yes||
|HistoryPrice|/api/history-prices/{productId}|GET|Get-APITCGHistoryPrice|Invoke-ExampleAPITCGPriceHistory|Yes||
|Product|/api/products|GET|Get-APITCGProduct|Invoke-ExampleAPITCGProduct|Yes|Parameter set Index; Paged; Cursor|
|Product|/api/products/{id}|GET|Get-APITCGProduct|Invoke-ExampleAPITCGProduct|Yes|Parameter set ById|
|TCG|/api/tcgs|GET|Get-APITCGTcg|Invoke-ExampleAPITCGTcg|Yes|Parameter set Index|
|TCG|/api/tcgs/{id}|GET|Get-APITCGTcg|Invoke-ExampleAPITCGTcg|Yes|Parameter set ById|
|Set|/api/{tcg}/sets|GET|Get-APITCGSet|Invoke-ExampleAPITCGTcg|Yes|Parameter set Index|
|Set|/api/{tcg}/sets/{id}|GET|Get-APITCGSet|Invoke-ExampleAPITCGTcg|Yes|Parameter set ById|

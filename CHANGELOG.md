# Changelog

All notable changes to this module are listed here, newest first

A new entry is added automatically by the `ChangeLog` GitHub workflow after the `Release` workflow completes successfully

## Unreleased

### 1.0.0

First release of Celerium.APITCG, a PowerShell wrapper for the [APITCG](https://apitcg.com) trading card API.

- Public functions generated from the OpenAPI spec (`docs/apitcg.json`): `Get-APITCGHealth`, `Get-APITCGTcg`, `Get-APITCGSet`, `Get-APITCGProduct`, & `Get-APITCGHistoryPrice`
- API key authentication (`x-api-key`) with the key stored as a SecureString, `Add-APITCGAPIKey`, `Test-APITCGAPIKey`, & the `APITCG_API_KEY` and `APITCG_BASE_URI` environment variables
- Settings can be saved & loaded with `Export-APITCGModuleSettings` & `Import-APITCGModuleSettings`
- `-AllResults` paging, a cursor (`afterId`) for products & page/limit for other lists, & `-Raw` to return the full response
- Rate limit tracking (`Get-APITCGRateLimit`), `429` handling with `Retry-After`, & no retries when the monthly quota is used up
- Works on Windows PowerShell 5.1 and PowerShell 7+ on Windows, Linux, & macOS
- Examples, including a script that downloads the card images of a game or set (`examples/Save-APITCGCardImage.ps1`)
- GitHub workflows for CI (Windows PowerShell 5.1, Windows, Linux, & macOS PowerShell 7+), live tests, spec drift checks, documentation, & releases that publish to the PowerShell Gallery and create the GitHub release

<!-- releases -->

## [v1.0.0](https://github.com/Celerium/Celerium.APITCG/releases/tag/v1.0.0) - 2026-12-04

**Full Changelog**: https://github.com/Celerium/Celerium.APITCG/commits/v1.0.0

#!/usr/bin/env pwsh

$ErrorActionPreference = "Stop"

Write-Host "App Check and security configuration verification" -ForegroundColor Cyan
Write-Host ""

$checks = @(
  @{
    Name = "App Check import"
    Path = "lib\main.dart"
    Pattern = "firebase_app_check"
  },
  @{
    Name = "App Check activation"
    Path = "lib\main.dart"
    Pattern = "FirebaseAppCheck.instance.activate"
  },
  @{
    Name = "Callable App Check enforcement"
    Path = "functions\index.js"
    Pattern = "enforceAppCheck: true"
  },
  @{
    Name = "Hosting security headers"
    Path = "firebase.json"
    Pattern = "Strict-Transport-Security|Content-Security-Policy|X-Frame-Options"
  },
  @{
    Name = "Storage upload validation"
    Path = "storage.rules"
    Pattern = "request.resource.contentType|request.resource.size|maxImageBytes|maxPdfBytes"
  }
)

foreach ($check in $checks) {
  Write-Host "Checking $($check.Name)..." -ForegroundColor Yellow
  if (-not (Test-Path $check.Path)) {
    Write-Host "  FAIL: $($check.Path) not found" -ForegroundColor Red
    exit 1
  }

  $found = Select-String -Path $check.Path -Pattern $check.Pattern -Quiet
  if (-not $found) {
    Write-Host "  FAIL: expected pattern missing" -ForegroundColor Red
    exit 1
  }

  Write-Host "  PASS" -ForegroundColor Green
}

Write-Host ""
Write-Host "Run flutter test test/app_check_integration_test.dart for code-level verification." -ForegroundColor Cyan

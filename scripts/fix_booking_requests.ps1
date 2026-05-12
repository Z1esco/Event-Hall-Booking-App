$path = "lib/host/booking_requests.dart"
$content = Get-Content $path -Raw

# Remove EncryptionService import line
$content = $content -replace "import 'package:eventbookingapp/services/encryption_service.dart';\r?\n", ""

# Remove _decryptField method
$pattern = [regex]::Escape("  String _decryptField(String encrypted) {") + ".*?" + [regex]::Escape("  }") + "\r?\n"
$content = $content -replace "(?s)  String _decryptField\(String encrypted\) \{.*?    \}\r?\n  \}\r?\n", ""

# Replace _decryptField calls
$content = $content -replace "_decryptField\(request\.userEmail\)", "request.userEmail"
$content = $content -replace "_decryptField\(request\.userPhone\)", "request.userPhone"

Set-Content $path -Value $content
Write-Host "Done"

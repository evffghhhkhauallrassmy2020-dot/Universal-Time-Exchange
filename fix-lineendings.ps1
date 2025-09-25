$files = @('contracts\time-contribution-tracker.clar', 'contracts\skill-verification-system.clar')

foreach ($file in $files) {
    $content = Get-Content -Raw $file -Encoding UTF8
    $content = $content -replace "`r`n", "`n"
    $content = $content -replace "`r", "`n"
    # Remove BOM if present
    if ($content.StartsWith([char]0xFEFF)) {
        $content = $content.Substring(1)
    }
    $Utf8NoBomEncoding = New-Object System.Text.UTF8Encoding $False
    [System.IO.File]::WriteAllText($file, $content, $Utf8NoBomEncoding)
    Write-Host "Fixed line endings and BOM for $file"
}

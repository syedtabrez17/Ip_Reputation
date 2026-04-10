# ============================================
# SOC Automation - Stage 2: IP Extraction
# ============================================

# ============================================
# Clean Result Folder (IPExtractor)
# ============================================

$OutputFolder = Join-Path $PSScriptRoot "Result"

if (-not (Test-Path $OutputFolder)) {
    New-Item -ItemType Directory -Path $OutputFolder | Out-Null
    Write-Host "Created Result folder (IPExtractor)" -ForegroundColor Green
}
else {
    Get-ChildItem -Path $OutputFolder -File | ForEach-Object {
        try {
            Remove-Item $_.FullName -Force -ErrorAction Stop
        }
        catch {
            Write-Host "WARNING: File in use: $($_.Name)" -ForegroundColor Yellow
        }
    }
    Write-Host "IPExtractor Result folder cleaned" -ForegroundColor Yellow
}


Write-Host "Starting IP Extraction Pipeline..." -ForegroundColor Cyan

# Step 1: Resolve paths
$ParentDir = Split-Path -Parent $PSScriptRoot

# Input folder (from PDF stage)
$InputFolder = Join-Path $ParentDir "PdfToText\Result"

# Output folder (local to this script)
$OutputFolder = Join-Path $PSScriptRoot "Result"

# Step 2: Validate input folder
if (-not (Test-Path $InputFolder)) {
    Write-Host "ERROR: Input folder not found at: $InputFolder" -ForegroundColor Red
    exit
}

# Step 3: Create output folder if not exists
if (-not (Test-Path $OutputFolder)) {
    New-Item -ItemType Directory -Path $OutputFolder | Out-Null
    Write-Host "Created Result folder in IPExtractor" -ForegroundColor Green
}

# Step 4: Get all text files
$TextFiles = Get-ChildItem -Path $InputFolder -Filter *.txt -File

if ($TextFiles.Count -eq 0) {
    Write-Host "No text files found in input folder." -ForegroundColor Yellow
    exit
}

Write-Host "Found $($TextFiles.Count) text file(s)" -ForegroundColor Green

# Step 5: IPv4 Regex
$ipRegex = [regex]'\b(?:\d{1,3}\.){3}\d{1,3}\b'

# Step 6: Initialize HashSet
$UniqueIPs = New-Object 'System.Collections.Generic.HashSet[string]'

# Step 7: Extract IPs
foreach ($file in $TextFiles) {

    Write-Host "Processing file: $($file.Name)"

    Get-Content $file.FullName | ForEach-Object {

        $matches = $ipRegex.Matches($_)

        foreach ($match in $matches) {
            if ($match.Value -and ($match.Value -is [string])) {
                $null = $UniqueIPs.Add($match.Value)
            }
        }
    }
}

# Step 8: Convert safely
$IPList = @($UniqueIPs)

Write-Host "Total Unique IPs Extracted: $($IPList.Count)" -ForegroundColor Cyan

if ($IPList.Count -eq 0) {
    Write-Host "WARNING: No IPs found. Check input files or regex." -ForegroundColor Yellow
}

# Step 9: Output CSV (in IPExtractor\Result)
$OutputCSV = Join-Path $OutputFolder "Extracted_IPs.csv"

$OutputData = foreach ($ip in $IPList) {
    [PSCustomObject]@{
        IP_Address = $ip
    }
}

# Step 10: Export CSV
$OutputData |
    Sort-Object IP_Address |
    Export-Csv -Path $OutputCSV -NoTypeInformation

Write-Host "CSV file created at: $OutputCSV" -ForegroundColor Green

# Step 11: Preview
#Write-Host "`nSample Output:" -ForegroundColor Cyan
#$OutputData | Select-Object -First 10 | Format-Table
# ============================================
# SOC Automation - Stage 3: Reputation Check
# ============================================

Write-Host "Starting Reputation Check Pipeline..." -ForegroundColor Cyan

# Step 1: Resolve paths
$ParentDir = Split-Path -Parent $PSScriptRoot
$InputCSV = Join-Path $ParentDir "IPExtractor\Result\Extracted_IPs.csv"
$OutputFolder = Join-Path $PSScriptRoot "Result"
$OutputCSV = Join-Path $OutputFolder "Reputation_Report.csv"

# Step 2: Prepare Output Folder (Clean Start)
if (-not (Test-Path $OutputFolder)) {
    New-Item -ItemType Directory -Path $OutputFolder | Out-Null
    Write-Host "Created Result folder in ReputationCheck" -ForegroundColor Green
}
else {
    Get-ChildItem -Path $OutputFolder -File | ForEach-Object {
        try {
            Remove-Item $_.FullName -Force -ErrorAction Stop
        }
        catch {
            Write-Host "WARNING: Could not delete (in use): $($_.Name)" -ForegroundColor Yellow
        }
    }
    Write-Host "Result folder cleaned before execution" -ForegroundColor Yellow
}

# Step 3: Validate input
if (-not (Test-Path $InputCSV)) {
    Write-Host "ERROR: Input CSV not found at: $InputCSV" -ForegroundColor Red
    exit
}

# Step 4: Import IPs
$IPData = Import-Csv $InputCSV
$IPs = $IPData.IP_Address

if (-not $IPs -or $IPs.Count -eq 0) {
    Write-Host "No IPs found in CSV." -ForegroundColor Yellow
    exit
}

Write-Host "Total IPs to process: $($IPs.Count)" -ForegroundColor Green

# Step 5: API Keys
$VTKeys = @(
    "00bf7b55d63e5ee0330809cfc6b85216828870d1c86c2c3bf95fdfb801453125",
    "db4ac33868a6917db9d6c8672fc70f0f3e003f1feee1348a0428da289efa636e",
    "df47e7c3cb3bdfa9f380a56c51f784553ee93adb157d33d692cde992c2c4bd1b"
)

$AbuseKeys = @(
    "cebaa6eae422f6532a84dbbdd28d34dddd44777fb754497f050845983e37c070047b126f2f896792",
    "ee024aaab6ef630a34e523ac6723b7bda62ea001501fb237d7a3cce77c62b4e2c2254e9bb57950b7",
    "0d06379da021e18e636c1bcca4eb4d1c31daf1d55a530dad0808711ce7ea80d09846e39cf760f95c"
)

$vtIndex = 0
$abuseIndex = 0

function Get-NextKey {
    param ($keys, [ref]$index)
    $key = $keys[$index.Value]
    $index.Value = ($index.Value + 1) % $keys.Count
    return $key
}

# Step 6: API Functions

function Check-VirusTotal {
    param ($ip, $apiKey)

    try {
        $response = Invoke-RestMethod -Uri "https://www.virustotal.com/api/v3/ip_addresses/$ip" -Headers @{
            "x-apikey" = $apiKey
        }

        $stats = $response.data.attributes.last_analysis_stats

        if ($stats) {
            $malicious = $stats.malicious
            $total = $stats.malicious + $stats.harmless + $stats.suspicious + $stats.undetected
            return "$malicious/$total security vendors flagged this IP address as malicious"
        }
        else {
            return "No Data"
        }
    }
    catch {
        return "VirusTotal Error"
    }
}

function Check-AbuseIPDB {
    param ($ip, $apiKey)

    try {
        $response = Invoke-RestMethod -Uri "https://api.abuseipdb.com/api/v2/check?ipAddress=$ip&maxAgeInDays=365" -Headers @{
            "Key"    = $apiKey
            "Accept" = "application/json"
        }

        $data = $response.data

        if ($data) {
            return "This IP was reported $($data.totalReports) times in the last 365 days. Confidence of Abuse is $($data.abuseConfidenceScore)%."
        }
        else {
            return "No Data"
        }
    }
    catch {
        return "AbuseIPDB Error"
    }
}

# Step 7: Batch Processing + Incremental CSV Write

$MaxBatchSize = 20
$totalIPs = $IPs.Count
$FileCreated = $false

for ($i = 0; $i -lt $totalIPs; ) {

    $remaining = $totalIPs - $i
    $CurrentBatchSize = if ($remaining -ge $MaxBatchSize) { $MaxBatchSize } else { $remaining }

    $startIndex = $i
    $endIndex = $i + $CurrentBatchSize - 1
    $batch = $IPs[$startIndex..$endIndex]

    Write-Host "`nProcessing batch: $startIndex → $endIndex"
    Write-Host "Batch size: $CurrentBatchSize"

    $BatchResults = @()

    foreach ($ip in $batch) {

        if (-not $ip) { continue }

        Write-Host "Checking IP: $ip"

        $vtKey = Get-NextKey -keys $VTKeys -index ([ref]$vtIndex)
        $abuseKey = Get-NextKey -keys $AbuseKeys -index ([ref]$abuseIndex)

        $vtResult = Check-VirusTotal -ip $ip -apiKey $vtKey
        $abuseResult = Check-AbuseIPDB -ip $ip -apiKey $abuseKey

        $BatchResults += [PSCustomObject]@{
            IP            = $ip
            VirusTotal    = $vtResult
            AbuseIPDB     = $abuseResult
        }
    }

    try {
        if (-not $FileCreated) {
            $BatchResults | Export-Csv -Path $OutputCSV -NoTypeInformation -ErrorAction Stop
            $FileCreated = $true
            Write-Host "CSV created after first batch" -ForegroundColor Green
        }
        else {
            $BatchResults | Export-Csv -Path $OutputCSV -NoTypeInformation -Append -ErrorAction Stop
            Write-Host "CSV updated with new batch" -ForegroundColor Green
        }
    }
    catch {
        Write-Host "ERROR writing to CSV (file may be open): $OutputCSV" -ForegroundColor Red
        exit
    }

    $i += $CurrentBatchSize

    if (($CurrentBatchSize -eq $MaxBatchSize) -and ($i -lt $totalIPs)) {
        Write-Host "Waiting 10 seconds before next batch..." -ForegroundColor Yellow
        Start-Sleep -Seconds 10
    }
}

Write-Host "`nReputation report saved at: $OutputCSV" -ForegroundColor Green

param(
[Parameter(Mandatory=$true)]
[string]$InputPDF
)

Write-Host "Starting PDF to Text Conversion..." -ForegroundColor Cyan

# Fix encoded spaces

$InputPDF = $InputPDF -replace '%20',' '

if (-not (Test-Path $InputPDF)) {
Write-Host "ERROR: File not found: $InputPDF" -ForegroundColor Red
exit 1
}

$ResultFolder = Join-Path $PSScriptRoot "Result"

# Create/Clean Result folder

if (-not (Test-Path $ResultFolder)) {
New-Item -ItemType Directory -Path $ResultFolder | Out-Null
}
else {
Get-ChildItem $ResultFolder -File | Remove-Item -Force -ErrorAction SilentlyContinue
}

$moduleName = "ConvertPDFtoTXT"

# Install module if missing

if (-not (Get-Module -ListAvailable -Name $moduleName)) {
try {
Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass -Force
Install-Module -Name $moduleName -Scope CurrentUser -Force -ErrorAction Stop
}
catch {
Write-Host "Module installation failed" -ForegroundColor Red
exit 1
}
}

Import-Module $moduleName

$fileName = [System.IO.Path]::GetFileNameWithoutExtension($InputPDF)
$outputPath = Join-Path $ResultFolder ($fileName + ".txt")

try {
$text = Convert-PDF2TXT -PDFPath $InputPDF
$text | Out-File -Encoding UTF8 $outputPath
}
catch {
Write-Host "Conversion failed" -ForegroundColor Red
exit 1
}

Write-Host "Output saved: $outputPath" -ForegroundColor Green

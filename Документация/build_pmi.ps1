# Windows PowerShell 5.1 / PowerShell 7
# Markdown -> PDF via Pandoc; optional LibreOffice fallback.
param(
    [string]$Source = 'ПМИ.md',
    [string]$Output = 'ПМИ.pdf',
    [string]$Font = 'Times New Roman'
)
$ErrorActionPreference = 'Stop'
Push-Location -LiteralPath $PSScriptRoot
$TempDir = $null
try {
    if (-not (Test-Path -LiteralPath $Source -PathType Leaf)) {
        throw "Не найден исходный файл: $Source"
    }
    $Pandoc = Get-Command pandoc -CommandType Application -ErrorAction SilentlyContinue
    if (-not $Pandoc) { throw 'Установите Pandoc и добавьте его в PATH.' }
    $TempDir = Join-Path ([System.IO.Path]::GetTempPath()) ('pmi-' + [guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Path $TempDir | Out-Null
    $Pdf = Join-Path $TempDir 'pmi.pdf'
    $Done = $false
    if (Get-Command xelatex -CommandType Application -ErrorAction SilentlyContinue) {
        & $Pandoc.Source $Source '--pdf-engine=xelatex' '-V' 'papersize=a4' '-V' ("mainfont=$Font") '-o' $Pdf
        $Done = ($LASTEXITCODE -eq 0 -and (Test-Path -LiteralPath $Pdf))
    }
    if (-not $Done) {
        $OfficeCmd = Get-Command soffice.com -CommandType Application -ErrorAction SilentlyContinue
        $Office = if ($OfficeCmd) { $OfficeCmd.Source } else { $null }
        if (-not $Office) {
            $Roots = @($env:ProgramFiles, ${env:ProgramFiles(x86)}) | Where-Object { $_ }
            foreach ($Root in $Roots) {
                $Candidate = Join-Path $Root 'LibreOffice\program\soffice.com'
                if (Test-Path -LiteralPath $Candidate -PathType Leaf) { $Office = $Candidate; break }
            }
        }
        if (-not $Office) { throw 'Для PDF нужен XeLaTeX (MiKTeX/TeX Live) или LibreOffice.' }
        Write-Host 'Используется Pandoc -> DOCX -> LibreOffice.'
        $Docx = Join-Path $TempDir 'pmi.docx'
        & $Pandoc.Source $Source '--no-highlight' '-o' $Docx
        if ($LASTEXITCODE -ne 0) { throw 'Ошибка Pandoc.' }
        # Pandoc's DOCX default may be Letter. Set portrait A4 and 22 mm margins.
        Add-Type -AssemblyName System.IO.Compression
        Add-Type -AssemblyName System.IO.Compression.FileSystem
        $Zip = [System.IO.Compression.ZipFile]::Open($Docx, [System.IO.Compression.ZipArchiveMode]::Update)
        try {
            $Entry = $Zip.GetEntry('word/document.xml')
            if (-not $Entry) { throw 'В DOCX отсутствует word/document.xml.' }
            $Xml = New-Object System.Xml.XmlDocument
            $Xml.PreserveWhitespace = $true
            $Stream = $Entry.Open()
            try { $Xml.Load($Stream) } finally { $Stream.Dispose() }
            $W = 'http://schemas.openxmlformats.org/wordprocessingml/2006/main'
            $Ns = New-Object System.Xml.XmlNamespaceManager($Xml.NameTable)
            $Ns.AddNamespace('w', $W)
            $Sizes = $Xml.SelectNodes('//w:sectPr/w:pgSz', $Ns)
            if ($Sizes.Count -eq 0) { throw 'Не удалось определить размер страницы DOCX.' }
            foreach ($Size in $Sizes) {
                [void]$Size.SetAttribute('w', $W, '11906')
                [void]$Size.SetAttribute('h', $W, '16838')
                [void]$Size.RemoveAttribute('orient', $W)
            }
            foreach ($Margin in $Xml.SelectNodes('//w:sectPr/w:pgMar', $Ns)) {
                foreach ($Side in @('top', 'bottom', 'left', 'right')) {
                    [void]$Margin.SetAttribute($Side, $W, '1247')
                }
            }
            foreach ($Row in $Xml.SelectNodes('//w:tr', $Ns)) {
                $Pr = $Row.SelectSingleNode('w:trPr', $Ns)
                if (-not $Pr) {
                    $Pr = $Xml.CreateElement('w', 'trPr', $W)
                    [void]$Row.PrependChild($Pr)
                }
                if (-not $Pr.SelectSingleNode('w:cantSplit', $Ns)) {
                    [void]$Pr.AppendChild($Xml.CreateElement('w', 'cantSplit', $W))
                }
            }
            $Entry.Delete()
            $Entry = $Zip.CreateEntry('word/document.xml')
            $Stream = $Entry.Open()
            try { $Xml.Save($Stream) } finally { $Stream.Dispose() }
        } finally { $Zip.Dispose() }
        $ProfileDir = Join-Path $TempDir 'lo-profile'
        $ProfileUri = ([Uri]::new($ProfileDir)).AbsoluteUri
        & $Office "-env:UserInstallation=$ProfileUri" '--headless' '--convert-to' 'pdf' '--outdir' $TempDir $Docx
        if ($LASTEXITCODE -ne 0) { throw 'Ошибка LibreOffice.' }
    }
    if (-not (Test-Path -LiteralPath $Pdf -PathType Leaf) -or (Get-Item -LiteralPath $Pdf).Length -eq 0) {
        throw 'Не удалось создать PDF.'
    }
    Copy-Item -LiteralPath $Pdf -Destination $Output -Force
    Write-Host "Готово: $Output"
} finally {
    if ($TempDir -and (Test-Path -LiteralPath $TempDir)) {
        Remove-Item -LiteralPath $TempDir -Recurse -Force -ErrorAction SilentlyContinue
    }
    Pop-Location
}

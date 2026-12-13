function Encerrar-Script {
    param([string]$Mensagem = "")
    if (-not [string]::IsNullOrWhiteSpace($Mensagem)) {
        Write-Host "`n$Mensagem" -ForegroundColor Yellow
    }
    Write-Host "`nPress any key to close the window..." -ForegroundColor Gray
    try {
        [void]$Host.UI.RawUI.ReadKey("NoEcho,IncludeKeyDown")
    }
    catch {
        [void](Read-Host)
    }
    return
}

function Formatar-Tamanho {
    param([long]$Bytes)
    if ($Bytes -ge 1GB) {
        return ("{0:N2} GB" -f ($Bytes / 1GB))
    }
    elseif ($Bytes -ge 1MB) {
        return ("{0:N2} MB" -f ($Bytes / 1MB))
    }
    elseif ($Bytes -ge 1KB) {
        return ("{0:N2} KB" -f ($Bytes / 1KB))
    }
    else {
        return "$Bytes B"
    }
}

function Formatar-Duracao {
    param([TimeSpan]$Tempo)
    $horas = [math]::Floor($Tempo.TotalHours)
    $minutos = $Tempo.Minutes
    $segundos = $Tempo.Seconds
    if ($horas -gt 0) {
        return ("{0}h {1:D2}m {2:D2}s" -f $horas, $minutos, $segundos)
    }
    elseif ($minutos -gt 0) {
        return ("{0}m {1:D2}s" -f $minutos, $segundos)
    }
    else {
        return ("{0}.{1:D1}s" -f $segundos, [int]($Tempo.Milliseconds / 100))
    }
}

function Limpar-Nome-Arquivo {
    param(
        [string]$Valor,
        [string]$Padrao = "Unknown"
    )
    if ([string]::IsNullOrWhiteSpace($Valor)) {
        return $Padrao
    }
    $limpo = ($Valor.Trim() -split '\s*[/\(,]\s*|\s+-\s+')[0].Trim()
    $limpo = $limpo -replace '[\\/:*?"<>|]', '_'
    if ([string]::IsNullOrWhiteSpace($limpo)) {
        return $Padrao
    }
    return $limpo
}

function Limpar-Nome-Categoria {
    param(
        [string]$Valor,
        [string]$Padrao = "Uncategorized"
    )
    if ([string]::IsNullOrWhiteSpace($Valor)) {
        return $Padrao
    }
    $limpo = $Valor.Trim()
    $limpo = $limpo -replace '\s*[/\\]\s*', ' - '
    $limpo = $limpo -replace '[:*?"<>|]', '_'
    $limpo = ($limpo -replace '\s+', ' ').Trim()
    if ([string]::IsNullOrWhiteSpace($limpo)) {
        return $Padrao
    }
    return $limpo
}

function Extrair-Categorias-Catver {
    param([string]$CaminhoCatver)

    $mapaCategorias = @{}
    if (-not (Test-Path -Path $CaminhoCatver)) {
        return $mapaCategorias
    }

    $naSecaoCategoria = $false
    foreach ($linha in [System.IO.File]::ReadLines($CaminhoCatver)) {
        $trim = $linha.Trim()
        if ([string]::IsNullOrWhiteSpace($trim) -or $trim.StartsWith(";") -or $trim.StartsWith("#")) {
            continue
        }

        if ($trim.StartsWith("[") -and $trim.EndsWith("]")) {
            $naSecaoCategoria = ($trim -ieq "[Category]")
            continue
        }

        if (-not $naSecaoCategoria) {
            continue
        }

        $idxIgual = $trim.IndexOf("=")
        if ($idxIgual -gt 0) {
            $nomeRom = $trim.Substring(0, $idxIgual).Trim().ToLower()
            $catVal  = $trim.Substring($idxIgual + 1).Trim()
            if (-not [string]::IsNullOrWhiteSpace($nomeRom) -and -not [string]::IsNullOrWhiteSpace($catVal)) {
                $mapaCategorias[$nomeRom] = $catVal
            }
        }
    }

    return $mapaCategorias
}

function Extrair-Jogos-Dat {
    param([string]$CaminhoDat)

    $conteudo = Get-Content -Path $CaminhoDat -Raw -Encoding UTF8
    $itens = New-Object System.Collections.Generic.List[PSObject]

    # 1. XML format (<game name="..." cloneof="..."><description>...</description><manufacturer>...</manufacturer></game>)
    try {
        [xml]$xmlDat = $conteudo
        $nos = @()
        if ($xmlDat.datafile -and $xmlDat.datafile.game) {
            $nos = @($xmlDat.datafile.game)
        }
        elseif ($xmlDat.mame -and $xmlDat.mame.machine) {
            $nos = @($xmlDat.mame.machine)
        }
        elseif ($xmlDat.mame -and $xmlDat.mame.game) {
            $nos = @($xmlDat.mame.game)
        }

        if ($nos.Count -gt 0) {
            foreach ($no in $nos) {
                $nomeJogo = $no.name
                if ([string]::IsNullOrWhiteSpace($nomeJogo)) { continue }

                $descJogo = ""
                if ($no.description) {
                    $descJogo = if ($no.description -is [string]) { $no.description } else { $no.description.'#text' }
                }

                $fabricanteJogo = ""
                if ($no.manufacturer) {
                    $fabricanteJogo = if ($no.manufacturer -is [string]) { $no.manufacturer } else { $no.manufacturer.'#text' }
                }

                $cloneOfAttr = if ($no.cloneof) { ([string]$no.cloneof).Trim() } else { "" }
                $ehClone = -not [string]::IsNullOrWhiteSpace($cloneOfAttr)

                $itens.Add([PSCustomObject]@{
                    Name        = $nomeJogo.Trim()
                    Description = ([string]$descJogo).Trim()
                    Maker       = [string]$fabricanteJogo
                    IsClone     = $ehClone
                    CloneOf     = $cloneOfAttr
                })
            }
            if ($itens.Count -gt 0) {
                return $itens
            }
        }
    }
    catch {
        # Fallback to text format if not valid XML
    }

    # 2. Fallback for text format like "game ( name ... cloneof ... description ... manufacturer ... )"
    $matchesBlocos = [regex]::Matches($conteudo, '(?is)\b(?:game|machine)\s*\(\s*(.*?)\r?\n\s*\)')
    foreach ($bloco in $matchesBlocos) {
        $corpo = $bloco.Groups[1].Value
        $mNome = [regex]::Match($corpo, '(?im)^\s*name\s+"?([^"\r\n]+)"?')
        if (-not $mNome.Success) { continue }

        $mDesc = [regex]::Match($corpo, '(?im)^\s*description\s+"([^"\r\n]*)"')
        if (-not $mDesc.Success) {
            $mDesc = [regex]::Match($corpo, '(?im)^\s*description\s+([^\r\n]+)')
        }

        $mFab = [regex]::Match($corpo, '(?im)^\s*manufacturer\s+"([^"\r\n]*)"')
        if (-not $mFab.Success) {
            $mFab = [regex]::Match($corpo, '(?im)^\s*manufacturer\s+([^\r\n]+)')
        }

        $mClone = [regex]::Match($corpo, '(?im)^\s*cloneof\s+"?([^"\r\n]+)"?')
        $cloneVal = if ($mClone.Success) { $mClone.Groups[1].Value.Trim() } else { "" }
        $ehClone = -not [string]::IsNullOrWhiteSpace($cloneVal)

        $itens.Add([PSCustomObject]@{
            Name        = $mNome.Groups[1].Value.Trim()
            Description = if ($mDesc.Success) { $mDesc.Groups[1].Value.Trim() } else { "" }
            Maker       = if ($mFab.Success) { $mFab.Groups[1].Value.Trim() } else { "" }
            IsClone     = $ehClone
            CloneOf     = $cloneVal
        })
    }

    return $itens
}

function Obter-Nome-Exibicao-Jogo {
    param(
        [string]$RomZip,
        [hashtable]$DescricoesPorNome
    )
    $semExt = if ($RomZip.ToLower().EndsWith(".zip")) {
        $RomZip.Substring(0, $RomZip.Length - 4)
    }
    else {
        $RomZip
    }
    $chave = $semExt.Trim().ToLower()
    if ($DescricoesPorNome.ContainsKey($chave) -and -not [string]::IsNullOrWhiteSpace($DescricoesPorNome[$chave])) {
        return "$RomZip - $($DescricoesPorNome[$chave])"
    }
    return $RomZip
}

function Carregar-Indice-Pacote-Archive {
    param(
        [string]$ItemId,
        [string]$PrefixoEsperado
    )

    $conjunto = New-Object System.Collections.Generic.HashSet[string]([System.StringComparer]::OrdinalIgnoreCase)
    $meta = Invoke-RestMethod -Uri "https://archive.org/metadata/$ItemId" -Headers @{ "User-Agent" = "Mozilla/5.0" } -TimeoutSec 25 -ErrorAction Stop

    foreach ($arq in $meta.files) {
        if ([string]::IsNullOrWhiteSpace($arq.name)) { continue }
        $nomeNorm = $arq.name -replace '\\', '/'

        if (-not [string]::IsNullOrWhiteSpace($PrefixoEsperado) -and $nomeNorm.StartsWith($PrefixoEsperado, [System.StringComparison]::OrdinalIgnoreCase)) {
            $rel = $nomeNorm.Substring($PrefixoEsperado.Length)
            if ($rel -notmatch '/') {
                [void]$conjunto.Add($rel)
            }
        }
        elseif ($nomeNorm -notmatch '/') {
            [void]$conjunto.Add($nomeNorm)
        }
    }

    return $conjunto
}

function Carregar-Indice-Video-Snaps {
    param(
        [string]$ItemId,
        [string]$BaseUrl,
        [string]$PrefixoEsperado
    )

    $mapa = @{} # "basename.mp4" -> full url
    $meta = Invoke-RestMethod -Uri "https://archive.org/metadata/$ItemId" -Headers @{ "User-Agent" = "Mozilla/5.0" } -TimeoutSec 25 -ErrorAction Stop

    foreach ($arq in $meta.files) {
        if ([string]::IsNullOrWhiteSpace($arq.name)) { continue }
        $nomeNorm = $arq.name -replace '\\', '/'
        if (-not $nomeNorm.ToLower().EndsWith(".mp4")) { continue }

        $relPath = $null
        if (-not [string]::IsNullOrWhiteSpace($PrefixoEsperado)) {
            if ($nomeNorm.StartsWith($PrefixoEsperado, [System.StringComparison]::OrdinalIgnoreCase)) {
                $relPath = $nomeNorm.Substring($PrefixoEsperado.Length).TrimStart('/')
            }
        }
        else {
            $relPath = $nomeNorm.TrimStart('/')
        }

        if ([string]::IsNullOrWhiteSpace($relPath)) { continue }

        $nomeArqMp4 = Split-Path -Path $relPath -Leaf
        $chaveMp4 = $nomeArqMp4.ToLower()
        if (-not $mapa.ContainsKey($chaveMp4)) {
            $partesUrl = ($relPath -split '/') | ForEach-Object { [uri]::EscapeDataString($_) }
            $mapa[$chaveMp4] = $BaseUrl + ($partesUrl -join '/')
        }
    }

    return $mapa
}

function Executar-Lote-Zips {
    param(
        [PSObject[]]$Itens,
        [string]$PastaDestinoRoms,
        [int]$MaxSimultaneos,
        [string]$NomeLista,
        [string]$RotuloTentativa
    )

    $resultado = [PSCustomObject]@{
        Sucesso    = New-Object System.Collections.Generic.List[string]
        Falhas     = New-Object System.Collections.Generic.List[string]
        ItensFalha = New-Object System.Collections.Generic.List[PSObject]
        Bytes      = New-Object System.Collections.Generic.List[long]
    }

    if (-not $Itens -or $Itens.Count -eq 0) {
        return $resultado
    }

    $bagOk    = [System.Collections.Concurrent.ConcurrentBag[string]]::new()
    $bagErr   = [System.Collections.Concurrent.ConcurrentBag[string]]::new()
    $bagBytes = [System.Collections.Concurrent.ConcurrentBag[long]]::new()
    $filaRoms = [System.Collections.Concurrent.ConcurrentQueue[PSObject]]::new()
    $filaLogs = [System.Collections.Concurrent.ConcurrentQueue[PSObject]]::new()

    foreach ($itemFila in $Itens) {
        $filaRoms.Enqueue($itemFila)
    }

    $total = $Itens.Count
    $pool = [System.Management.Automation.Runspaces.RunspaceFactory]::CreateRunspacePool(1, $MaxSimultaneos)
    $pool.Open()

    $scriptBlock = {
        param($filaRoms, $filaLogs, $zipSucesso, $zipFalhas, $bytesBaixados, $pastaDestinoRoms)

        $itemRom = $null
        while ($filaRoms.TryDequeue([ref]$itemRom)) {
            $romLimpo = $itemRom.RomName
            $arquivoDestino = Join-Path -Path $pastaDestinoRoms -ChildPath $romLimpo

            if (Test-Path -Path $arquivoDestino) {
                $zipSucesso.Add($romLimpo)
                $filaLogs.Enqueue([PSCustomObject]@{
                    Tipo    = "Skip"
                    Arquivo = $romLimpo
                    Msg     = "Already exists, skipping"
                })
                continue
            }

            $filaLogs.Enqueue([PSCustomObject]@{
                Tipo    = "Start"
                Arquivo = $romLimpo
                Msg     = "Downloading ($($itemRom.Origem))..."
            })

            $urlsParaTentar = @($itemRom.PrimaryUrl, $itemRom.FallbackUrl, $itemRom.FallbackUrl2) | Where-Object { -not [string]::IsNullOrWhiteSpace($_) } | Select-Object -Unique
            $baixouComSucesso = $false
            $ultimoErro = ""

            foreach ($urlTentativa in $urlsParaTentar) {
                $resp = $null
                $stream = $null
                $fileStream = $null

                try {
                    $req = [System.Net.HttpWebRequest]::Create($urlTentativa)
                    $req.UserAgent = "Mozilla/5.0"
                    $req.Timeout = 30000
                    $req.ReadWriteTimeout = 30000
                    $resp = $req.GetResponse()
                    $stream = $resp.GetResponseStream()
                    $fileStream = [System.IO.File]::Create($arquivoDestino)
                    $stream.CopyTo($fileStream)
                    $tamanhoArq = $fileStream.Length
                    $fileStream.Close()
                    $stream.Close()
                    $resp.Close()

                    if ($tamanhoArq -le 0) {
                        throw "Empty file (0 bytes)."
                    }

                    $bytesBaixados.Add([long]$tamanhoArq)
                    $zipSucesso.Add($romLimpo)
                    $baixouComSucesso = $true
                    $rotuloFonte = if ($urlTentativa -like "*mame-0.264*") {
                        "0.264"
                    }
                    elseif ($urlTentativa -like "*mame-roms-merged_*") {
                        "merged"
                    }
                    else {
                        "0.260"
                    }
                    $filaLogs.Enqueue([PSCustomObject]@{
                        Tipo    = "Ok"
                        Arquivo = $romLimpo
                        Msg     = "Completed ($rotuloFonte)"
                    })
                    break
                }
                catch {
                    $ultimoErro = $_.Exception.Message
                    if ($fileStream) { $fileStream.Dispose() }
                    if ($stream) { $stream.Dispose() }
                    if ($resp) { $resp.Close() }
                    if (Test-Path -Path $arquivoDestino) {
                        Remove-Item -Path $arquivoDestino -Force -ErrorAction SilentlyContinue
                    }
                }
            }

            if (-not $baixouComSucesso) {
                $zipFalhas.Add($romLimpo)
                $filaLogs.Enqueue([PSCustomObject]@{
                    Tipo    = "Err"
                    Arquivo = $romLimpo
                    Msg     = "Error: $ultimoErro"
                })
            }
        }
    }

    $jobs = for ($i = 0; $i -lt $MaxSimultaneos; $i++) {
        $ps = [powershell]::Create().
            AddScript($scriptBlock).
            AddArgument($filaRoms).
            AddArgument($filaLogs).
            AddArgument($bagOk).
            AddArgument($bagErr).
            AddArgument($bagBytes).
            AddArgument($PastaDestinoRoms)
        $ps.RunspacePool = $pool
        [PSCustomObject]@{
            Pipe   = $ps
            Handle = $ps.BeginInvoke()
        }
    }

    while (-not $filaRoms.IsEmpty -or (@($jobs | Where-Object { -not $_.Handle.IsCompleted }).Count -gt 0)) {
        $sucessoAtual = $bagOk.Count
        $falhasAtual  = $bagErr.Count
        $procAtual    = [Math]::Min($total, ($sucessoAtual + $falhasAtual))

        $itemLog = $null
        while ($filaLogs.TryDequeue([ref]$itemLog)) {
            switch ($itemLog.Tipo) {
                "Start" { Write-Host "[$RotuloTentativa | Success: $sucessoAtual | Failed: $falhasAtual | $procAtual/$total] Downloading: $($itemLog.Arquivo) ($($itemLog.Msg))" -ForegroundColor Cyan }
                "Ok"    { Write-Host "[$RotuloTentativa | Success: $sucessoAtual | Failed: $falhasAtual | $procAtual/$total] Completed: $($itemLog.Arquivo)" -ForegroundColor Green }
                "Skip"  { Write-Host "[$RotuloTentativa | Success: $sucessoAtual | Failed: $falhasAtual | $procAtual/$total] Already exists, skipping: $($itemLog.Arquivo)" -ForegroundColor DarkGray }
                "Err"   { Write-Host "[$RotuloTentativa | Success: $sucessoAtual | Failed: $falhasAtual | $procAtual/$total] $($itemLog.Arquivo) -> $($itemLog.Msg)" -ForegroundColor Red }
            }
        }

        $pct = [math]::Min(100, [int](($procAtual / [Math]::Max(1, $total)) * 100))
        Write-Progress -Activity "$RotuloTentativa - Downloading ZIPs from list '$NomeLista'" -Status "Success: $sucessoAtual | Failed: $falhasAtual | $procAtual/$total ($pct%)" -PercentComplete $pct
        Start-Sleep -Milliseconds 200
    }

    $itemLog = $null
    while ($filaLogs.TryDequeue([ref]$itemLog)) {
        switch ($itemLog.Tipo) {
            "Ok"   { Write-Host "[$RotuloTentativa | Success: $($bagOk.Count) | Failed: $($bagErr.Count)] Completed: $($itemLog.Arquivo)" -ForegroundColor Green }
            "Skip" { Write-Host "[$RotuloTentativa | Success: $($bagOk.Count) | Failed: $($bagErr.Count)] Already exists, skipping: $($itemLog.Arquivo)" -ForegroundColor DarkGray }
            "Err"  { Write-Host "[$RotuloTentativa | Success: $($bagOk.Count) | Failed: $($bagErr.Count)] $($itemLog.Arquivo) -> $($itemLog.Msg)" -ForegroundColor Red }
        }
    }

    Write-Progress -Activity "$RotuloTentativa - Downloading ZIPs from list '$NomeLista'" -Completed

    foreach ($job in $jobs) {
        $job.Pipe.EndInvoke($job.Handle) | Out-Null
        $job.Pipe.Dispose()
    }

    $pool.Close()
    $pool.Dispose()

    foreach ($s in $bagOk.ToArray()) { [void]$resultado.Sucesso.Add($s) }
    foreach ($f in $bagErr.ToArray()) { [void]$resultado.Falhas.Add($f) }
    foreach ($b in $bagBytes.ToArray()) { [void]$resultado.Bytes.Add($b) }

    $mapaFalhas = @{}
    foreach ($nomeFalha in $resultado.Falhas) {
        $mapaFalhas[$nomeFalha.ToLower()] = $true
    }
    foreach ($itemOrig in $Itens) {
        if ($mapaFalhas.ContainsKey($itemOrig.RomName.ToLower())) {
            [void]$resultado.ItensFalha.Add($itemOrig)
        }
    }

    return $resultado
}

function Executar-Lote-Snaps {
    param(
        [PSObject[]]$Itens,
        [string]$PastaDestinoSnaps,
        [int]$MaxSimultaneos,
        [string]$NomeLista,
        [string]$RotuloTentativa
    )

    $resultado = [PSCustomObject]@{
        Sucesso    = New-Object System.Collections.Generic.List[string]
        Falhas     = New-Object System.Collections.Generic.List[string]
        ItensFalha = New-Object System.Collections.Generic.List[PSObject]
        Bytes      = New-Object System.Collections.Generic.List[long]
    }

    if (-not $Itens -or $Itens.Count -eq 0) {
        return $resultado
    }

    $bagOk    = [System.Collections.Concurrent.ConcurrentBag[string]]::new()
    $bagErr   = [System.Collections.Concurrent.ConcurrentBag[string]]::new()
    $bagBytes = [System.Collections.Concurrent.ConcurrentBag[long]]::new()
    $filaSnaps = [System.Collections.Concurrent.ConcurrentQueue[PSObject]]::new()
    $filaLogsSnap = [System.Collections.Concurrent.ConcurrentQueue[PSObject]]::new()

    foreach ($s in $Itens) {
        $filaSnaps.Enqueue($s)
    }

    $totalSnap = $Itens.Count
    $poolSnap = [System.Management.Automation.Runspaces.RunspaceFactory]::CreateRunspacePool(1, $MaxSimultaneos)
    $poolSnap.Open()

    $scriptBlockSnap = {
        param($filaSnaps, $filaLogsSnap, $snapSucesso, $snapFalhas, $bytesBaixados, $pastaDestinoSnaps)

        $itemSnap = $null
        while ($filaSnaps.TryDequeue([ref]$itemSnap)) {
            $nomeMp4 = $itemSnap.FileName
            $destinoSnap = Join-Path -Path $pastaDestinoSnaps -ChildPath $nomeMp4

            if (Test-Path -Path $destinoSnap) {
                $snapSucesso.Add($nomeMp4)
                $filaLogsSnap.Enqueue([PSCustomObject]@{
                    Tipo    = "Skip"
                    Arquivo = $nomeMp4
                    Msg     = "Snap already exists, skipping"
                })
                continue
            }

            $filaLogsSnap.Enqueue([PSCustomObject]@{
                Tipo    = "Start"
                Arquivo = $nomeMp4
                Msg     = "Downloading Video Snap..."
            })

            $baixouSnap = $false
            $ultimoErroSnap = ""

            foreach ($urlSnap in $itemSnap.Urls) {
                $resp = $null
                $stream = $null
                $fileStream = $null

                try {
                    $req = [System.Net.HttpWebRequest]::Create($urlSnap)
                    $req.UserAgent = "Mozilla/5.0"
                    $req.Timeout = 30000
                    $req.ReadWriteTimeout = 30000
                    $resp = $req.GetResponse()
                    $stream = $resp.GetResponseStream()
                    $fileStream = [System.IO.File]::Create($destinoSnap)
                    $stream.CopyTo($fileStream)
                    $tamanhoSnap = $fileStream.Length
                    $fileStream.Close()
                    $stream.Close()
                    $resp.Close()

                    if ($tamanhoSnap -le 0) {
                        throw "Empty file (0 bytes)."
                    }

                    $bytesBaixados.Add([long]$tamanhoSnap)
                    $snapSucesso.Add($nomeMp4)
                    $baixouSnap = $true
                    $filaLogsSnap.Enqueue([PSCustomObject]@{
                        Tipo    = "Ok"
                        Arquivo = $nomeMp4
                        Msg     = "Snap completed"
                    })
                    break
                }
                catch {
                    $ultimoErroSnap = $_.Exception.Message
                    if ($fileStream) { $fileStream.Dispose() }
                    if ($stream) { $stream.Dispose() }
                    if ($resp) { $resp.Close() }
                    if (Test-Path -Path $destinoSnap) {
                        Remove-Item -Path $destinoSnap -Force -ErrorAction SilentlyContinue
                    }
                }
            }

            if (-not $baixouSnap) {
                $snapFalhas.Add($nomeMp4)
                $filaLogsSnap.Enqueue([PSCustomObject]@{
                    Tipo    = "Err"
                    Arquivo = $nomeMp4
                    Msg     = "Error: $ultimoErroSnap"
                })
            }
        }
    }

    $jobsSnap = for ($i = 0; $i -lt $MaxSimultaneos; $i++) {
        $ps = [powershell]::Create().
            AddScript($scriptBlockSnap).
            AddArgument($filaSnaps).
            AddArgument($filaLogsSnap).
            AddArgument($bagOk).
            AddArgument($bagErr).
            AddArgument($bagBytes).
            AddArgument($PastaDestinoSnaps)
        $ps.RunspacePool = $poolSnap
        [PSCustomObject]@{
            Pipe   = $ps
            Handle = $ps.BeginInvoke()
        }
    }

    while (-not $filaSnaps.IsEmpty -or (@($jobsSnap | Where-Object { -not $_.Handle.IsCompleted }).Count -gt 0)) {
        $snapOkAtual  = $bagOk.Count
        $snapErrAtual = $bagErr.Count
        $procSnap     = [Math]::Min($totalSnap, ($snapOkAtual + $snapErrAtual))

        $logSnap = $null
        while ($filaLogsSnap.TryDequeue([ref]$logSnap)) {
            switch ($logSnap.Tipo) {
                "Start" { Write-Host "[$RotuloTentativa | Snap Success: $snapOkAtual | Failed: $snapErrAtual] Downloading: $($logSnap.Arquivo)" -ForegroundColor Cyan }
                "Ok"    { Write-Host "[$RotuloTentativa | Snap Success: $snapOkAtual | Failed: $snapErrAtual] Completed: $($logSnap.Arquivo)" -ForegroundColor Green }
                "Skip"  { Write-Host "[$RotuloTentativa | Snap Success: $snapOkAtual | Failed: $snapErrAtual] Already exists, skipping: $($logSnap.Arquivo)" -ForegroundColor DarkGray }
                "Err"   { Write-Host "[$RotuloTentativa | Snap Success: $snapOkAtual | Failed: $snapErrAtual] $($logSnap.Arquivo) -> $($logSnap.Msg)" -ForegroundColor Red }
            }
        }

        $pctSnap = [math]::Min(100, [int](($procSnap / [Math]::Max(1, $totalSnap)) * 100))
        Write-Progress -Activity "$RotuloTentativa - Downloading Video Snaps from list '$NomeLista'" -Status "Success: $snapOkAtual | Failed: $snapErrAtual | $procSnap/$totalSnap ($pctSnap%)" -PercentComplete $pctSnap
        Start-Sleep -Milliseconds 200
    }

    $logSnap = $null
    while ($filaLogsSnap.TryDequeue([ref]$logSnap)) {
        switch ($logSnap.Tipo) {
            "Ok"   { Write-Host "[$RotuloTentativa | Snap Success: $($bagOk.Count) | Failed: $($bagErr.Count)] Completed: $($logSnap.Arquivo)" -ForegroundColor Green }
            "Skip" { Write-Host "[$RotuloTentativa | Snap Success: $($bagOk.Count) | Failed: $($bagErr.Count)] Already exists, skipping: $($logSnap.Arquivo)" -ForegroundColor DarkGray }
            "Err"  { Write-Host "[$RotuloTentativa | Snap Success: $($bagOk.Count) | Failed: $($bagErr.Count)] $($logSnap.Arquivo) -> $($logSnap.Msg)" -ForegroundColor Red }
        }
    }

    Write-Progress -Activity "$RotuloTentativa - Downloading Video Snaps from list '$NomeLista'" -Completed

    foreach ($js in $jobsSnap) {
        $js.Pipe.EndInvoke($js.Handle) | Out-Null
        $js.Pipe.Dispose()
    }

    $poolSnap.Close()
    $poolSnap.Dispose()

    foreach ($s in $bagOk.ToArray()) { [void]$resultado.Sucesso.Add($s) }
    foreach ($f in $bagErr.ToArray()) { [void]$resultado.Falhas.Add($f) }
    foreach ($b in $bagBytes.ToArray()) { [void]$resultado.Bytes.Add($b) }

    $mapaFalhas = @{}
    foreach ($nomeFalha in $resultado.Falhas) {
        $mapaFalhas[$nomeFalha.ToLower()] = $true
    }
    foreach ($itemOrig in $Itens) {
        if ($mapaFalhas.ContainsKey($itemOrig.FileName.ToLower())) {
            [void]$resultado.ItensFalha.Add($itemOrig)
        }
    }

    return $resultado
}

function Registrar-Log-Cumulativo {
    param(
        [string]$CaminhoLog,
        [string]$ModoEscolha,
        [string]$NomeLista,
        [string]$PastaDestinoRoms,
        [string]$PastaDestinoSnaps,
        [string[]]$ZipOk,
        [string[]]$ZipErr,
        [string[]]$ZipNaoEncontrados,
        [string[]]$SnapOk,
        [string[]]$SnapErr,
        [string[]]$SnapNaoEncontrados,
        [string[]]$ChdOk,
        [string[]]$ChdErr,
        [string[]]$ChdNaoEncontrados,
        [string]$TamanhoTotal,
        [string]$TempoTotal,
        [string]$VelocidadeMedia
    )

    $dataHora = Get-Date -Format "yyyy-MM-dd HH:mm:ss"
    $linhas = New-Object System.Collections.Generic.List[string]

    [void]$linhas.Add("================================================================================")
    [void]$linhas.Add("DATE/TIME         : $dataHora")
    [void]$linhas.Add("MODE              : $ModoEscolha")
    [void]$linhas.Add("LIST              : $NomeLista")
    [void]$linhas.Add("ROMs FOLDER       : $PastaDestinoRoms")
    [void]$linhas.Add("SNAPS FOLDER      : $PastaDestinoSnaps")
    [void]$linhas.Add("SUMMARY           : ZIP Ok=$($ZipOk.Count)/Failed=$($ZipErr.Count)/NotFound=$($ZipNaoEncontrados.Count) | SNAP Ok=$($SnapOk.Count)/Failed=$($SnapErr.Count)/NotFound=$($SnapNaoEncontrados.Count) | CHD Ok=$($ChdOk.Count)/Failed=$($ChdErr.Count)/NotFound=$($ChdNaoEncontrados.Count)")
    [void]$linhas.Add("METRICS           : Size=$TamanhoTotal | Time=$TempoTotal | Speed=$VelocidadeMedia")
    [void]$linhas.Add("--------------------------------------------------------------------------------")

    [void]$linhas.Add("[SUCCESS - ZIPs ($($ZipOk.Count))]")
    if ($ZipOk.Count -gt 0) {
        foreach ($x in ($ZipOk | Sort-Object -Unique)) { [void]$linhas.Add("  + $x") }
    }
    else { [void]$linhas.Add("  (none)") }

    [void]$linhas.Add("[SUCCESS - VIDEO SNAPS MP4 ($($SnapOk.Count))]")
    if ($SnapOk.Count -gt 0) {
        foreach ($x in ($SnapOk | Sort-Object -Unique)) { [void]$linhas.Add("  + $x") }
    }
    else { [void]$linhas.Add("  (none)") }

    [void]$linhas.Add("[SUCCESS - CHDs ($($ChdOk.Count))]")
    if ($ChdOk.Count -gt 0) {
        foreach ($x in ($ChdOk | Sort-Object -Unique)) { [void]$linhas.Add("  + $x") }
    }
    else { [void]$linhas.Add("  (none)") }

    [void]$linhas.Add("[FAILED - ZIPs ($($ZipErr.Count))]")
    if ($ZipErr.Count -gt 0) {
        foreach ($x in ($ZipErr | Sort-Object -Unique)) { [void]$linhas.Add("  ! $x") }
    }
    else { [void]$linhas.Add("  (none)") }

    [void]$linhas.Add("[FAILED - VIDEO SNAPS MP4 ($($SnapErr.Count))]")
    if ($SnapErr.Count -gt 0) {
        foreach ($x in ($SnapErr | Sort-Object -Unique)) { [void]$linhas.Add("  ! $x") }
    }
    else { [void]$linhas.Add("  (none)") }

    [void]$linhas.Add("[FAILED - CHDs ($($ChdErr.Count))]")
    if ($ChdErr.Count -gt 0) {
        foreach ($x in ($ChdErr | Sort-Object -Unique)) { [void]$linhas.Add("  ! $x") }
    }
    else { [void]$linhas.Add("  (none)") }

    [void]$linhas.Add("[NOT FOUND - ZIPs ($($ZipNaoEncontrados.Count))]")
    if ($ZipNaoEncontrados.Count -gt 0) {
        foreach ($x in ($ZipNaoEncontrados | Sort-Object -Unique)) { [void]$linhas.Add("  ? $x") }
    }
    else { [void]$linhas.Add("  (none)") }

    [void]$linhas.Add("[NOT FOUND - VIDEO SNAPS MP4 ($($SnapNaoEncontrados.Count))]")
    if ($SnapNaoEncontrados.Count -gt 0) {
        foreach ($x in ($SnapNaoEncontrados | Sort-Object -Unique)) { [void]$linhas.Add("  ? $x") }
    }
    else { [void]$linhas.Add("  (none)") }

    [void]$linhas.Add("[NOT FOUND - CHDs ($($ChdNaoEncontrados.Count))]")
    if ($ChdNaoEncontrados.Count -gt 0) {
        foreach ($x in ($ChdNaoEncontrados | Sort-Object -Unique)) { [void]$linhas.Add("  ? $x") }
    }
    else { [void]$linhas.Add("  (none)") }

    [void]$linhas.Add("================================================================================`n")

    Add-Content -Path $CaminhoLog -Value ($linhas -join [Environment]::NewLine) -Encoding UTF8
}

$baseDir = if ([string]::IsNullOrWhiteSpace($PSScriptRoot)) { (Get-Location).Path } else { $PSScriptRoot }

$datPath    = Join-Path -Path $baseDir -ChildPath "rebox.dat"
$jsonPath   = Join-Path -Path $baseDir -ChildPath "rebox_romlist.json"
$catverPath = Join-Path -Path $baseDir -ChildPath "catver.ini"
$logPath    = Join-Path -Path $baseDir -ChildPath "historico_downloads.log"

if (-not (Test-Path -Path $datPath)) {
    Encerrar-Script "File 'rebox.dat' not found in '$baseDir'."
    return
}

if (-not (Test-Path -Path $jsonPath)) {
    Encerrar-Script "File 'rebox_romlist.json' not found in '$baseDir'."
    return
}

$jogosDat = Extrair-Jogos-Dat -CaminhoDat $datPath
if (-not $jogosDat -or $jogosDat.Count -eq 0) {
    Encerrar-Script "Could not extract any games from '$datPath'."
    return
}

$jsonData = Get-Content -Path $jsonPath -Raw -Encoding UTF8 | ConvertFrom-Json
$jogosJson = if ($jsonData.games) { @($jsonData.games) } else { @($jsonData) }
$categoriasCatver = Extrair-Categorias-Catver -CaminhoCatver $catverPath

# --- METADATA INDEXING (rebox.dat + rebox_romlist.json + catver.ini) ---
$descricoesPorNome = @{} # "masterwu" -> "Master of Weapon (US)"
$infoClonesPorZip  = @{} # "masterwu.zip" -> @{ Name; Description; CloneOf }
$makersPorNome     = @{} # "masterwu" -> "Taito America"
$boardsPorNome     = @{} # "masterwu" -> "Taito B System"
$categoriasPorNome = @{} # "masterwu" -> "Shooter / Flying Vertical"
$todosNomesBase    = New-Object System.Collections.Generic.HashSet[string]([System.StringComparer]::OrdinalIgnoreCase)

foreach ($game in $jogosDat) {
    $nomeBase = $game.Name.Trim()
    if ([string]::IsNullOrWhiteSpace($nomeBase)) { continue }

    $chaveBase = $nomeBase.ToLower()
    [void]$todosNomesBase.Add($nomeBase)

    if (-not $descricoesPorNome.ContainsKey($chaveBase) -and -not [string]::IsNullOrWhiteSpace($game.Description)) {
        $descricoesPorNome[$chaveBase] = $game.Description
    }

    if (-not $makersPorNome.ContainsKey($chaveBase) -and -not [string]::IsNullOrWhiteSpace($game.Maker)) {
        $makersPorNome[$chaveBase] = $game.Maker.Trim()
    }

    if ($categoriasCatver.ContainsKey($chaveBase) -and -not $categoriasPorNome.ContainsKey($chaveBase)) {
        $categoriasPorNome[$chaveBase] = $categoriasCatver[$chaveBase]
    }

    if ($game.IsClone) {
        $nomeZipClone = if ($nomeBase.ToLower().EndsWith(".zip")) { $nomeBase } else { "$nomeBase.zip" }
        if (-not $infoClonesPorZip.ContainsKey($nomeZipClone.ToLower())) {
            $infoClonesPorZip[$nomeZipClone.ToLower()] = [PSCustomObject]@{
                Name        = $nomeBase
                Description = if ([string]::IsNullOrWhiteSpace($game.Description)) { $nomeBase } else { $game.Description }
                CloneOf     = $game.CloneOf
            }
        }
    }
}

foreach ($jg in $jogosJson) {
    $nomeBase = [string]$jg.name
    if ([string]::IsNullOrWhiteSpace($nomeBase)) { continue }
    $nomeBase = $nomeBase.Trim()
    $chaveBase = $nomeBase.ToLower()

    [void]$todosNomesBase.Add($nomeBase)

    if (-not [string]::IsNullOrWhiteSpace([string]$jg.title)) {
        if (-not $descricoesPorNome.ContainsKey($chaveBase)) {
            $descricoesPorNome[$chaveBase] = ([string]$jg.title).Trim()
        }
    }

    if (-not [string]::IsNullOrWhiteSpace([string]$jg.maker)) {
        $makersPorNome[$chaveBase] = ([string]$jg.maker).Trim()
    }

    if (-not [string]::IsNullOrWhiteSpace([string]$jg.board)) {
        $boardsPorNome[$chaveBase] = ([string]$jg.board).Trim()
    }

    if ($categoriasCatver.ContainsKey($chaveBase)) {
        $categoriasPorNome[$chaveBase] = $categoriasCatver[$chaveBase]
    }

    if (-not [string]::IsNullOrWhiteSpace([string]$jg.parent)) {
        $nomeZipClone = if ($nomeBase.ToLower().EndsWith(".zip")) { $nomeBase } else { "$nomeBase.zip" }
        if (-not $infoClonesPorZip.ContainsKey($nomeZipClone.ToLower())) {
            $descAtual = if ($descricoesPorNome.ContainsKey($chaveBase)) { $descricoesPorNome[$chaveBase] } else { $nomeBase }
            $infoClonesPorZip[$nomeZipClone.ToLower()] = [PSCustomObject]@{
                Name        = $nomeBase
                Description = $descAtual
                CloneOf     = ([string]$jg.parent).Trim()
            }
        }
    }
}

# Cache of remote Archive.org indexes to avoid re-downloading metadata on every loop
$indice260 = $null
$indice264 = $null
$indiceMerged = $null
$mapaChds = $null
$mapaSnapsArcade = $null
$mapaSnapsSq = $null
$maxSimultaneos = 4

while ($true) {
    # --- MAIN MENU ---
    Write-Host "`n=== Download Rebox/MAME Game Collection ===" -ForegroundColor Cyan
    Write-Host "[1] By Manufacturer"
    Write-Host "[2] By Board Type"
    Write-Host "[3] By Category"
    Write-Host "[4] Download all"
    Write-Host "[0] Exit"

    $modoEscolha = ""
    while ($true) {
        $opModo = (Read-Host "`nEnter the number of the desired option").Trim()
        if ($opModo -eq "0") {
            Encerrar-Script "Operation closed."
            return
        }
        elseif ($opModo -eq "1") {
            $modoEscolha = "Manufacturer"
            break
        }
        elseif ($opModo -eq "2") {
            $modoEscolha = "Board"
            break
        }
        elseif ($opModo -eq "3") {
            $modoEscolha = "Category"
            break
        }
        elseif ($opModo -eq "4") {
            $modoEscolha = "All"
            break
        }
        else {
            Write-Host "Invalid option. Enter 1 for Manufacturer, 2 for Board Type, 3 for Category, 4 for Download all, or 0 to exit." -ForegroundColor Yellow
        }
    }

    $nomeLista = ""
    $romsCandidatas = @()

    if ($modoEscolha -eq "All") {
        $todasRoms = New-Object System.Collections.Generic.List[string]
        foreach ($nomeBase in $todosNomesBase) {
            $nomeZip = if ($nomeBase.ToLower().EndsWith(".zip")) { $nomeBase } else { "$nomeBase.zip" }
            $todasRoms.Add($nomeZip)
        }
        $nomeLista = "Download all"
        $romsCandidatas = @($todasRoms | Sort-Object -Unique)

        $jogosPrincipaisLista = @($romsCandidatas | Where-Object { -not $infoClonesPorZip.ContainsKey($_.ToLower()) })
        Write-Host "`n=== GAMES IN LIST '$nomeLista' ($($jogosPrincipaisLista.Count)) ===" -ForegroundColor Cyan
        foreach ($romItem in $jogosPrincipaisLista) {
            Write-Host "  - $(Obter-Nome-Exibicao-Jogo -RomZip $romItem -DescricoesPorNome $descricoesPorNome)" -ForegroundColor White
        }

        $clonesNaLista = @($romsCandidatas | Where-Object { $infoClonesPorZip.ContainsKey($_.ToLower()) })
        $voltarParaListas = $false

        if ($clonesNaLista.Count -gt 0) {
            Write-Host "`nClone files (cloneof=) found in this list ($($clonesNaLista.Count)):" -ForegroundColor Yellow
            foreach ($romClone in $clonesNaLista) {
                $infoC = $infoClonesPorZip[$romClone.ToLower()]
                $paiId = $infoC.CloneOf
                $paiChave = if ($paiId.ToLower().EndsWith(".zip")) { $paiId.Substring(0, $paiId.Length - 4).ToLower() } else { $paiId.ToLower() }
                $paiDesc = if ($descricoesPorNome.ContainsKey($paiChave)) { $descricoesPorNome[$paiChave] } else { "" }

                $textoPai = if (-not [string]::IsNullOrWhiteSpace($paiDesc)) {
                    "$paiId ($paiDesc)"
                }
                else {
                    $paiId
                }

                Write-Host "  - $($infoC.Name) -> $($infoC.Description) | clone of: $textoPai" -ForegroundColor DarkYellow
            }

            Write-Host "[V] Back to main menu" -ForegroundColor DarkCyan
            Write-Host ""
            $baixarClones = $true
            while ($true) {
                $entradaClone = (Read-Host "Do you also want to download clones of these games? (Y/N)").Trim().ToUpper()
                if ($entradaClone -in @("Y", "YES", "S", "SIM")) {
                    $baixarClones = $true
                    break
                }
                elseif ($entradaClone -in @("N", "NO", "NAO", "NÃO")) {
                    $baixarClones = $false
                    break
                }
                elseif ($entradaClone -in @("V", "VOLTAR", "B", "BACK")) {
                    $voltarParaListas = $true
                    break
                }
                else {
                    Write-Host "Invalid answer. Enter 'Y' for Yes, 'N' for No, or 'V' to go back." -ForegroundColor Yellow
                }
            }

            if ($voltarParaListas) {
                Clear-Host
                continue
            }

            if (-not $baixarClones) {
                $antesFiltro = $romsCandidatas.Count
                $romsCandidatas = @($romsCandidatas | Where-Object { -not $infoClonesPorZip.ContainsKey($_.ToLower()) })
                $removidosClone = $antesFiltro - $romsCandidatas.Count
                Write-Host "Skipped $removidosClone clone file(s) (cloneof=)." -ForegroundColor Yellow
            }
        }
        else {
            Write-Host "`nNo clone files (cloneof=) found in this list." -ForegroundColor DarkGray
        }
    }
    else {
        $grupos = @{}

        foreach ($nomeBase in $todosNomesBase) {
            $chaveBase = $nomeBase.ToLower()
            $nomeZip = if ($nomeBase.ToLower().EndsWith(".zip")) { $nomeBase } else { "$nomeBase.zip" }

            if ($modoEscolha -eq "Manufacturer") {
                $valorBruto = if ($makersPorNome.ContainsKey($chaveBase)) { $makersPorNome[$chaveBase] } else { "Unknown" }
                $chaveGrupo = Limpar-Nome-Arquivo -Valor $valorBruto -Padrao "Unknown"
            }
            elseif ($modoEscolha -eq "Board") {
                $valorBruto = if ($boardsPorNome.ContainsKey($chaveBase)) { $boardsPorNome[$chaveBase] } else { "Unknown Board" }
                $chaveGrupo = Limpar-Nome-Arquivo -Valor $valorBruto -Padrao "Unknown Board"
            }
            else {
                $valorBruto = if ($categoriasPorNome.ContainsKey($chaveBase)) { $categoriasPorNome[$chaveBase] } else { "Uncategorized" }
                $chaveGrupo = Limpar-Nome-Categoria -Valor $valorBruto -Padrao "Uncategorized"
            }

            if (-not $grupos.ContainsKey($chaveGrupo)) {
                $grupos[$chaveGrupo] = New-Object System.Collections.Generic.List[string]
            }
            $grupos[$chaveGrupo].Add($nomeZip)
        }

        # --- LIST SELECTION MENU (IN MEMORY) ---
        $listasDisponiveis = New-Object System.Collections.Generic.List[PSObject]

        foreach ($chave in ($grupos.Keys | Sort-Object)) {
            $listasDisponiveis.Add([PSCustomObject]@{
                Nome  = $chave
                Roms  = @($grupos[$chave] | Sort-Object -Unique)
            })
        }

        if ($listasDisponiveis.Count -eq 0) {
            Encerrar-Script "No lists found."
            return
        }

        $voltarAoMenuModo = $false

        while ($true) {
            Write-Host "`n=== AVAILABLE LISTS ($modoEscolha) ===" -ForegroundColor Cyan

            for ($i = 0; $i -lt $listasDisponiveis.Count; $i++) {
                Write-Host "[$($i + 1)] $($listasDisponiveis[$i].Nome)"
            }
            Write-Host "[V] Back to previous menu" -ForegroundColor DarkCyan
            Write-Host "[0] Exit"

            $voltarMenuAnterior = $false
            $listaSelecionada = $null

            while ($true) {
                $escolha = (Read-Host "`nEnter the number of the list you want to download, 'V' to go back, or '0' to exit").Trim()
                if ($escolha -eq "0") {
                    Encerrar-Script "Operation closed."
                    return
                }
                elseif ($escolha -in @("V", "VOLTAR", "B", "BACK")) {
                    $voltarMenuAnterior = $true
                    break
                }
                elseif (($escolha -as [int]) -and [int]$escolha -ge 1 -and [int]$escolha -le $listasDisponiveis.Count) {
                    $listaSelecionada = $listasDisponiveis[[int]$escolha - 1]
                    break
                }
                else {
                    Write-Host "Invalid option. Enter a list number, 'V' to go back to the previous menu, or '0' to exit." -ForegroundColor Yellow
                }
            }

            if ($voltarMenuAnterior) {
                $voltarAoMenuModo = $true
                break
            }

            $nomeLista = $listaSelecionada.Nome
            $romsCandidatas = @($listaSelecionada.Roms)

            $jogosPrincipaisLista = @($romsCandidatas | Where-Object { -not $infoClonesPorZip.ContainsKey($_.ToLower()) })
            Write-Host "`n=== GAMES IN LIST '$nomeLista' ($($jogosPrincipaisLista.Count)) ===" -ForegroundColor Cyan
            foreach ($romItem in $jogosPrincipaisLista) {
                Write-Host "  - $(Obter-Nome-Exibicao-Jogo -RomZip $romItem -DescricoesPorNome $descricoesPorNome)" -ForegroundColor White
            }

            # --- QUESTION ABOUT CLONE FILES (cloneof=) WITH DETAILS ---
            $clonesNaLista = @($romsCandidatas | Where-Object { $infoClonesPorZip.ContainsKey($_.ToLower()) })
            $voltarParaListas = $false

            if ($clonesNaLista.Count -gt 0) {
                Write-Host "`nClone files (cloneof=) found in this list ($($clonesNaLista.Count)):" -ForegroundColor Yellow
                foreach ($romClone in $clonesNaLista) {
                    $infoC = $infoClonesPorZip[$romClone.ToLower()]
                    $paiId = $infoC.CloneOf
                    $paiChave = if ($paiId.ToLower().EndsWith(".zip")) { $paiId.Substring(0, $paiId.Length - 4).ToLower() } else { $paiId.ToLower() }
                    $paiDesc = if ($descricoesPorNome.ContainsKey($paiChave)) { $descricoesPorNome[$paiChave] } else { "" }

                    $textoPai = if (-not [string]::IsNullOrWhiteSpace($paiDesc)) {
                        "$paiId ($paiDesc)"
                    }
                    else {
                        $paiId
                    }

                    Write-Host "  - $($infoC.Name) -> $($infoC.Description) | clone of: $textoPai" -ForegroundColor DarkYellow
                }

                Write-Host "[V] Back to list menu" -ForegroundColor DarkCyan
                Write-Host ""
                $baixarClones = $true
                while ($true) {
                    $entradaClone = (Read-Host "Do you also want to download clones of these games? (Y/N)").Trim().ToUpper()
                    if ($entradaClone -in @("Y", "YES", "S", "SIM")) {
                        $baixarClones = $true
                        break
                    }
                    elseif ($entradaClone -in @("N", "NO", "NAO", "NÃO")) {
                        $baixarClones = $false
                        break
                    }
                    elseif ($entradaClone -in @("V", "VOLTAR", "B", "BACK")) {
                        $voltarParaListas = $true
                        break
                    }
                    else {
                        Write-Host "Invalid answer. Enter 'Y' for Yes, 'N' for No, or 'V' to go back." -ForegroundColor Yellow
                    }
                }

                if ($voltarParaListas) {
                    Clear-Host
                    continue
                }

                if (-not $baixarClones) {
                    $antesFiltro = $romsCandidatas.Count
                    $romsCandidatas = @($romsCandidatas | Where-Object { -not $infoClonesPorZip.ContainsKey($_.ToLower()) })
                    $removidosClone = $antesFiltro - $romsCandidatas.Count
                    Write-Host "Skipped $removidosClone clone file(s) (cloneof=)." -ForegroundColor Yellow
                }
            }
            else {
                Write-Host "`nNo clone files (cloneof=) found in this list." -ForegroundColor DarkGray
            }

            break
        }

        if ($voltarAoMenuModo) {
            Clear-Host
            continue
        }
    }

    $pastaDestinoRoms  = Join-Path -Path $baseDir -ChildPath "rebox\roms"
    $pastaDestinoSnaps = Join-Path -Path $baseDir -ChildPath "rebox\video"

    # Final report variables and current run metrics
    $zipSucesso       = New-Object System.Collections.Generic.List[string]
    $zipFalhas        = New-Object System.Collections.Generic.List[string]
    $zipNaoAchados    = New-Object System.Collections.Generic.List[string]
    $chdSucesso       = [System.Collections.Concurrent.ConcurrentBag[string]]::new()
    $chdFalhas        = [System.Collections.Concurrent.ConcurrentBag[string]]::new()
    $chdNaoAchados    = New-Object System.Collections.Generic.List[string]
    $snapSucesso      = New-Object System.Collections.Generic.List[string]
    $snapFalhas       = New-Object System.Collections.Generic.List[string]
    $snapNaoAchados   = New-Object System.Collections.Generic.List[string]
    $bytesBaixados    = [System.Collections.Concurrent.ConcurrentBag[long]]::new()
    $cronometro       = [System.Diagnostics.Stopwatch]::New()

    # --- FILTERING BY ARCHIVE.ORG INDEXES (0.260 PRIMARY + 0.264 FALLBACK 1 + MERGED FALLBACK 2) ---
    $romItemId260 = "mame-0.260-roms-non-merged"
    $romPrefix260 = "MAME 0.260 ROMs (non-merged)/MAME 0.260 ROMs (non-merged)/"
    $baseUrl260   = "https://archive.org/download/mame-0.260-roms-non-merged/MAME%200.260%20ROMs%20%28non-merged%29/MAME%200.260%20ROMs%20%28non-merged%29/"

    $romItemId264 = "mame-0.264-roms-non-merged"
    $romPrefix264 = "MAME 0.264 ROMs (non-merged)/"
    $baseUrl264   = "https://archive.org/download/mame-0.264-roms-non-merged/MAME%200.264%20ROMs%20%28non-merged%29/"

    $romItemIdMerged = "mame-roms-merged_"
    $romPrefixMerged = "MAME ROMs (merged)/"
    $baseUrlMerged   = "https://archive.org/download/mame-roms-merged_/MAME%20ROMs%20%28merged%29/"

    $indice260Falhou    = $false
    $indice264Falhou    = $false
    $indiceMergedFalhou = $false

    if ($null -eq $indice260) {
        Write-Host "`nQuerying file index in '$romItemId260'..." -ForegroundColor Cyan
        try {
            $indice260 = Carregar-Indice-Pacote-Archive -ItemId $romItemId260 -PrefixoEsperado $romPrefix260
            Write-Host "Index 0.260 loaded: $($indice260.Count) files." -ForegroundColor DarkCyan
        }
        catch {
            $indice260Falhou = $true
            Write-Host "Warning: could not load MAME 0.260 index ($($_.Exception.Message))." -ForegroundColor Yellow
        }
    }

    if ($null -eq $indice264) {
        Write-Host "Querying fallback 1 index in '$romItemId264'..." -ForegroundColor Cyan
        try {
            $indice264 = Carregar-Indice-Pacote-Archive -ItemId $romItemId264 -PrefixoEsperado $romPrefix264
            Write-Host "Index 0.264 loaded: $($indice264.Count) files." -ForegroundColor DarkCyan
        }
        catch {
            $indice264Falhou = $true
            Write-Host "Warning: could not load MAME 0.264 index ($($_.Exception.Message))." -ForegroundColor Yellow
        }
    }

    if ($null -eq $indiceMerged) {
        Write-Host "Querying fallback 2 index in '$romItemIdMerged'..." -ForegroundColor Cyan
        try {
            $indiceMerged = Carregar-Indice-Pacote-Archive -ItemId $romItemIdMerged -PrefixoEsperado $romPrefixMerged
            Write-Host "Merged index loaded: $($indiceMerged.Count) files." -ForegroundColor DarkCyan
        }
        catch {
            $indiceMergedFalhou = $true
            Write-Host "Warning: could not load merged index ($($_.Exception.Message))." -ForegroundColor Yellow
        }
    }

    $filaDownloadRoms = New-Object System.Collections.Generic.List[PSObject]
    $naoEncontradosNoIndice = 0
    $usandoFallback264 = 0
    $usandoFallbackMerged = 0

    foreach ($rom in $romsCandidatas) {
        $existe260    = ($null -ne $indice260 -and $indice260.Contains($rom))
        $existe264    = ($null -ne $indice264 -and $indice264.Contains($rom))
        $existeMerged = ($null -ne $indiceMerged -and $indiceMerged.Contains($rom))

        if ($existe260) {
            $filaDownloadRoms.Add([PSCustomObject]@{
                RomName      = $rom
                PrimaryUrl   = ($baseUrl260 + [uri]::EscapeDataString($rom))
                FallbackUrl  = ($baseUrl264 + [uri]::EscapeDataString($rom))
                FallbackUrl2 = ($baseUrlMerged + [uri]::EscapeDataString($rom))
                Origem       = "0.260"
            })
        }
        elseif ($existe264) {
            $usandoFallback264++
            $filaDownloadRoms.Add([PSCustomObject]@{
                RomName      = $rom
                PrimaryUrl   = ($baseUrl264 + [uri]::EscapeDataString($rom))
                FallbackUrl  = ($baseUrl260 + [uri]::EscapeDataString($rom))
                FallbackUrl2 = ($baseUrlMerged + [uri]::EscapeDataString($rom))
                Origem       = "0.264"
            })
        }
        elseif ($existeMerged) {
            $usandoFallbackMerged++
            $filaDownloadRoms.Add([PSCustomObject]@{
                RomName      = $rom
                PrimaryUrl   = ($baseUrlMerged + [uri]::EscapeDataString($rom))
                FallbackUrl  = ($baseUrl260 + [uri]::EscapeDataString($rom))
                FallbackUrl2 = ($baseUrl264 + [uri]::EscapeDataString($rom))
                Origem       = "merged"
            })
        }
        elseif ($indice260Falhou -and $indice264Falhou -and $indiceMergedFalhou) {
            $filaDownloadRoms.Add([PSCustomObject]@{
                RomName      = $rom
                PrimaryUrl   = ($baseUrl260 + [uri]::EscapeDataString($rom))
                FallbackUrl  = ($baseUrl264 + [uri]::EscapeDataString($rom))
                FallbackUrl2 = ($baseUrlMerged + [uri]::EscapeDataString($rom))
                Origem       = "0.260->0.264->merged"
            })
        }
        else {
            $naoEncontradosNoIndice++
            [void]$zipNaoAchados.Add($rom)
        }
    }

    if ($usandoFallback264 -gt 0) {
        Write-Host "Found $usandoFallback264 file(s) in MAME 0.264 package (fallback 1)." -ForegroundColor DarkCyan
    }

    if ($usandoFallbackMerged -gt 0) {
        Write-Host "Found $usandoFallbackMerged file(s) in MAME merged package (fallback 2)." -ForegroundColor DarkCyan
    }

    if ($naoEncontradosNoIndice -gt 0) {
        Write-Host "Skipped $naoEncontradosNoIndice file(s) not found in the 0.260, 0.264, or merged Archive.org packages." -ForegroundColor Yellow
    }

    $jogosPrincipaisDownload = @($filaDownloadRoms | Where-Object { -not $infoClonesPorZip.ContainsKey($_.RomName.ToLower()) })
    Write-Host "`nGames selected for download ($($jogosPrincipaisDownload.Count)):" -ForegroundColor Green
    foreach ($itemBaixar in $jogosPrincipaisDownload) {
        Write-Host "  - $(Obter-Nome-Exibicao-Jogo -RomZip $itemBaixar.RomName -DescricoesPorNome $descricoesPorNome)" -ForegroundColor Green
    }

    $total = $filaDownloadRoms.Count

    $cronometro.Start()

    if ($total -gt 0) {
        if (-not (Test-Path -Path $pastaDestinoRoms)) {
            New-Item -Path $pastaDestinoRoms -ItemType Directory -Force | Out-Null
        }

        Write-Host "`nStarting parallel download ($maxSimultaneos concurrent) of $total files from list '$nomeLista' to '$pastaDestinoRoms'..." -ForegroundColor Green

        $resZip = Executar-Lote-Zips -Itens @($filaDownloadRoms) -PastaDestinoRoms $pastaDestinoRoms -MaxSimultaneos $maxSimultaneos -NomeLista $nomeLista -RotuloTentativa "Attempt 1"
        foreach ($s in $resZip.Sucesso) { [void]$zipSucesso.Add($s) }
        foreach ($b in $resZip.Bytes) { $bytesBaixados.Add($b) }

        if ($resZip.ItensFalha.Count -gt 0) {
            Write-Host "`nWaiting 3s and retrying $($resZip.ItensFalha.Count) failed ZIP file(s)..." -ForegroundColor Yellow
            Start-Sleep -Seconds 3
            $retryZip = Executar-Lote-Zips -Itens @($resZip.ItensFalha) -PastaDestinoRoms $pastaDestinoRoms -MaxSimultaneos $maxSimultaneos -NomeLista $nomeLista -RotuloTentativa "Retry"
            foreach ($s in $retryZip.Sucesso) {
                if (-not $zipSucesso.Contains($s)) { [void]$zipSucesso.Add($s) }
            }
            foreach ($b in $retryZip.Bytes) { $bytesBaixados.Add($b) }
            foreach ($f in $retryZip.Falhas) { [void]$zipFalhas.Add($f) }
        }
    }
    else {
        Write-Host "`nNo ZIP files from list '$nomeLista' were found in the 0.260, 0.264, and merged packages." -ForegroundColor Yellow
    }

    $cronometro.Stop()

    # --- QUESTION ABOUT VIDEO SNAPS (.mp4) FOR DOWNLOADED GAMES ---
    Write-Host ""
    $respostaSnaps = ""
    while ($true) {
        $entradaSnaps = (Read-Host "Do you want to download Video Snaps for the games? (Y/N)").Trim().ToUpper()
        if ($entradaSnaps -in @("Y", "YES", "S", "SIM")) {
            $respostaSnaps = "S"
            break
        }
        elseif ($entradaSnaps -in @("N", "NO", "NAO", "NÃO")) {
            $respostaSnaps = "N"
            break
        }
        else {
            Write-Host "Invalid answer. Enter 'Y' for Yes or 'N' for No." -ForegroundColor Yellow
        }
    }

    if ($respostaSnaps -eq "N") {
        Write-Host "Video Snaps download step skipped by user." -ForegroundColor Yellow
    }
    else {
        $cronometro.Start()

        $zipsAlvoSnaps = @($zipSucesso | Sort-Object -Unique)
        if ($zipsAlvoSnaps.Count -eq 0) {
            Write-Host "No downloaded/available games to search for Video Snaps." -ForegroundColor Yellow
        }
        else {
            if (-not (Test-Path -Path $pastaDestinoSnaps)) {
                New-Item -Path $pastaDestinoSnaps -ItemType Directory -Force | Out-Null
            }

            Write-Host "`nQuerying Video Snaps (.mp4) indexes..." -ForegroundColor Cyan

            $snapItemIdArcade = "mamearcade-video-snaps"
            $snapBaseArcade   = "https://archive.org/download/mamearcade-video-snaps/"

            $snapItemIdSq = "mame-video-snaps-sq"
            $snapBaseSq   = "https://archive.org/download/mame-video-snaps-sq/MAME%20Video%20Snaps%20SQ/"
            $snapPrefixSq = "MAME Video Snaps SQ/"

            if ($null -eq $mapaSnapsArcade) {
                try {
                    $mapaSnapsArcade = Carregar-Indice-Video-Snaps -ItemId $snapItemIdArcade -BaseUrl $snapBaseArcade -PrefixoEsperado ""
                    Write-Host "Index loaded from '$snapItemIdArcade' ($($mapaSnapsArcade.Count) .mp4)." -ForegroundColor DarkCyan
                }
                catch {
                    $mapaSnapsArcade = @{}
                    Write-Host "Warning: could not query metadata from '$snapItemIdArcade': $($_.Exception.Message)" -ForegroundColor Yellow
                }
            }

            if ($null -eq $mapaSnapsSq) {
                try {
                    $mapaSnapsSq = Carregar-Indice-Video-Snaps -ItemId $snapItemIdSq -BaseUrl $snapBaseSq -PrefixoEsperado $snapPrefixSq
                    Write-Host "Index loaded from '$snapItemIdSq' ($($mapaSnapsSq.Count) .mp4)." -ForegroundColor DarkCyan
                }
                catch {
                    $mapaSnapsSq = @{}
                    Write-Host "Warning: could not query metadata from '$snapItemIdSq': $($_.Exception.Message)" -ForegroundColor Yellow
                }
            }

            $snapsEncontrados = New-Object System.Collections.Generic.List[PSObject]
            $snapsNaoEncontrados = 0

            foreach ($zipArq in $zipsAlvoSnaps) {
                $baseNome = [System.IO.Path]::GetFileNameWithoutExtension($zipArq)
                if ([string]::IsNullOrWhiteSpace($baseNome)) { continue }

                $nomeMp4 = "$baseNome.mp4"
                $chaveMp4 = $nomeMp4.ToLower()

                $urlsSnap = New-Object System.Collections.Generic.List[string]
                if ($mapaSnapsArcade.ContainsKey($chaveMp4)) {
                    $urlsSnap.Add($mapaSnapsArcade[$chaveMp4])
                }
                if ($mapaSnapsSq.ContainsKey($chaveMp4)) {
                    $urlSq = $mapaSnapsSq[$chaveMp4]
                    if (-not $urlsSnap.Contains($urlSq)) {
                        $urlsSnap.Add($urlSq)
                    }
                }

                # Direct fallback if any of the indexes failed to load
                if ($urlsSnap.Count -eq 0 -and ($mapaSnapsArcade.Count -eq 0 -or $mapaSnapsSq.Count -eq 0)) {
                    $escapedMp4 = [uri]::EscapeDataString($nomeMp4)
                    if ($mapaSnapsArcade.Count -eq 0) { $urlsSnap.Add($snapBaseArcade + $escapedMp4) }
                    if ($mapaSnapsSq.Count -eq 0) { $urlsSnap.Add($snapBaseSq + $escapedMp4) }
                }

                if ($urlsSnap.Count -gt 0) {
                    $snapsEncontrados.Add([PSCustomObject]@{
                        FileName = $nomeMp4
                        Urls     = @($urlsSnap)
                    })
                }
                else {
                    $snapsNaoEncontrados++
                    [void]$snapNaoAchados.Add($nomeMp4)
                }
            }

            if ($snapsNaoEncontrados -gt 0) {
                Write-Host "Skipped $snapsNaoEncontrados Video Snap(s) (.mp4) not found in configured addresses." -ForegroundColor Yellow
            }

            if ($snapsEncontrados.Count -eq 0) {
                Write-Host "No Video Snap (.mp4) found for the downloaded games." -ForegroundColor Yellow
            }
            else {
                Write-Host "Found $($snapsEncontrados.Count) Video Snap(s) (.mp4) to download to '$pastaDestinoSnaps'." -ForegroundColor Green

                $resSnap = Executar-Lote-Snaps -Itens @($snapsEncontrados) -PastaDestinoSnaps $pastaDestinoSnaps -MaxSimultaneos $maxSimultaneos -NomeLista $nomeLista -RotuloTentativa "Attempt 1"
                foreach ($s in $resSnap.Sucesso) {
                    if (-not $snapSucesso.Contains($s)) { [void]$snapSucesso.Add($s) }
                }
                foreach ($b in $resSnap.Bytes) { $bytesBaixados.Add($b) }

                if ($resSnap.ItensFalha.Count -gt 0) {
                    Write-Host "`nWaiting 3s and retrying $($resSnap.ItensFalha.Count) failed Video Snap(s)..." -ForegroundColor Yellow
                    Start-Sleep -Seconds 3
                    $retrySnap = Executar-Lote-Snaps -Itens @($resSnap.ItensFalha) -PastaDestinoSnaps $pastaDestinoSnaps -MaxSimultaneos $maxSimultaneos -NomeLista $nomeLista -RotuloTentativa "Retry"
                    foreach ($s in $retrySnap.Sucesso) {
                        if (-not $snapSucesso.Contains($s)) { [void]$snapSucesso.Add($s) }
                    }
                    foreach ($b in $retrySnap.Bytes) { $bytesBaixados.Add($b) }
                    foreach ($f in $retrySnap.Falhas) {
                        if (-not $snapFalhas.Contains($f)) { [void]$snapFalhas.Add($f) }
                    }
                }
            }
        }

        $cronometro.Stop()
    }

    # --- QUESTION BEFORE CHECKING AND DOWNLOADING CHDs ---
    Write-Host ""
    $respostaChd = ""
    while ($true) {
        $entradaChd = (Read-Host "Do you want to download the corresponding CHD files for the ROMs? (Y/N)").Trim().ToUpper()
        if ($entradaChd -in @("Y", "YES", "S", "SIM")) {
            $respostaChd = "S"
            break
        }
        elseif ($entradaChd -in @("N", "NO", "NAO", "NÃO")) {
            $respostaChd = "N"
            break
        }
        else {
            Write-Host "Invalid answer. Enter 'Y' for Yes or 'N' for No." -ForegroundColor Yellow
        }
    }

    if ($respostaChd -eq "N") {
        Write-Host "CHD download step skipped by user." -ForegroundColor Yellow
    }
    else {
        $cronometro.Start()

        Write-Host "`nChecking CHD folders matching downloaded ZIPs..." -ForegroundColor Cyan

        if ($null -eq $mapaChds) {
            $chdColecoes = @(
                @{
                    ItemId  = "mame-chd-collection_01"
                    BaseUrl = "https://archive.org/download/mame-chd-collection_01/MAME%20CHDs%20%28merged%29/"
                    Prefix  = "MAME CHDs (merged)/"
                },
                @{
                    ItemId  = "mame-chd-collection_02"
                    BaseUrl = "https://archive.org/download/mame-chd-collection_02/MAME%20CHDs%20%28merged%29/"
                    Prefix  = "MAME CHDs (merged)/"
                }
            )

            $mapaChds = @{}

            foreach ($col in $chdColecoes) {
                try {
                    $metaUrl = "https://archive.org/metadata/$($col.ItemId)"
                    $meta = Invoke-RestMethod -Uri $metaUrl -Headers @{ "User-Agent" = "Mozilla/5.0" } -TimeoutSec 25 -ErrorAction Stop

                    foreach ($arq in $meta.files) {
                        if ([string]::IsNullOrWhiteSpace($arq.name)) { continue }
                        if ($arq.name.StartsWith($col.Prefix)) {
                            $relPath = $arq.name.Substring($col.Prefix.Length)
                            if ($relPath -match '^([^/]+)/(.+)$') {
                                $pastaRom = $matches[1].ToLower()
                                $nomeArqChd = Split-Path -Path $matches[2] -Leaf

                                if (-not $mapaChds.ContainsKey($pastaRom)) {
                                    $mapaChds[$pastaRom] = New-Object System.Collections.Generic.List[PSObject]
                                }

                                $partesUrl = ($relPath -split '/') | ForEach-Object { [uri]::EscapeDataString($_) }
                                $urlCompleta = $col.BaseUrl + ($partesUrl -join '/')

                                $mapaChds[$pastaRom].Add([PSCustomObject]@{
                                    Url       = $urlCompleta
                                    FileName  = $nomeArqChd
                                    RomFolder = $matches[1]
                                })
                            }
                        }
                    }
                    Write-Host "Index loaded from '$($col.ItemId)'." -ForegroundColor DarkCyan
                }
                catch {
                    Write-Host "Warning: could not query metadata from '$($col.ItemId)': $($_.Exception.Message)" -ForegroundColor Yellow
                }
            }
        }

        $zipsBaixados = @(Get-ChildItem -Path $pastaDestinoRoms -Filter "*.zip" -File -ErrorAction SilentlyContinue)
        $chdsEncontrados = New-Object System.Collections.Generic.List[PSObject]

        foreach ($zip in $zipsBaixados) {
            $nomeSemExt = $zip.BaseName.ToLower()
            if ($mapaChds.ContainsKey($nomeSemExt)) {
                foreach ($itemChd in $mapaChds[$nomeSemExt]) {
                    $chdsEncontrados.Add([PSCustomObject]@{
                        Url       = $itemChd.Url
                        FileName  = $itemChd.FileName
                        RomFolder = $zip.BaseName
                    })
                }
            }
            elseif ($zipSucesso.Contains($zip.Name)) {
                [void]$chdNaoAchados.Add("$($zip.BaseName)/*.chd")
            }
        }

        if ($chdsEncontrados.Count -eq 0) {
            Write-Host "No CHD folder found for the downloaded ZIPs in '$pastaDestinoRoms'." -ForegroundColor Yellow
        }
        else {
            Write-Host "Found $($chdsEncontrados.Count) CHD file(s) to download to '$pastaDestinoRoms\<zip_name>'." -ForegroundColor Green

            $filaChds = [System.Collections.Concurrent.ConcurrentQueue[PSObject]]::new()
            foreach ($c in $chdsEncontrados) {
                $filaChds.Enqueue($c)
            }

            $filaLogsChd = [System.Collections.Concurrent.ConcurrentQueue[PSObject]]::new()
            $totalChd = $chdsEncontrados.Count

            $poolChd = [System.Management.Automation.Runspaces.RunspaceFactory]::CreateRunspacePool(1, $maxSimultaneos)
            $poolChd.Open()

            $scriptBlockChd = {
                param($filaChds, $filaLogsChd, $chdSucesso, $chdFalhas, $bytesBaixados, $pastaDestinoRoms)

                $item = $null
                while ($filaChds.TryDequeue([ref]$item)) {
                    $rotuloChd = "$($item.RomFolder)/$($item.FileName)"
                    $subRom = Join-Path -Path $pastaDestinoRoms -ChildPath $item.RomFolder
                    $destinoChd = Join-Path -Path $subRom -ChildPath $item.FileName

                    $jaExisteValido = $false
                    if (Test-Path -LiteralPath $destinoChd -PathType Leaf) {
                        $infoArq = Get-Item -LiteralPath $destinoChd -ErrorAction SilentlyContinue
                        if ($null -ne $infoArq -and $infoArq.Length -gt 0) {
                            $jaExisteValido = $true
                        }
                    }

                    if ($jaExisteValido) {
                        $chdSucesso.Add($rotuloChd)
                        $filaLogsChd.Enqueue([PSCustomObject]@{
                            Tipo    = "Skip"
                            Arquivo = $rotuloChd
                            Msg     = "CHD already exists, skipping"
                        })
                        continue
                    }

                    if (-not (Test-Path -LiteralPath $subRom -PathType Container)) {
                        New-Item -Path $subRom -ItemType Directory -Force | Out-Null
                    }

                    $filaLogsChd.Enqueue([PSCustomObject]@{
                        Tipo    = "Start"
                        Arquivo = $rotuloChd
                        Msg     = "Downloading CHD..."
                    })

                    $resp = $null
                    $stream = $null
                    $fileStream = $null

                    try {
                        $req = [System.Net.HttpWebRequest]::Create($item.Url)
                        $req.UserAgent = "Mozilla/5.0"
                        $req.Timeout = 30000
                        $req.ReadWriteTimeout = 30000
                        $resp = $req.GetResponse()
                        $stream = $resp.GetResponseStream()
                        $fileStream = [System.IO.File]::Create($destinoChd)
                        $stream.CopyTo($fileStream)
                        $tamanhoChd = $fileStream.Length
                        $fileStream.Close()
                        $stream.Close()
                        $resp.Close()

                        if ($tamanhoChd -le 0) {
                            throw "Empty CHD file (0 bytes)."
                        }

                        $bytesBaixados.Add([long]$tamanhoChd)
                        $chdSucesso.Add($rotuloChd)
                        $filaLogsChd.Enqueue([PSCustomObject]@{
                            Tipo    = "Ok"
                            Arquivo = $rotuloChd
                            Msg     = "CHD completed"
                        })
                    }
                    catch {
                        if ($fileStream) { $fileStream.Dispose() }
                        if ($stream) { $stream.Dispose() }
                        if ($resp) { $resp.Close() }
                        if (Test-Path -LiteralPath $destinoChd) {
                            Remove-Item -LiteralPath $destinoChd -Force -ErrorAction SilentlyContinue
                        }
                        $chdFalhas.Add($rotuloChd)
                        $filaLogsChd.Enqueue([PSCustomObject]@{
                            Tipo    = "Err"
                            Arquivo = $rotuloChd
                            Msg     = "Error: $($_.Exception.Message)"
                        })
                    }
                }
            }

            $jobsChd = for ($i = 0; $i -lt $maxSimultaneos; $i++) {
                $ps = [powershell]::Create().
                    AddScript($scriptBlockChd).
                    AddArgument($filaChds).
                    AddArgument($filaLogsChd).
                    AddArgument($chdSucesso).
                    AddArgument($chdFalhas).
                    AddArgument($bytesBaixados).
                    AddArgument($pastaDestinoRoms)
                $ps.RunspacePool = $poolChd
                [PSCustomObject]@{
                    Pipe   = $ps
                    Handle = $ps.BeginInvoke()
                }
            }

            while (-not $filaChds.IsEmpty -or (@($jobsChd | Where-Object { -not $_.Handle.IsCompleted }).Count -gt 0)) {
                $chdOkAtual  = $chdSucesso.Count
                $chdErrAtual = $chdFalhas.Count
                $procChd     = [Math]::Min($totalChd, ($chdOkAtual + $chdErrAtual))

                $logChd = $null
                while ($filaLogsChd.TryDequeue([ref]$logChd)) {
                    switch ($logChd.Tipo) {
                        "Start" { Write-Host "[CHD Success: $chdOkAtual | Failed: $chdErrAtual] Downloading: $($logChd.Arquivo)" -ForegroundColor Cyan }
                        "Ok"    { Write-Host "[CHD Success: $chdOkAtual | Failed: $chdErrAtual] Completed: $($logChd.Arquivo)" -ForegroundColor Green }
                        "Skip"  { Write-Host "[CHD Success: $chdOkAtual | Failed: $chdErrAtual] Already exists, skipping: $($logChd.Arquivo)" -ForegroundColor DarkGray }
                        "Err"   { Write-Host "[CHD Success: $chdOkAtual | Failed: $chdErrAtual] $($logChd.Arquivo) -> $($logChd.Msg)" -ForegroundColor Red }
                    }
                }

                $pctChd = [math]::Min(100, [int](($procChd / [Math]::Max(1, $totalChd)) * 100))
                Write-Progress -Activity "Downloading CHDs from list '$nomeLista'" -Status "Success: $chdOkAtual | Failed: $chdErrAtual | $procChd/$totalChd ($pctChd%)" -PercentComplete $pctChd
                Start-Sleep -Milliseconds 200
            }

            $logChd = $null
            while ($filaLogsChd.TryDequeue([ref]$logChd)) {
                switch ($logChd.Tipo) {
                    "Ok"   { Write-Host "[CHD Success: $($chdSucesso.Count) | Failed: $($chdFalhas.Count)] Completed: $($logChd.Arquivo)" -ForegroundColor Green }
                    "Skip" { Write-Host "[CHD Success: $($chdSucesso.Count) | Failed: $($chdFalhas.Count)] Already exists, skipping: $($logChd.Arquivo)" -ForegroundColor DarkGray }
                    "Err"  { Write-Host "[CHD Success: $($chdSucesso.Count) | Failed: $($chdFalhas.Count)] $($logChd.Arquivo) -> $($logChd.Msg)" -ForegroundColor Red }
                }
            }

            Write-Progress -Activity "Downloading CHDs from list '$nomeLista'" -Completed

            foreach ($j in $jobsChd) {
                $j.Pipe.EndInvoke($j.Handle) | Out-Null
                $j.Pipe.Dispose()
            }

            $poolChd.Close()
            $poolChd.Dispose()
        }

        $cronometro.Stop()
    }

    # --- FINAL REPORT CALCULATIONS ---
    $totalZipOk    = $zipSucesso.Count
    $totalZipErr   = $zipFalhas.Count
    $totalSnapOk   = $snapSucesso.Count
    $totalSnapErr  = $snapFalhas.Count
    $totalChdOk    = $chdSucesso.Count
    $totalChdErr   = $chdFalhas.Count
    $totalGeralOk  = $totalZipOk + $totalSnapOk + $totalChdOk
    $totalGeralErr = $totalZipErr + $totalSnapErr + $totalChdErr

    $somaBytes = [long]0
    foreach ($b in $bytesBaixados.ToArray()) {
        $somaBytes += $b
    }

    $tempoDecorrido = $cronometro.Elapsed
    $segundosTotais = [Math]::Max(0.001, $tempoDecorrido.TotalSeconds)
    $bytesPorSegundo = $somaBytes / $segundosTotais

    $velocidadeFormatada = if ($bytesPorSegundo -ge 1MB) {
        ("{0:N2} MB/s" -f ($bytesPorSegundo / 1MB))
    }
    else {
        ("{0:N2} KB/s" -f ($bytesPorSegundo / 1KB))
    }

    $tamanhoFormatado = Formatar-Tamanho -Bytes $somaBytes
    $duracaoFormatada = Formatar-Duracao -Tempo $tempoDecorrido

    Registrar-Log-Cumulativo `
        -CaminhoLog $logPath `
        -ModoEscolha $modoEscolha `
        -NomeLista $nomeLista `
        -PastaDestinoRoms $pastaDestinoRoms `
        -PastaDestinoSnaps $pastaDestinoSnaps `
        -ZipOk @($zipSucesso) `
        -ZipErr @($zipFalhas) `
        -ZipNaoEncontrados @($zipNaoAchados) `
        -SnapOk @($snapSucesso.ToArray()) `
        -SnapErr @($snapFalhas.ToArray()) `
        -SnapNaoEncontrados @($snapNaoAchados) `
        -ChdOk @($chdSucesso.ToArray()) `
        -ChdErr @($chdFalhas.ToArray()) `
        -ChdNaoEncontrados @($chdNaoAchados) `
        -TamanhoTotal $tamanhoFormatado `
        -TempoTotal $duracaoFormatada `
        -VelocidadeMedia $velocidadeFormatada

    Write-Host "`n==========================================" -ForegroundColor Cyan
    Write-Host "         FINAL DOWNLOAD REPORT" -ForegroundColor Cyan
    Write-Host "==========================================" -ForegroundColor Cyan
    Write-Host "Selected mode     : $modoEscolha"
    Write-Host "Selected list     : $nomeLista"
    Write-Host "ROMs folder       : $pastaDestinoRoms"
    Write-Host "Snaps folder      : $pastaDestinoSnaps"
    Write-Host "Cumulative log    : $logPath"
    Write-Host "------------------------------------------" -ForegroundColor DarkGray
    Write-Host "ZIPs  -> Success: $totalZipOk | Failed: $totalZipErr" -ForegroundColor Green
    Write-Host "Snaps -> Success: $totalSnapOk | Failed: $totalSnapErr" -ForegroundColor Green
    Write-Host "CHDs  -> Success: $totalChdOk | Failed: $totalChdErr" -ForegroundColor Green
    Write-Host "OVERALL TOTAL -> Success: $totalGeralOk | Failed: $totalGeralErr" -ForegroundColor Yellow
    Write-Host "------------------------------------------" -ForegroundColor DarkGray
    Write-Host "Total downloaded size : $tamanhoFormatado" -ForegroundColor White
    Write-Host "Total elapsed time    : $duracaoFormatada" -ForegroundColor White
    Write-Host "Average speed         : $velocidadeFormatada" -ForegroundColor White

    if ($totalZipErr -gt 0) {
        Write-Host "`nFailed ZIPs:" -ForegroundColor Red
        foreach ($f in ($zipFalhas | Sort-Object)) {
            Write-Host "  - $f" -ForegroundColor Red
        }
    }

    if ($totalSnapErr -gt 0) {
        Write-Host "`nFailed Video Snaps:" -ForegroundColor Red
        foreach ($f in ($snapFalhas.ToArray() | Sort-Object)) {
            Write-Host "  - $f" -ForegroundColor Red
        }
    }

    if ($totalChdErr -gt 0) {
        Write-Host "`nFailed CHDs:" -ForegroundColor Red
        foreach ($f in ($chdFalhas.ToArray() | Sort-Object)) {
            Write-Host "  - $f" -ForegroundColor Red
        }
    }

    Write-Host "==========================================" -ForegroundColor Cyan

    # --- QUESTION TO CONTINUE OR EXIT ---
    Write-Host ""
    $continuar = ""
    while ($true) {
        $respLoop = (Read-Host "Do you want to choose and download another list/file? (Y/N)").Trim().ToUpper()
        if ($respLoop -in @("Y", "YES", "S", "SIM")) {
            $continuar = "S"
            break
        }
        elseif ($respLoop -in @("N", "NO", "NAO", "NÃO")) {
            $continuar = "N"
            break
        }
        else {
            Write-Host "Invalid answer. Enter 'Y' for Yes or 'N' for No." -ForegroundColor Yellow
        }
    }

    if ($continuar -eq "S") {
        Clear-Host
        continue
    }

    if ($continuar -eq "N") {
        Encerrar-Script "All downloads completed. Log saved to '$logPath'."
        return
    }
}
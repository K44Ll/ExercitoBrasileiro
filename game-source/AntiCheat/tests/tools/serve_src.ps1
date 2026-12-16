param(
	[int]$Port = 8765,
	[string]$Root = "C:\Users\Dell\ExercitoBrasileiro\game-source\AntiCheat\src"
)

# Servidor HTTP local somente-leitura para a ponte Lune/JS -> Studio.
# Serve arquivos de $Root; encerra ao receber GET /__shutdown.

$rootFull = [System.IO.Path]::GetFullPath($Root)
$listener = [System.Net.Sockets.TcpListener]::new([System.Net.IPAddress]::Loopback, $Port)
$listener.Start()
Write-Output "SERVE $rootFull em 127.0.0.1:$Port"
$running = $true

function Write-Response($stream, [int]$status, [string]$statusText, [byte[]]$body) {
	$length = if ($body) { $body.Length } else { 0 }
	$header = "HTTP/1.1 $status $statusText`r`nContent-Type: text/plain; charset=utf-8`r`nContent-Length: $length`r`nConnection: close`r`n`r`n"
	$headerBytes = [System.Text.Encoding]::ASCII.GetBytes($header)
	$stream.Write($headerBytes, 0, $headerBytes.Length)
	if ($body -and $body.Length -gt 0) {
		$stream.Write($body, 0, $body.Length)
	}
	$stream.Flush()
}

while ($running) {
	$client = $listener.AcceptTcpClient()
	try {
		$stream = $client.GetStream()
		$buffer = New-Object byte[] 8192
		$read = $stream.Read($buffer, 0, $buffer.Length)
		$request = [System.Text.Encoding]::ASCII.GetString($buffer, 0, $read)
		$firstLine = ($request -split "`r`n")[0]
		$parts = $firstLine -split ' '
		$path = if ($parts.Length -ge 2) { [System.Uri]::UnescapeDataString($parts[1].TrimStart('/')) } else { "" }

		if ($path -eq "__shutdown") {
			$body = [System.Text.Encoding]::ASCII.GetBytes("bye")
			Write-Response $stream 200 "OK" $body
			$running = $false
		}
		else {
			$candidate = [System.IO.Path]::GetFullPath((Join-Path $rootFull $path))
			$insideRoot = $candidate.StartsWith($rootFull, [System.StringComparison]::OrdinalIgnoreCase)
			if ($insideRoot -and (Test-Path -LiteralPath $candidate -PathType Leaf)) {
				$body = [System.IO.File]::ReadAllBytes($candidate)
				Write-Response $stream 200 "OK" $body
			}
			else {
				Write-Response $stream 404 "Not Found" ([System.Text.Encoding]::ASCII.GetBytes("not found"))
			}
		}
	}
	finally {
		$client.Close()
	}
}

$listener.Stop()
Write-Output "STOP"

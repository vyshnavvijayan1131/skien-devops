# Setup-WebServer.ps1
# Works on Windows (Apache via Chocolatey) or Linux (Apache via apt/yum)
# Run as Administrator (Windows) or with sudo (Linux)

function Write-Log($msg) {
    $ts = (Get-Date).ToString('yyyy-MM-dd HH:mm:ss')
    if ($OSIsWindows) { $logDir = 'C:\Logs' } else { $logDir = '/var/log' }
    if (-not (Test-Path $logDir)) { New-Item -ItemType Directory -Path $logDir -Force | Out-Null }
    $logPath = Join-Path $logDir 'setup.log'
    Add-Content -Path $logPath -Value "[$ts] $msg"
    Write-Host "[$ts] $msg"
}

$OSIsWindows = [System.Runtime.InteropServices.RuntimeInformation]::IsOSPlatform([System.Runtime.InteropServices.OSPlatform]::Windows)
$OSIsLinux   = [System.Runtime.InteropServices.RuntimeInformation]::IsOSPlatform([System.Runtime.InteropServices.OSPlatform]::Linux)

Write-Log "Starting web server setup..."

if ($OSIsWindows) {
    # Require Admin rights
    $principal = New-Object Security.Principal.WindowsPrincipal([Security.Principal.WindowsIdentity]::GetCurrent())
    if (-not $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
        Write-Log "ERROR: Please run PowerShell as Administrator."
        throw "Run as Administrator"
    }

    # Install Chocolatey if missing
    if (-not (Get-Command choco -ErrorAction SilentlyContinue)) {
        Write-Log "Installing Chocolatey..."
        Set-ExecutionPolicy Bypass -Scope Process -Force
        [System.Net.ServicePointManager]::SecurityProtocol = [System.Net.ServicePointManager]::SecurityProtocol -bor 3072
        iex ((New-Object System.Net.WebClient).DownloadString('https://community.chocolatey.org/install.ps1'))
    }

    # Install Apache if not already installed
    Write-Log "Installing Apache..."
    choco install apache-httpd -y --no-progress

    # Open port 80 in firewall
    Write-Log "Opening port 80..."
    try { New-NetFirewallRule -DisplayName "Allow HTTP" -Direction Inbound -LocalPort 80 -Protocol TCP -Action Allow } catch { Write-Log "Firewall rule may already exist." }

    # Create web content
    Write-Log "Creating C:\WebContent..."
    $webDir = 'C:\WebContent'
    New-Item -ItemType Directory -Path $webDir -Force | Out-Null
    "<html><body><h1>Hello from PowerShell!</h1></body></html>" | Out-File "$webDir\index.html" -Encoding utf8 -Force

    # Detect Apache installation path
    $possiblePaths = @(
        "C:\tools\Apache24\conf\httpd.conf",
        "C:\Apache24\conf\httpd.conf",
        "C:\ProgramData\chocolatey\lib\apache-httpd\tools\Apache24\conf\httpd.conf"
    )
    $apacheConf = $possiblePaths | Where-Object { Test-Path $_ } | Select-Object -First 1

    if ($apacheConf) {
        Write-Log "Found Apache config at $apacheConf"
        (Get-Content "$apacheConf") -replace 'DocumentRoot ".*"', 'DocumentRoot "C:/WebContent"' |
            ForEach-Object { $_ -replace '<Directory ".*">', '<Directory "C:/WebContent">' } |
            Set-Content "$apacheConf"
        Write-Log "Apache config updated to serve C:\WebContent"
        Restart-Service apache
        Write-Log "Apache restarted."
    } else {
        Write-Log "Apache config not found. Please update manually."
    }

    Write-Log "Web server setup complete (Windows Apache)."
}

elseif ($OSIsLinux) {
    # Need root
    $uid = & bash -c 'id -u'
    if ($uid -ne '0') { Write-Log "ERROR: Run as root (sudo)."; throw "Run as root" }

    # Install Apache
    if (Test-Path /usr/bin/apt-get) {
        Write-Log "Installing Apache via apt..."
        & bash -c 'apt-get update -y && apt-get install -y apache2'
        & bash -c 'systemctl enable --now apache2'
    } elseif (Test-Path /usr/bin/yum) {
        Write-Log "Installing Apache via yum..."
        & bash -c 'yum install -y httpd'
        & bash -c 'systemctl enable --now httpd'
    } else {
        Write-Log "No supported package manager found."
    }

    # Open firewall
    if (Get-Command ufw -ErrorAction SilentlyContinue) {
        & bash -c 'ufw allow 80'
    } elseif (Get-Command firewall-cmd -ErrorAction SilentlyContinue) {
        & bash -c 'firewall-cmd --permanent --add-service=http && firewall-cmd --reload'
    }

    # Create web content
    $webDir = '/var/www/html'
    "<html><body><h1>Hello from PowerShell!</h1></body></html>" | Out-File "$webDir/index.html" -Encoding utf8 -Force

    Write-Log "Web server setup complete (Linux Apache)."
}

else {
    Write-Log "Unsupported OS."
}

<#
.SYNOPSIS
    Installs OpenAI Codex CLI and the Cortex AppSec plugin on Windows, end to end.

.DESCRIPTION
    1. Installs Git and Node.js LTS if they are missing (needs an elevated shell).
    2. Installs the Codex CLI (npm package @openai/codex).
    3. Installs cortexcli.exe into %USERPROFILE%\bin and adds it to the user PATH,
       either from -CortexCliExe or downloaded from your Cortex tenant.
    4. Saves the Cortex credentials as user environment variables.
    5. Checks that the tenant hostname resolves.
    6. Clones (or updates) the AppSecMCP repo and registers it as a Codex marketplace.
    7. Enables the cortex-appsec plugin and adds the cortex-appsec MCP server in
       %USERPROFILE%\.codex\config.toml. Codex doesn't expand ${VAR} in a plugin's
       MCP URL, so the server is written here with the tenant URL spelled out; the
       API key and key ID are still read from environment variables at runtime.
    8. Logs in to Codex (device-code flow) if you aren't logged in yet.

    Safe to re-run: every step checks what is already there.

.PARAMETER ApiBaseUrl
    Cortex API base URL, e.g. https://api-<tenant>.xdr.us.paloaltonetworks.com (no trailing slash).

.PARAMETER ApiKeyId
    Cortex API key ID.

.PARAMETER ApiKey
    Cortex API key secret. If omitted you are prompted for it (input is hidden).

.PARAMETER CortexCliExe
    Path to a cortexcli.exe to install. The scan hooks need a build that supports
    `--agent codex`. If omitted, the script downloads the release build from the tenant
    and warns if that build doesn't support Codex yet.

.PARAMETER RepoUrl
    Git URL of the AppSecMCP repo. Default: https://github.com/eymass/AppSecMCP.git

.PARAMETER InstallDir
    Where to clone the repo. Default: %USERPROFILE%\AppSecMCP

.PARAMETER SkipLogin
    Don't run `codex login`.

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File .\install-codex-windows.ps1 `
      -ApiBaseUrl https://api-mytenant.xdr.us.paloaltonetworks.com `
      -ApiKeyId 12 -CortexCliExe C:\Users\me\Downloads\cortexcli.exe
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)] [string] $ApiBaseUrl,
    [Parameter(Mandatory = $true)] [string] $ApiKeyId,
    [string] $ApiKey,
    [string] $CortexCliExe,
    [string] $RepoUrl = 'https://github.com/eymass/AppSecMCP.git',
    [string] $InstallDir = (Join-Path $HOME 'AppSecMCP'),
    [switch] $SkipLogin
)

$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

$PluginKey = 'cortex-appsec@cortex-appsec-marketplace'
$McpPath = '/public_api/appsec/v1/stream/mcp'

function Write-Step([string] $msg) { Write-Host "`n==> $msg" -ForegroundColor Cyan }
function Write-Ok([string] $msg) { Write-Host "    OK  $msg" -ForegroundColor Green }
function Write-Warn([string] $msg) { Write-Host "    !!  $msg" -ForegroundColor Yellow }

# Run a native command and capture stdout+stderr as text without tripping
# Windows PowerShell 5.1, which turns native stderr into a terminating error
# when $ErrorActionPreference is 'Stop'. Sets $LASTEXITCODE as usual.
function Invoke-Native([scriptblock] $cmd) {
    $prev = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try { (& $cmd 2>&1 | ForEach-Object { "$_" }) -join "`n" }
    finally { $ErrorActionPreference = $prev }
}

# Remove a [table] (header line through the line before the next header) from TOML text.
function Remove-TomlTable([string] $text, [string] $header) {
    $out = New-Object System.Collections.Generic.List[string]
    $skip = $false
    foreach ($line in ($text -split "`r?`n")) {
        if ($line -match '^\s*\[') { $skip = ($line.Trim() -eq $header) }
        if (-not $skip) { $out.Add($line) }
    }
    ($out -join "`r`n")
}

function Test-Command([string] $name) { [bool](Get-Command $name -ErrorAction SilentlyContinue) }

function Update-SessionPath {
    $env:Path = [Environment]::GetEnvironmentVariable('Path', 'Machine') + ';' +
                [Environment]::GetEnvironmentVariable('Path', 'User')
}

function Test-Admin {
    $id = [Security.Principal.WindowsIdentity]::GetCurrent()
    (New-Object Security.Principal.WindowsPrincipal($id)).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

function Set-UserEnv([string] $name, [string] $value) {
    [Environment]::SetEnvironmentVariable($name, $value, 'User')
    Set-Item -Path "Env:$name" -Value $value
}

# ---------------------------------------------------------------------------
$ApiBaseUrl = $ApiBaseUrl.Trim().TrimEnd('/')
if ($ApiBaseUrl -notmatch '^https://') { throw "ApiBaseUrl must start with https:// (got: $ApiBaseUrl)" }
$ApiHost = ([Uri] $ApiBaseUrl).Host
if ($ApiHost -notmatch '\.paloaltonetworks\.com$') { throw "ApiBaseUrl must be a paloaltonetworks.com host (got: $ApiHost)" }

if (-not $ApiKey) {
    $secure = Read-Host -AsSecureString 'Cortex API key'
    $ApiKey = [Runtime.InteropServices.Marshal]::PtrToStringAuto(
        [Runtime.InteropServices.Marshal]::SecureStringToBSTR($secure))
}
if (-not $ApiKey) { throw 'An API key is required.' }

# --- 1. Git and Node.js ----------------------------------------------------
Write-Step 'Checking Git and Node.js'
Update-SessionPath
$needGit = -not (Test-Command git)
$needNode = -not (Test-Command npm)
if (($needGit -or $needNode) -and -not (Test-Admin)) {
    throw 'Git and/or Node.js are missing. Re-run this script from an elevated PowerShell (Run as Administrator) so they can be installed.'
}
if ($needGit) {
    $rel = Invoke-RestMethod https://api.github.com/repos/git-for-windows/git/releases/latest
    $url = ($rel.assets | Where-Object name -match '^Git-.*-64-bit\.exe$' | Select-Object -First 1).browser_download_url
    Invoke-WebRequest $url -OutFile "$env:TEMP\git-setup.exe"
    Start-Process "$env:TEMP\git-setup.exe" -ArgumentList '/VERYSILENT', '/NORESTART' -Wait
    Update-SessionPath
}
Write-Ok "git $((git --version) -replace 'git version ', '')"
if ($needNode) {
    $lts = (Invoke-RestMethod https://nodejs.org/dist/index.json | Where-Object lts | Select-Object -First 1).version
    Invoke-WebRequest "https://nodejs.org/dist/$lts/node-$lts-x64.msi" -OutFile "$env:TEMP\node.msi"
    Start-Process msiexec.exe -ArgumentList '/i', "$env:TEMP\node.msi", '/qn' -Wait
    Update-SessionPath
}
Write-Ok "node $(node --version)"

# --- 2. Codex CLI ------------------------------------------------------------
Write-Step 'Installing the Codex CLI'
if (-not (Test-Command codex)) {
    npm install -g @openai/codex | Out-Null
    Update-SessionPath
}
if (-not (Test-Command codex)) {
    throw 'codex was installed but is not on PATH. Open a new terminal and re-run the script.'
}
Write-Ok "codex $(codex --version)"

# --- 3. cortexcli ------------------------------------------------------------
Write-Step 'Installing cortexcli'
$binDir = Join-Path $HOME 'bin'
New-Item -ItemType Directory -Force -Path $binDir | Out-Null
$cliTarget = Join-Path $binDir 'cortexcli.exe'

if ($CortexCliExe) {
    if (-not (Test-Path $CortexCliExe)) { throw "CortexCliExe not found: $CortexCliExe" }
    Copy-Item -Force $CortexCliExe $cliTarget
    Write-Ok "copied $CortexCliExe"
} else {
    $linkUrl = "$ApiBaseUrl/public_api/v1/unified-cli/releases/download-link?os=windows&architecture=amd64"
    $resp = Invoke-RestMethod $linkUrl -Headers @{ 'Authorization' = $ApiKey; 'x-xdr-auth-id' = $ApiKeyId }
    $dl = Join-Path $env:TEMP $resp.file_name
    Invoke-WebRequest $resp.signed_url -OutFile $dl
    if ($dl -match '\.zip$') {
        $unz = Join-Path $env:TEMP 'cortexcli-unzip'
        Remove-Item -Recurse -Force $unz -ErrorAction SilentlyContinue
        Expand-Archive $dl -DestinationPath $unz
        $exe = Get-ChildItem $unz -Recurse -Filter 'cortexcli*.exe' | Select-Object -First 1
        if (-not $exe) { throw "No cortexcli .exe found inside $($resp.file_name)" }
        Copy-Item -Force $exe.FullName $cliTarget
    } else {
        Copy-Item -Force $dl $cliTarget
    }
    Write-Ok "downloaded $($resp.file_name) from the tenant"
}
Unblock-File $cliTarget -ErrorAction SilentlyContinue

$userPath = [Environment]::GetEnvironmentVariable('Path', 'User')
if (($userPath -split ';') -notcontains $binDir) {
    [Environment]::SetEnvironmentVariable('Path', "$binDir;$userPath", 'User')
}
Update-SessionPath
$env:Path = "$binDir;$env:Path"

$help = Invoke-Native { & $cliTarget code ai-hook --help }
if ($help -match 'codex') {
    Write-Ok 'cortexcli supports --agent codex'
} else {
    Write-Warn 'This cortexcli build does not support --agent codex. The MCP tools will work, but the edit-scan hooks will fail.'
    Write-Warn 'Re-run with -CortexCliExe <path to a build from branch task/codex-ai-hook-agent>.'
}

# --- 4. Credentials ------------------------------------------------------------
Write-Step 'Saving Cortex credentials (user environment variables)'
Set-UserEnv 'CORTEX_API_BASE_URL' $ApiBaseUrl
Set-UserEnv 'CORTEX_API_KEY' $ApiKey
Set-UserEnv 'CORTEX_API_KEY_ID' $ApiKeyId    # read by cortexcli and the MCP headers
Set-UserEnv 'CORTEX_HIDE_UPDATE_NOTICE' '1'
Write-Ok 'CORTEX_API_BASE_URL, CORTEX_API_KEY, CORTEX_API_KEY_ID'

# --- 5. Reachability -------------------------------------------------------------
Write-Step "Checking that $ApiHost resolves"
try {
    Resolve-DnsName $ApiHost -ErrorAction Stop | Out-Null
    Write-Ok 'DNS resolves'
} catch {
    Write-Warn "Cannot resolve $ApiHost. Check the URL (QA tenants use .xdr-qa2-uat.us.paloaltonetworks.com) and the VM's network."
}

# --- 6. Plugin repo + marketplace ------------------------------------------------
Write-Step 'Getting the AppSecMCP plugin repo'
if (Test-Path (Join-Path $InstallDir '.git')) {
    git -C $InstallDir pull --ff-only | Out-Null
    Write-Ok "updated $InstallDir"
} else {
    git clone --quiet $RepoUrl $InstallDir
    Write-Ok "cloned into $InstallDir"
}

Write-Step 'Registering the Codex marketplace'
$list = Invoke-Native { codex plugin marketplace list }
if ($list -match 'cortex-appsec-marketplace') {
    Invoke-Native { codex plugin marketplace upgrade cortex-appsec-marketplace } | Out-Null
    Write-Ok 'cortex-appsec-marketplace already registered (refreshed)'
} else {
    codex plugin marketplace add $InstallDir
    Write-Ok 'cortex-appsec-marketplace added'
}

# --- 7. config.toml ----------------------------------------------------------------
Write-Step 'Enabling the plugin in config.toml'
$codexDir = Join-Path $HOME '.codex'
New-Item -ItemType Directory -Force -Path $codexDir | Out-Null
$configPath = Join-Path $codexDir 'config.toml'
$config = ''
if (Test-Path $configPath) {
    $config = Get-Content -Raw $configPath
    Copy-Item $configPath "$configPath.bak" -Force
}
$utf8NoBom = New-Object System.Text.UTF8Encoding($false)

if ($config -notmatch [Regex]::Escape("[plugins.`"$PluginKey`"]")) {
    $config = $config.TrimEnd() + "`r`n`r`n[plugins.`"$PluginKey`"]`r`nenabled = true`r`n"
    Write-Ok "added [plugins.`"$PluginKey`"]"
} else {
    Write-Ok 'plugin entry already present'
}

# (Re)write the MCP server with the current URL. Also drop entries from older
# instructions: the -direct server and the switch that disabled the plugin's server.
foreach ($h in @('[mcp_servers.cortex-appsec]', '[mcp_servers.cortex-appsec-direct]',
                 "[plugins.`"$PluginKey`".mcp_servers.cortex-appsec]")) {
    $config = Remove-TomlTable $config $h
}
$config = $config.TrimEnd() + "`r`n`r`n[mcp_servers.cortex-appsec]`r`n" +
          "url = `"$ApiBaseUrl$McpPath`"`r`n" +
          "env_http_headers = { `"Authorization`" = `"CORTEX_API_KEY`", `"x-xdr-auth-id`" = `"CORTEX_API_KEY_ID`" }`r`n"
Write-Ok "wrote [mcp_servers.cortex-appsec] -> $ApiBaseUrl$McpPath"
[IO.File]::WriteAllText($configPath, $config, $utf8NoBom)

# --- 8. Codex login ------------------------------------------------------------------
if (-not $SkipLogin) {
    Write-Step 'Checking Codex login'
    Invoke-Native { codex login status } | Out-Null
    if ($LASTEXITCODE -ne 0) {
        Write-Host '    Not logged in. Starting device-code login: open the URL it prints on any device.'
        codex login --device-auth
    } else {
        Write-Ok 'already logged in'
    }
}

# --- Done --------------------------------------------------------------------------------
Write-Host "`nDone." -ForegroundColor Green
Write-Host @"

Next steps:
  1. Open a NEW terminal (so the PATH and environment variables are loaded).
  2. cd into a project and run:  codex
  3. In Codex:
       /mcp     -> cortex-appsec should list get_security_context_plan and enrich_packages
       /hooks   -> trust the two cortex-appsec hooks (Codex skips untrusted hooks)
  4. Test: ask Codex to create settings.py containing a fake AWS secret key.
     You should get a Cortex AppSec warning; the file is still written.

Start codex from a terminal opened AFTER this script, so CORTEX_API_KEY and
CORTEX_API_KEY_ID are in its environment; otherwise the MCP server gets HTTP 401.
"@

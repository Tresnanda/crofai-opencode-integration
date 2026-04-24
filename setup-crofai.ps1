#!/usr/bin/env pwsh
# CrofAI x OpenCode Setup Script (PowerShell)
# Supports: Windows PowerShell 5.1+, PowerShell 7+

$ErrorActionPreference = 'Stop'

function Write-Ok($msg)   { Write-Host "[OK] $msg" -ForegroundColor Green }
function Write-Info($msg) { Write-Host "[INFO] $msg" -ForegroundColor Cyan }
function Write-Warn($msg) { Write-Host "[WARN] $msg" -ForegroundColor Yellow }
function Write-Err($msg)  { Write-Host "[ERR] $msg" -ForegroundColor Red; exit 1 }

function Write-TextFileUtf8NoBom([string]$Path, [string]$Content) {
  $utf8NoBom = New-Object System.Text.UTF8Encoding($false)
  [System.IO.File]::WriteAllText($Path, $Content, $utf8NoBom)
}

function Install-Jq {
  Write-Info "Attempting to install jq..."

  if (Get-Command winget -ErrorAction SilentlyContinue) {
    winget install --id jqlang.jq -e --accept-package-agreements --accept-source-agreements
    return
  }

  if (Get-Command choco -ErrorAction SilentlyContinue) {
    choco install jq -y
    return
  }

  if (Get-Command scoop -ErrorAction SilentlyContinue) {
    scoop install jq
    return
  }

  throw "No supported package manager found (winget/choco/scoop)."
}

Write-Host ""
Write-Host "  CrofAI x OpenCode Setup" -ForegroundColor White
Write-Host "----------------------------------------" -ForegroundColor DarkGray
Write-Host ""

# 1. API Key
$API_KEY = Read-Host "Enter your CrofAI API key"
if ([string]::IsNullOrWhiteSpace($API_KEY)) {
  Write-Err "API key cannot be empty."
}
Write-Host ""

# 2. API Key Storage
Write-Host "How should the API key be stored?"
Write-Host "  1) Environment variable  - config uses {env:CROFAI_API_KEY}"
Write-Host "  2) Inline in config      - key written into opencode.json"
$KEY_STORAGE = Read-Host "Choice [1/2] (default: 1)"
if ([string]::IsNullOrWhiteSpace($KEY_STORAGE)) { $KEY_STORAGE = '1' }
Write-Host ""

# 3. Config Scope
Write-Host "Where should the config be written?"
Write-Host "  1) Global  (~/.config/opencode/opencode.json)"
Write-Host "  2) Project (./opencode.json in current directory)"
$SCOPE_CHOICE = Read-Host "Choice [1/2] (default: 1)"
if ([string]::IsNullOrWhiteSpace($SCOPE_CHOICE)) { $SCOPE_CHOICE = '1' }

if ($SCOPE_CHOICE -eq '2') {
  $CONFIG_DIR = (Get-Location).Path
  $CONFIG_LABEL = 'project-local'
} else {
  $homePath = $HOME
  if ([string]::IsNullOrWhiteSpace($homePath)) { $homePath = $env:USERPROFILE }
  $CONFIG_DIR = Join-Path $homePath '.config/opencode'
  $CONFIG_LABEL = 'global'
}

$CONFIG_PATH = Join-Path $CONFIG_DIR 'opencode.json'
New-Item -ItemType Directory -Path $CONFIG_DIR -Force | Out-Null

# 4. Resolve API key value for JSON
$API_KEY_JSON = if ($KEY_STORAGE -eq '1') { '{env:CROFAI_API_KEY}' } else { $API_KEY }

# 5. CrofAI provider block
$crofaiProvider = @{
  npm     = '@ai-sdk/openai-compatible'
  name    = 'CrofAI'
  options = @{
    baseURL = 'https://crof.ai/v1'
    apiKey  = $API_KEY_JSON
  }
  models  = @{
    'kimi-k2.6-precision' = @{ name = 'CrofAI: kimi-k2.6';           limit = @{ context = 262144; output = 262144 } }
    'kimi-k2.5'           = @{ name = 'CrofAI: kimi-k2.5';           limit = @{ context = 262144; output = 262144 } }
    'kimi-k2.5-lightning' = @{ name = 'CrofAI: kimi-k2.5-lightning'; limit = @{ context = 131072; output = 32768  } }
    'glm-5.1'             = @{ name = 'CrofAI: glm-5.1';             limit = @{ context = 202752; output = 202752 } }
    'glm-5.1-precision'   = @{ name = 'CrofAI: glm-5.1-precision';   limit = @{ context = 202752; output = 202752 } }
    'glm-5'               = @{ name = 'CrofAI: glm-5';               limit = @{ context = 202752; output = 202752 } }
    'glm-4.7'             = @{ name = 'CrofAI: glm-4.7';             limit = @{ context = 202752; output = 202752 } }
    'glm-4.7-flash'       = @{ name = 'CrofAI: glm-4.7-flash';       limit = @{ context = 202752; output = 131072 } }
    'gemma-4-31b-it'      = @{ name = 'CrofAI: gemma-4-31b-it';      limit = @{ context = 262144; output = 262144 } }
    'minimax-m2.5'        = @{ name = 'CrofAI: minimax-m2.5';        limit = @{ context = 204144; output = 131072 } }
    'qwen3.5-397b-a17b'   = @{ name = 'CrofAI: qwen3.5-397b-a17b';   limit = @{ context = 262144; output = 262144 } }
    'deepseek-v3.2'       = @{ name = 'CrofAI: deepseek-v3.2';       limit = @{ context = 163840; output = 163840 } }
  }
}

$crofaiBlockObj = @{
  '$schema' = 'https://opencode.ai/config.json'
  provider  = @{ CrofAI = $crofaiProvider }
}

$CROFAI_BLOCK = $crofaiBlockObj | ConvertTo-Json -Depth 20

# 6. Merge or create config
if (Test-Path $CONFIG_PATH) {
  Write-Info "Existing config found at $CONFIG_PATH"

  $jqCmd = Get-Command jq -ErrorAction SilentlyContinue
  if (-not $jqCmd) {
    Write-Warn "jq not found - merge mode requires jq."
    Write-Host ""
    Write-Host "  1) Install jq now (recommended)"
    Write-Host "  2) Overwrite entire config (existing providers will be lost)"
    Write-Host "  3) Abort"
    $jqChoice = Read-Host "Choice [1/2/3] (default: 1)"
    if ([string]::IsNullOrWhiteSpace($jqChoice)) { $jqChoice = '1' }

    switch ($jqChoice) {
      '1' {
        try {
          Install-Jq
        } catch {
          Write-Err "Failed to install jq automatically: $($_.Exception.Message)"
        }

        $jqCmd = Get-Command jq -ErrorAction SilentlyContinue
        if (-not $jqCmd) {
          Write-Err "jq still not found after install attempt. Install manually and re-run."
        }
        Write-Ok "jq installed successfully."
      }
      '2' {
        Write-TextFileUtf8NoBom -Path $CONFIG_PATH -Content $CROFAI_BLOCK
        Write-Ok "Config written (overwrite)."
      }
      default {
        Write-Info "Aborted."
        exit 0
      }
    }
  }

  if (Get-Command jq -ErrorAction SilentlyContinue) {
    & jq -e '.provider.CrofAI != null' $CONFIG_PATH *> $null
    $hasCrofai = ($LASTEXITCODE -eq 0)

    if ($hasCrofai) {
      Write-Host ""
      Write-Host "Existing provider.CrofAI detected. Choose behavior:"
      Write-Host "  1) Replace CrofAI provider only (keep other providers)"
      Write-Host "  2) Keep existing CrofAI provider (skip provider update)"
      Write-Host "  3) Overwrite entire config"
      $behavior = Read-Host "Choice [1/2/3] (default: 1)"
      if ([string]::IsNullOrWhiteSpace($behavior)) { $behavior = '1' }
    } else {
      $behavior = '1'
    }

    switch ($behavior) {
      '1' {
        Write-Info "Updating provider.CrofAI in existing config (jq)..."
        $mergedJson = & jq --argjson crofai $CROFAI_BLOCK '.provider = (.provider // {}) | .provider.CrofAI = $crofai.provider.CrofAI' $CONFIG_PATH
        if ($LASTEXITCODE -ne 0) {
          Write-Err "jq merge failed. Check if existing config is valid JSON."
        }
        Write-TextFileUtf8NoBom -Path $CONFIG_PATH -Content $mergedJson
        Write-Ok "Merged. Existing providers preserved."
      }
      '2' {
        Write-Warn "Keeping existing provider.CrofAI unchanged."
      }
      '3' {
        Write-TextFileUtf8NoBom -Path $CONFIG_PATH -Content $CROFAI_BLOCK
        Write-Ok "Config written (overwrite)."
      }
      default {
        Write-Info "Invalid choice. Aborted."
        exit 0
      }
    }
  }
} else {
  Write-Info "No existing config. Creating fresh..."
  Write-TextFileUtf8NoBom -Path $CONFIG_PATH -Content $CROFAI_BLOCK
  Write-Ok "Config written."
}

# 7. Persist profile env var (only if env var mode)
if ($KEY_STORAGE -eq '1') {
  Write-Host ""
  Write-Host "Persist API key in your PowerShell profile?"
  Write-Host "  1) Yes"
  Write-Host "  2) No (set manually each session)"
  $persistChoice = Read-Host "Choice [1/2] (default: 1)"
  if ([string]::IsNullOrWhiteSpace($persistChoice)) { $persistChoice = '1' }

  if ($persistChoice -eq '1') {
    $RC_FILE = $PROFILE.CurrentUserAllHosts
    $rcDir = Split-Path -Parent $RC_FILE
    if (-not (Test-Path $rcDir)) {
      New-Item -ItemType Directory -Path $rcDir -Force | Out-Null
    }

    if (Test-Path $RC_FILE) {
      $existing = Get-Content $RC_FILE -Raw
    } else {
      $existing = ''
      New-Item -ItemType File -Path $RC_FILE -Force | Out-Null
    }

    if ($existing -match 'CROFAI_API_KEY') {
      Write-Warn "CROFAI_API_KEY already exists in $RC_FILE. Skipping."
    } else {
      Add-Content -Path $RC_FILE -Value "`n# CrofAI"
      Add-Content -Path $RC_FILE -Value "`$env:CROFAI_API_KEY = `"$API_KEY`""
      Write-Ok "API key added to $RC_FILE"
      Write-Info "Run: . $RC_FILE (or open a new terminal)"
    }
  }

  $env:CROFAI_API_KEY = $API_KEY
}

# 8. Done
Write-Host ""
Write-Host "----------------------------------------" -ForegroundColor DarkGray
Write-Host "  Setup complete!" -ForegroundColor Green
Write-Host "----------------------------------------" -ForegroundColor DarkGray
Write-Host ""
Write-Host "  Config : $CONFIG_PATH"
if ($KEY_STORAGE -eq '1') {
  Write-Host "  Key    : stored as `$env:CROFAI_API_KEY env var"
} else {
  Write-Host "  Key    : stored inline in opencode.json"
}
Write-Host "  Models : kimi-k2.6, kimi-k2.5, glm-5.1, gemma-4, deepseek-v3.2, +"
Write-Host ""
Write-Host "  Next   : Open OpenCode and select CrofAI as your provider."
Write-Host ""

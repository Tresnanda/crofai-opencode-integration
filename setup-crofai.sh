#!/usr/bin/env bash
# ─────────────────────────────────────────────
#  CrofAI × OpenCode Setup Script
#  Supports: Linux, macOS, WSL
# ─────────────────────────────────────────────

set -euo pipefail

RESET="\033[0m"; BOLD="\033[1m"; DIM="\033[2m"
GREEN="\033[32m"; CYAN="\033[36m"; YELLOW="\033[33m"; RED="\033[31m"

ok()   { echo -e "${GREEN}✓${RESET} $*"; }
info() { echo -e "${CYAN}→${RESET} $*"; }
warn() { echo -e "${YELLOW}!${RESET} $*"; }
err()  { echo -e "${RED}✗${RESET} $*" >&2; exit 1; }
hr()   { echo -e "${DIM}────────────────────────────────────────${RESET}"; }

install_jq() {
  info "Attempting to install jq..."
  if command -v apt-get &>/dev/null; then
    sudo apt-get update && sudo apt-get install -y jq
  elif command -v brew &>/dev/null; then
    brew install jq
  elif command -v dnf &>/dev/null; then
    sudo dnf install -y jq
  elif command -v yum &>/dev/null; then
    sudo yum install -y jq
  elif command -v pacman &>/dev/null; then
    sudo pacman -Sy --noconfirm jq
  elif command -v zypper &>/dev/null; then
    sudo zypper install -y jq
  else
    warn "No supported package manager detected for auto-install."
    return 1
  fi
}

echo ""
echo -e "${BOLD}  CrofAI × OpenCode Setup${RESET}"
hr
echo ""

# ── 1. API Key ────────────────────────────────
read -rp "$(echo -e "${CYAN}?${RESET} Enter your CrofAI API key: ")" API_KEY
[[ -z "$API_KEY" ]] && err "API key cannot be empty."
echo ""

# ── 2. API Key Storage ────────────────────────
echo -e "How should the API key be stored?"
echo -e "  ${BOLD}1)${RESET} Environment variable  — key in shell rc, config uses {env:CROFAI_API_KEY}"
echo -e "               ${DIM}→ safer, config is git-friendly${RESET}"
echo -e "  ${BOLD}2)${RESET} Inline in config      — key written directly into opencode.json"
echo -e "               ${DIM}→ simpler, works without setting env vars${RESET}"
echo ""
read -rp "$(echo -e "${CYAN}?${RESET} Choice [1/2] (default: 1): ")" KEY_STORAGE
KEY_STORAGE="${KEY_STORAGE:-1}"
echo ""

# ── 3. Config Scope ───────────────────────────
echo -e "Where should the config be written?"
echo -e "  ${BOLD}1)${RESET} Global  (~/.config/opencode/opencode.json)"
echo -e "  ${BOLD}2)${RESET} Project (./opencode.json in current directory)"
echo ""
read -rp "$(echo -e "${CYAN}?${RESET} Choice [1/2] (default: 1): ")" SCOPE_CHOICE
SCOPE_CHOICE="${SCOPE_CHOICE:-1}"

if [[ "$SCOPE_CHOICE" == "2" ]]; then
  CONFIG_DIR="$(pwd)"; CONFIG_LABEL="project-local"
else
  CONFIG_DIR="${HOME}/.config/opencode"; CONFIG_LABEL="global"
fi

CONFIG_PATH="${CONFIG_DIR}/opencode.json"
mkdir -p "$CONFIG_DIR"

# ── 4. Resolve API key value for JSON ─────────
if [[ "$KEY_STORAGE" == "1" ]]; then
  API_KEY_JSON="{env:CROFAI_API_KEY}"
else
  API_KEY_JSON="$API_KEY"
fi

# ── 5. CrofAI provider block ──────────────────
CROFAI_BLOCK=$(cat <<JSONEOF
{
  "\$schema": "https://opencode.ai/config.json",
  "provider": {
    "CrofAI": {
      "npm": "@ai-sdk/openai-compatible",
      "name": "CrofAI",
      "options": {
        "baseURL": "https://crof.ai/v1",
        "apiKey": "${API_KEY_JSON}"
      },
      "models": {
        "kimi-k2.6-precision":  { "name": "CrofAI: kimi-k2.6",           "limit": { "context": 262144, "output": 262144 } },
        "kimi-k2.5":            { "name": "CrofAI: kimi-k2.5",           "limit": { "context": 262144, "output": 262144 } },
        "kimi-k2.5-lightning":  { "name": "CrofAI: kimi-k2.5-lightning", "limit": { "context": 131072, "output": 32768  } },
        "glm-5.1":              { "name": "CrofAI: glm-5.1",             "limit": { "context": 202752, "output": 202752 } },
        "glm-5.1-precision":    { "name": "CrofAI: glm-5.1-precision",   "limit": { "context": 202752, "output": 202752 } },
        "glm-5":                { "name": "CrofAI: glm-5",               "limit": { "context": 202752, "output": 202752 } },
        "glm-4.7":              { "name": "CrofAI: glm-4.7",             "limit": { "context": 202752, "output": 202752 } },
        "glm-4.7-flash":        { "name": "CrofAI: glm-4.7-flash",       "limit": { "context": 202752, "output": 131072 } },
        "gemma-4-31b-it":       { "name": "CrofAI: gemma-4-31b-it",      "limit": { "context": 262144, "output": 262144 } },
        "minimax-m2.5":         { "name": "CrofAI: minimax-m2.5",        "limit": { "context": 204144, "output": 131072 } },
        "qwen3.5-397b-a17b":    { "name": "CrofAI: qwen3.5-397b-a17b",  "limit": { "context": 262144, "output": 262144 } },
        "deepseek-v3.2":        { "name": "CrofAI: deepseek-v3.2",       "limit": { "context": 163840, "output": 163840 } }
      }
    }
  }
}
JSONEOF
)

# ── 6. Merge or create config ─────────────────
if [[ -f "$CONFIG_PATH" ]]; then
  info "Existing config found at ${CONFIG_PATH}"

  if ! command -v jq &>/dev/null; then
    warn "jq not found — merge mode requires jq."
    echo ""
    echo -e "  ${BOLD}1)${RESET} Install jq now (recommended)"
    echo -e "  ${BOLD}2)${RESET} Overwrite entire config (existing providers will be lost)"
    echo -e "  ${BOLD}3)${RESET} Abort"
    echo ""
    read -rp "$(echo -e "${CYAN}?${RESET} Choice [1/2/3] (default: 1): ")" JQ_CHOICE
    JQ_CHOICE="${JQ_CHOICE:-1}"

    case "$JQ_CHOICE" in
      1)
        if ! install_jq || ! command -v jq &>/dev/null; then
          err "Failed to install jq automatically. Install jq manually and re-run."
        fi
        ok "jq installed successfully."
        ;;
      2)
        echo "$CROFAI_BLOCK" > "$CONFIG_PATH"
        ok "Config written (overwrite)."
        ;;
      *)
        info "Aborted."
        exit 0
        ;;
    esac
  fi

  if command -v jq &>/dev/null; then
    HAS_CROFAI=$(jq -e '.provider.CrofAI != null' "$CONFIG_PATH" >/dev/null 2>&1 && echo "yes" || echo "no")

    if [[ "$HAS_CROFAI" == "yes" ]]; then
      echo ""
      echo -e "Existing ${BOLD}provider.CrofAI${RESET} detected. Choose behavior:"
      echo -e "  ${BOLD}1)${RESET} Replace CrofAI provider only (keep other providers)"
      echo -e "  ${BOLD}2)${RESET} Keep existing CrofAI provider (skip provider update)"
      echo -e "  ${BOLD}3)${RESET} Overwrite entire config"
      echo ""
      read -rp "$(echo -e "${CYAN}?${RESET} Choice [1/2/3] (default: 1): ")" CROFAI_BEHAVIOR
      CROFAI_BEHAVIOR="${CROFAI_BEHAVIOR:-1}"
    else
      CROFAI_BEHAVIOR="1"
    fi

    case "$CROFAI_BEHAVIOR" in
      1)
        info "Updating provider.CrofAI in existing config (jq)..."
        TMPFILE=$(mktemp)
        jq --argjson crofai "$CROFAI_BLOCK" \
          '.provider = (.provider // {}) | .provider.CrofAI = $crofai.provider.CrofAI' \
          "$CONFIG_PATH" > "$TMPFILE"
        mv "$TMPFILE" "$CONFIG_PATH"
        ok "Merged. Existing providers preserved."
        ;;
      2)
        warn "Keeping existing provider.CrofAI unchanged."
        ;;
      3)
        echo "$CROFAI_BLOCK" > "$CONFIG_PATH"
        ok "Config written (overwrite)."
        ;;
      *)
        info "Invalid choice. Aborted."
        exit 0
        ;;
    esac
  fi
else
  info "No existing config. Creating fresh..."
  echo "$CROFAI_BLOCK" > "$CONFIG_PATH"
  ok "Config written."
fi

# ── 7. Persist to shell rc (only if env var mode) ──
if [[ "$KEY_STORAGE" == "1" ]]; then
  echo ""
  echo -e "Persist API key in your shell rc file?"
  echo -e "  ${BOLD}1)${RESET} Yes (.bashrc / .zshrc / .profile)"
  echo -e "  ${BOLD}2)${RESET} No  (I'll set it manually each session)"
  echo ""
  read -rp "$(echo -e "${CYAN}?${RESET} Choice [1/2] (default: 1): ")" PERSIST_CHOICE
  PERSIST_CHOICE="${PERSIST_CHOICE:-1}"

  if [[ "$PERSIST_CHOICE" == "1" ]]; then
    SHELL_NAME=$(basename "${SHELL:-bash}")
    case "$SHELL_NAME" in
      zsh)  RC_FILE="${HOME}/.zshrc" ;;
      bash) RC_FILE="${HOME}/.bashrc" ;;
      fish) RC_FILE="${HOME}/.config/fish/config.fish" ;;
      *)    RC_FILE="${HOME}/.profile" ;;
    esac

    if grep -q "CROFAI_API_KEY" "$RC_FILE" 2>/dev/null; then
      warn "CROFAI_API_KEY already in ${RC_FILE}. Skipping."
    else
      echo "" >> "$RC_FILE"
      echo "# CrofAI" >> "$RC_FILE"
      echo "export CROFAI_API_KEY=\"${API_KEY}\"" >> "$RC_FILE"
      ok "API key added to ${RC_FILE}"
      info "Run: source ${RC_FILE}  (or open a new terminal)"
    fi
  fi

  export CROFAI_API_KEY="$API_KEY"
fi

# ── 8. Done ───────────────────────────────────
echo ""
hr
echo -e "${BOLD}${GREEN}  Setup complete!${RESET}"
hr
echo ""
echo -e "  Config : ${DIM}${CONFIG_PATH}${RESET}"
if [[ "$KEY_STORAGE" == "1" ]]; then
  echo -e "  Key    : ${DIM}stored as \${CROFAI_API_KEY} env var${RESET}"
else
  echo -e "  Key    : ${DIM}stored inline in opencode.json${RESET}"
fi
echo -e "  Models : kimi-k2.6, kimi-k2.5, glm-5.1, gemma-4, deepseek-v3.2, +"
echo ""
echo -e "  Next   : Open OpenCode and select ${BOLD}CrofAI${RESET} as your provider."
echo ""

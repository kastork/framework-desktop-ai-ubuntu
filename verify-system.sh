#!/bin/bash
#
# Script: verify-system.sh
# Purpose: Post-bootstrap/Ansible health gate for the lab server.
# Usage:   ./verify-system.sh
# Exit 1 if any hard check fails (warnings alone do not fail).
#

set -uo pipefail

GREEN='\033[0;32m'
RED='\033[0;31m'
YELLOW='\033[1;33m'
NC='\033[0m'

PASS=0
FAIL=0
WARN=0

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LOCAL_YML="${SCRIPT_DIR}/ansible/inventory/group_vars/all/local.yml"
EXPECTED_TTM_GB="${EXPECTED_TTM_GB:-90}"   # warn below this (default ansible ttm is 100)
FAST_MODEL="${VERIFY_FAST_MODEL:-nemotron-3-nano:4b}"
COMPLETION_TIMEOUT="${VERIFY_COMPLETION_TIMEOUT:-180}"

# Add admin user's pipx bin dir to PATH (amd-ttm, flm, etc.) so checks work under sudo
if [[ "$(id -u)" -eq 0 ]]; then
    _ADMIN_USER="${SUDO_USER:-}"
    if [[ -n "$_ADMIN_USER" && -d "/home/$_ADMIN_USER/.local/bin" ]]; then
        PATH="/home/$_ADMIN_USER/.local/bin:$PATH"
        export PATH
    fi
fi

check_pass() { echo -e "${GREEN}✓${NC} $1"; PASS=$((PASS + 1)); }
check_fail() { echo -e "${RED}✗${NC} $1"; FAIL=$((FAIL + 1)); }
check_warn() { echo -e "${YELLOW}⚠${NC} $1"; WARN=$((WARN + 1)); }

have_cmd() { command -v "$1" >/dev/null 2>&1; }

# Prefer /proc/modules: lsmod | grep -q trips pipefail on SIGPIPE.
module_loaded() { grep -qE "^${1} " /proc/modules 2>/dev/null; }

# Prefer LITELLM_KEY env; else litellm_master_key from local.yml (never print it).
load_litellm_key() {
    if [[ -n "${LITELLM_KEY:-}" ]]; then
        return 0
    fi
    if [[ -f "$LOCAL_YML" ]]; then
        LITELLM_KEY="$(
            python3 - "$LOCAL_YML" <<'PY' 2>/dev/null || true
import re, sys
text = open(sys.argv[1], encoding="utf-8").read()
m = re.search(r'(?m)^\s*litellm_master_key:\s*["\']?([^"\'#\n]+)', text)
print(m.group(1).strip() if m else "")
PY
        )"
        export LITELLM_KEY
    fi
}

echo "=== System Verification ==="
echo

# --- GPU / ROCm ---
echo "GPU / ROCm:"
if module_loaded amdgpu; then
    check_pass "amdgpu module loaded"
else
    check_fail "amdgpu module not loaded"
fi

if [[ -e /dev/kfd ]]; then
    check_pass "/dev/kfd exists"
else
    check_fail "/dev/kfd missing"
fi

if [[ -d /dev/dri ]]; then
    check_pass "/dev/dri present"
else
    check_fail "/dev/dri missing"
fi

if have_cmd rocminfo; then
    ROCM_OUTPUT=$(rocminfo 2>/dev/null || true)
    if echo "$ROCM_OUTPUT" | grep -q "gfx1151"; then
        check_pass "rocminfo detects gfx1151"
    elif have_cmd rocm-smi && rocm-smi --showproductname 2>/dev/null | grep -q "gfx1151"; then
        check_pass "rocm-smi detects gfx1151"
    else
        check_warn "rocminfo/rocm-smi could not detect gfx1151 (re-login for render/video groups?)"
    fi
else
    check_fail "rocminfo not installed"
fi

if have_cmd amd-ttm; then
    TTM_GB=$(amd-ttm 2>/dev/null | grep "pages limit" | grep -oP '[\d.]+(?= GB)' | head -1 || true)
    if [[ -n "${TTM_GB:-}" ]]; then
        TTM_INT=${TTM_GB%%.*}
        if [[ "$TTM_INT" -ge "$EXPECTED_TTM_GB" ]]; then
            check_pass "TTM configured: ${TTM_GB}GB"
        else
            check_warn "TTM only ${TTM_GB}GB (expected ≥ ${EXPECTED_TTM_GB}; reboot after amd-ttm --set?)"
        fi
    else
        check_warn "amd-ttm installed but could not read value"
    fi
else
    check_warn "amd-ttm not in PATH"
fi
echo

# --- NPU ---
echo "NPU:"
if module_loaded amdxdna; then
    check_pass "amdxdna module loaded"
else
    check_fail "amdxdna module not loaded"
fi

if [[ -e /dev/accel/accel0 ]]; then
    check_pass "/dev/accel/accel0 exists"
else
    check_fail "/dev/accel/accel0 missing"
fi

if have_cmd flm; then
    check_pass "FastFlowLM installed"
else
    check_warn "FastFlowLM not installed"
fi

if [[ "$(ulimit -l)" == "unlimited" ]]; then
    check_pass "memlock unlimited"
else
    check_warn "memlock not unlimited ($(ulimit -l)) — re-login after limits.d change"
fi
echo

# --- Inference services ---
echo "Inference Services:"
for unit in llama-swap litellm open-webui lemond; do
    if systemctl is-active --quiet "$unit"; then
        check_pass "$unit active"
    else
        check_fail "$unit not active"
    fi
done

# llama-swap API + models
LSWAP_MODELS=$(curl -sf --max-time 5 http://127.0.0.1:8080/v1/models 2>/dev/null || true)
if [[ -n "$LSWAP_MODELS" ]]; then
    check_pass "llama-swap /v1/models OK"
    LS_COUNT=$(echo "$LSWAP_MODELS" | python3 -c "import sys,json; print(len(json.load(sys.stdin).get('data',[])))" 2>/dev/null || echo 0)
    if [[ "${LS_COUNT:-0}" -gt 0 ]]; then
        check_pass "llama-swap lists ${LS_COUNT} model(s)"
    else
        check_fail "llama-swap returned empty model list"
    fi
else
    check_fail "llama-swap /v1/models not responding"
fi

# LiteLLM liveliness (no auth)
if curl -sf --max-time 5 http://127.0.0.1:4000/health/liveliness >/dev/null 2>&1; then
    check_pass "LiteLLM liveliness OK"
else
    check_fail "LiteLLM liveliness not responding"
fi

load_litellm_key
if [[ -z "${LITELLM_KEY:-}" ]]; then
    check_fail "LiteLLM master key not found (set LITELLM_KEY or ansible local.yml litellm_master_key)"
else
    # Unauthenticated must fail closed
    UNAUTH_CODE=$(curl -s -o /dev/null -w "%{http_code}" --max-time 5 http://127.0.0.1:4000/v1/models 2>/dev/null || echo "000")
    if [[ "$UNAUTH_CODE" == "401" || "$UNAUTH_CODE" == "403" ]]; then
        check_pass "LiteLLM rejects unauthenticated /v1/models (HTTP $UNAUTH_CODE)"
    else
        check_fail "LiteLLM /v1/models without auth returned HTTP $UNAUTH_CODE (want 401/403)"
    fi

    LT_MODELS=$(curl -sf --max-time 10 \
        -H "Authorization: Bearer ${LITELLM_KEY}" \
        http://127.0.0.1:4000/v1/models 2>/dev/null || true)
    if [[ -n "$LT_MODELS" ]]; then
        check_pass "LiteLLM authenticated /v1/models OK"
        LT_COUNT=$(echo "$LT_MODELS" | python3 -c "import sys,json; print(len(json.load(sys.stdin).get('data',[])))" 2>/dev/null || echo 0)
        if [[ "${LT_COUNT:-0}" -gt 0 ]]; then
            check_pass "LiteLLM lists ${LT_COUNT} model(s)"
        else
            check_fail "LiteLLM returned empty model list"
        fi
    else
        check_fail "LiteLLM authenticated /v1/models failed"
    fi
fi

# OpenRouter key (optional add-on)
if [[ -f /etc/litellm/openrouter_api_key ]]; then
    OR_KEY=$(sudo -n grep -oP 'OPENROUTER_API_KEY=\K.*' /etc/litellm/openrouter_api_key 2>/dev/null | head -1 | tr -d '[:space:]')
    if [[ -n "$OR_KEY" ]]; then
        OR_CODE=$(curl -s -o /dev/null -w "%{http_code}" --max-time 10 \
            -H "Authorization: Bearer ${OR_KEY}" \
            https://openrouter.ai/api/v1/models 2>/dev/null || echo "000")
        if [[ "$OR_CODE" == "200" ]]; then
            check_pass "OpenRouter API key valid"
        else
            check_fail "OpenRouter API key invalid or expired (HTTP $OR_CODE) — update /etc/litellm/openrouter_api_key"
        fi
    else
        check_fail "OpenRouter key file exists but OPENROUTER_API_KEY not found"
    fi
else
    check_warn "OpenRouter API key not set — frontier models (GLM-5.2, Claude, GPT-4.1, etc.) unavailable. See guides/openrouter.md"
fi

# Open WebUI HTTP
OWUI_CODE=$(curl -s -o /dev/null -w "%{http_code}" --max-time 5 http://127.0.0.1:3000 2>/dev/null || echo "000")
if [[ "$OWUI_CODE" == "200" ]]; then
    check_pass "Open WebUI HTTP 200"
else
    check_fail "Open WebUI HTTP $OWUI_CODE (want 200)"
fi

# Lemonade models
if curl -sf --max-time 10 http://127.0.0.1:13305/v1/models >/dev/null 2>&1; then
    check_pass "Lemonade /v1/models OK"
else
    check_fail "Lemonade /v1/models not responding"
fi

# Quick completion via llama-swap (loads model if cold — may take a minute)
if [[ -n "$LSWAP_MODELS" ]]; then
    echo "  (completion smoke: model=${FAST_MODEL}, timeout=${COMPLETION_TIMEOUT}s)"
    COMPLETION=$(curl -sf --max-time "$COMPLETION_TIMEOUT" \
        http://127.0.0.1:8080/v1/chat/completions \
        -H "Content-Type: application/json" \
        -d "{\"model\":\"${FAST_MODEL}\",\"messages\":[{\"role\":\"user\",\"content\":\"Reply with the single word: pong\"}],\"max_tokens\":16}" \
        2>/dev/null || true)
    if echo "$COMPLETION" | python3 -c "import sys,json; d=json.load(sys.stdin); assert d.get('choices')" 2>/dev/null; then
        check_pass "llama-swap chat completion (${FAST_MODEL})"
    else
        check_fail "llama-swap chat completion failed (model=${FAST_MODEL}; cold load? increase VERIFY_COMPLETION_TIMEOUT)"
    fi
fi
echo

# --- Models on disk ---
echo "Model files:"
if [[ -d /home/models ]]; then
    GGUF_N=$(find /home/models -maxdepth 1 -name '*.gguf' 2>/dev/null | wc -l)
    if [[ "$GGUF_N" -gt 0 ]]; then
        check_pass "/home/models has ${GGUF_N} GGUF file(s)"
    else
        check_fail "/home/models has no *.gguf files"
    fi
else
    check_fail "/home/models missing"
fi
echo

# --- Containers ---
echo "Containers:"
if have_cmd docker && systemctl is-active --quiet docker; then
    check_pass "Docker active"
else
    check_fail "Docker not active"
fi

if have_cmd gpu-docker; then
    check_pass "gpu-docker wrapper present"
else
    check_warn "gpu-docker not in PATH"
fi

if have_cmd podman; then
    check_pass "Podman installed"
else
    check_warn "Podman not installed"
fi

# Docker TLS (local client certs)
if [[ -f /etc/docker/certs/ca.pem && -f /etc/docker/certs/server-cert.pem ]]; then
    check_pass "Docker TLS server certs present"
else
    check_fail "Docker TLS server certs missing under /etc/docker/certs"
fi

CURRENT_USER="${SUDO_USER:-$USER}"
USER_HOME="${HOME:-/home/$CURRENT_USER}"
if [[ "$(id -u)" -eq 0 && -n "$CURRENT_USER" ]]; then
    USER_HOME="/home/$CURRENT_USER"
fi
CLIENT_CA="${DOCKER_CERT_PATH:-$USER_HOME/.docker}/ca.pem"
CLIENT_CERT="${DOCKER_CERT_PATH:-$USER_HOME/.docker}/cert.pem"
CLIENT_KEY="${DOCKER_CERT_PATH:-$USER_HOME/.docker}/key.pem"

if [[ -f "$CLIENT_CA" && -f "$CLIENT_CERT" && -f "$CLIENT_KEY" ]]; then
    if docker --tlsverify \
        --tlscacert="$CLIENT_CA" \
        --tlscert="$CLIENT_CERT" \
        --tlskey="$CLIENT_KEY" \
        -H=tcp://127.0.0.1:2376 \
        info >/dev/null 2>&1; then
        check_pass "Docker TLS API (localhost:2376) OK"
    else
        check_fail "Docker TLS API probe failed (certs or 2376 listener)"
    fi
else
    check_warn "Client Docker certs not in ~/.docker — skip TLS client probe"
fi
echo

# --- SSH ---
echo "SSH:"
if systemctl is-active --quiet ssh || systemctl is-active --quiet sshd; then
    check_pass "SSH service active"
else
    check_fail "SSH service not active"
fi
echo

# --- Firewall ---
echo "Firewall:"
if have_cmd ufw; then
    if sudo -n ufw status 2>/dev/null | grep -q "Status: active"; then
        check_pass "UFW active"
    elif sudo ufw status 2>/dev/null | grep -q "Status: active"; then
        check_pass "UFW active"
    else
        check_warn "UFW not active or sudo required to inspect"
    fi
else
    check_warn "ufw not installed"
fi
echo

# --- Groups ---
echo "User Groups:"
for group in docker video render; do
    if id -nG "$CURRENT_USER" 2>/dev/null | tr ' ' '\n' | grep -qx "$group"; then
        check_pass "$CURRENT_USER in $group"
    else
        check_fail "$CURRENT_USER not in $group"
    fi
done
echo

# --- Summary ---
echo "=== Summary ==="
echo -e "${GREEN}Passed: $PASS${NC}"
[[ $WARN -gt 0 ]] && echo -e "${YELLOW}Warnings: $WARN${NC}"
[[ $FAIL -gt 0 ]] && echo -e "${RED}Failed: $FAIL${NC}"

if [[ $FAIL -eq 0 ]]; then
    echo -e "\nVerification gate: ${GREEN}PASS${NC}"
    exit 0
fi

echo -e "\nVerification gate: ${RED}FAIL${NC} ($FAIL hard check(s))"
exit 1

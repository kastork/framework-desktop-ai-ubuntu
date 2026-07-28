#!/bin/bash
#
# Script: 02-user-ssh.sh
# Purpose: User creation and SSH configuration
# Prerequisites: 01-system-prep.sh completed, SSH keys prepared
# Usage: sudo ./02-user-ssh.sh
# Notes: SSH keys must be available before running this script
#

set -euo pipefail

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m'

log_info() { echo -e "${GREEN}==>${NC} $1"; }
log_warn() { echo -e "${YELLOW}WARNING:${NC} $1"; }
log_error() { echo -e "${RED}ERROR:${NC} $1"; }

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
if [[ ! -f "${SCRIPT_DIR}/config.sh" ]]; then
    log_error "config.sh not found. Copy the example and edit it:"
    echo "  cp ${SCRIPT_DIR}/config.example.sh ${SCRIPT_DIR}/config.sh" >&2
    exit 1
fi
# shellcheck source=config.sh
source "${SCRIPT_DIR}/config.sh"
if [[ "${USERNAME:-}" == "CHANGE_ME" ]]; then
    log_error "Edit config.sh and set your own values (USERNAME is still 'CHANGE_ME')."
    exit 1
fi

if [[ $EUID -ne 0 ]]; then
   log_error "This script must be run as root (use sudo)"
   exit 1
fi

create_user() {
    if id "${USERNAME}" &>/dev/null; then
        log_info "User ${USERNAME} already exists"
    else
        log_info "Creating user ${USERNAME}..."
        useradd -m -s /bin/bash -c "${USER_FULL_NAME}" "${USERNAME}"
        log_info "✓ User ${USERNAME} created"
    fi
}

configure_groups() {
    log_info "Adding ${USERNAME} to groups..."
    # The Ansible Docker role creates the docker group when it installs Docker,
    # then adds this user to it.
    usermod -aG sudo,video,render "${USERNAME}"
    log_info "✓ Groups configured: $(groups ${USERNAME})"
}

configure_sudo() {
    log_info "Configuring passwordless sudo..."
    echo "${USERNAME} ALL=(ALL) NOPASSWD: ALL" > /etc/sudoers.d/${USERNAME}
    chmod 0440 /etc/sudoers.d/${USERNAME}
    log_info "✓ Passwordless sudo configured"
}

deploy_ssh_keys() {
    local user_home=$(eval echo ~${USERNAME})
    local ssh_dir="${user_home}/.ssh"
    local authorized_keys="${ssh_dir}/authorized_keys"
    
    log_info "Setting up SSH directory..."
    mkdir -p "${ssh_dir}"
    chmod 700 "${ssh_dir}"
    
    # Preserve keys already provisioned with ssh-copy-id or by the installer.
    if [[ -s "${authorized_keys}" ]]; then
        chmod 600 "${authorized_keys}"
        chown -R ${USERNAME}:${USERNAME} "${ssh_dir}"
        log_info "✓ SSH keys already deployed"
        return 0
    fi
    
    touch "${authorized_keys}"

    if [[ -n "${SSH_PUBLIC_KEY:-}" ]]; then
        log_info "Installing client public key from config.sh..."
        printf '%s\n' "${SSH_PUBLIC_KEY}" >> "${authorized_keys}"
    elif [[ -s /root/.ssh/authorized_keys ]]; then
        log_info "Copying keys from /root/.ssh/authorized_keys..."
        cat /root/.ssh/authorized_keys >> "${authorized_keys}"
    fi
    
    chmod 600 "${authorized_keys}"
    chown -R ${USERNAME}:${USERNAME} "${ssh_dir}"

    if [[ ! -s "${authorized_keys}" ]]; then
        log_error "No client SSH public key is authorized for ${USERNAME}."
        log_error "Set SSH_PUBLIC_KEY in config.sh or run ssh-copy-id from your client, then rerun this script."
        return 1
    fi

    log_info "✓ SSH directory configured"
}

configure_sshd() {
    log_info "Configuring SSH daemon..."

    install -d -m 0755 /etc/ssh/sshd_config.d
    cat > /etc/ssh/sshd_config.d/00-framework-hardening.conf <<'EOF'
PermitRootLogin no
PasswordAuthentication no
KbdInteractiveAuthentication no
PubkeyAuthentication yes
EOF

    if ! sshd -t; then
        log_error "SSH configuration validation failed; the SSH service was not restarted."
        return 1
    fi

    local effective_config
    effective_config="$(sshd -T -C "user=${USERNAME},host=$(hostname),addr=127.0.0.1")"
    for setting in \
        "permitrootlogin no" \
        "passwordauthentication no" \
        "kbdinteractiveauthentication no" \
        "pubkeyauthentication yes"; do
        if ! grep -Fxq "${setting}" <<< "${effective_config}"; then
            log_error "SSH setting is not effective: ${setting}"
            log_error "The SSH service was not restarted. Check /etc/ssh/sshd_config and sshd_config.d includes."
            return 1
        fi
    done

    log_info "✓ Effective SSH key-only policy validated"
}

restart_sshd() {
    log_info "Restarting SSH service..."
    systemctl restart ssh
    log_info "✓ SSH service restarted"
}

verify_setup() {
    log_info "Verifying setup..."
    
    # Check user exists
    if id "${USERNAME}" &>/dev/null; then
        log_info "✓ User ${USERNAME} exists"
    else
        log_error "User ${USERNAME} not found"
        return 1
    fi
    
    # Check groups
    if groups "${USERNAME}" | grep -q "sudo"; then
        log_info "✓ User in sudo group"
    else
        log_warn "User not in sudo group"
    fi
    
    # Check SSH service
    if systemctl is-active --quiet ssh; then
        log_info "✓ SSH service active"
    else
        log_error "SSH service not active"
        return 1
    fi
}

main() {
    log_info "Starting user and SSH configuration..."
    log_info "Configuration: User=${USERNAME}"
    
    create_user
    configure_groups
    configure_sudo
    deploy_ssh_keys
    configure_sshd
    restart_sshd
    verify_setup
    
    log_info "User and SSH configuration completed successfully"
    log_info ""
    log_info "IMPORTANT: Test SSH access before ending this server session!"
    log_info "  From your client machine: ssh -o PasswordAuthentication=no -o KbdInteractiveAuthentication=no ${USERNAME}@SERVER_IP_OR_HOSTNAME"
    log_info ""
    log_info "Next: cd ~/setup/ansible && ansible-playbook playbooks/site.yml"
    log_info "Note: group assignments take effect in a new login session. The Ansible Docker role adds the docker group membership later."
}

main "$@"

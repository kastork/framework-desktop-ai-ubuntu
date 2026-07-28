#!/bin/bash
#
# Script: 01-system-prep.sh
# Purpose: System preparation and Ansible installation
# Prerequisites: Ubuntu 26.04 LTS Server with network connectivity
# Usage: sudo ./01-system-prep.sh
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

main() {
    log_info "Starting system preparation..."
    log_info "Configuration: Timezone=${TIMEZONE}, Hostname=${HOSTNAME}"
    
    # Update system
    log_info "Updating package lists..."
    apt update
    
    log_info "Upgrading installed packages..."
    DEBIAN_FRONTEND=noninteractive apt upgrade -y
    
    # Install essential packages
    log_info "Installing essential packages..."
    DEBIAN_FRONTEND=noninteractive apt install -y \
        curl \
        wget \
        git \
        vim \
        htop \
        build-essential \
        software-properties-common \
        apt-transport-https \
        ca-certificates \
        gnupg \
        lsb-release \
        unzip \
        openssh-server

    log_info "Enabling SSH service..."
    systemctl enable --now ssh
    
    # Install Python 3 and pip
    log_info "Installing Python 3 and pip..."
    DEBIAN_FRONTEND=noninteractive apt install -y \
        python3 \
        python3-pip \
        python3-venv

    # Install Ansible
    log_info "Installing Ansible..."
    DEBIAN_FRONTEND=noninteractive apt install -y \
        ansible \
        ansible-core
    
    # Configure timezone
    log_info "Setting timezone to ${TIMEZONE}..."
    timedatectl set-timezone "${TIMEZONE}"
    
    # Set hostname
    log_info "Setting hostname to ${HOSTNAME}..."
    hostnamectl set-hostname "${HOSTNAME}"
    
    # Verify installations
    log_info "Verifying installations..."
    log_info "✓ Python: $(python3 --version)"
    log_info "✓ Ansible: $(ansible --version | head -1)"
    log_info "✓ Timezone: $(timedatectl | grep "Time zone" | awk '{print $3}')"
    log_info "✓ Hostname: $(hostname)"
    log_info "✓ SSH service: $(systemctl is-active ssh)"
    
    log_info "System preparation completed successfully"
    log_info "Next: Reboot, sign back in, then run 02-user-ssh.sh"
}

main "$@"

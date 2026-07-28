#!/bin/bash
#
# Bootstrap Configuration (EXAMPLE)
#
# Copy this file to config.sh and edit before running the bootstrap scripts:
#   cp config.example.sh config.sh
#   nano config.sh
#
# DO NOT run the bootstrap scripts with these placeholder values unchanged.
# The scripts will refuse to run if USERNAME is still "CHANGE_ME".
#

# System Configuration
TIMEZONE="America/Your_City"
HOSTNAME="framework"

# User Configuration
USERNAME="CHANGE_ME"
USER_FULL_NAME="CHANGE_ME"
# Paste the public key from your client machine (usually ~/.ssh/id_ed25519.pub).
# This may remain empty if USERNAME already has a non-empty authorized_keys file.
SSH_PUBLIC_KEY=""

# Container Runtime Configuration
INSTALL_DOCKER="yes"
INSTALL_PODMAN="yes"

# Ansible Configuration
ANSIBLE_USER="${USERNAME}"

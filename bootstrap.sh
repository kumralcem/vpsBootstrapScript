#!/bin/bash

# Idempotent bootstrap script for Ubuntu VPS.
# Run as root. Optionally set:
#   PUBKEY            – your SSH public key (if not injected)
#   DOTFILES_REPO     – git URL of your dotfiles (optional)
#   DOTFILES_BRANCH   – branch of your dotfiles (optional)
# Usage:
#   ./bootstrap.sh

set -euo pipefail
LOG_TAG="vps-bootstrap"

log() {
  echo "[$(date '+%Y-%m-%d %H:%M:%S')] $1"
  logger -t "$LOG_TAG" "$1"
}

ask_for_inputs() {
  # Prompt for hostname
  local default_host="myvps"
  read -rp "Enter hostname [${default_host}]: " input
  HOSTNAME_INPUT=${input:-$default_host}

  # Prompt for admin username
  local default_user="adminuser"
  read -rp "Enter admin username [${default_user}]: " input
  ADMIN_USER=${input:-$default_user}
}

set_hostname() {
  local hostname="$1"
  if [ "$(hostname)" != "$hostname" ]; then
    log "Setting hostname to $hostname"
    hostnamectl set-hostname "$hostname"
    sed -i "s/^127.0.1.1.*/127.0.1.1 $hostname/" /etc/hosts
  else
    log "Hostname already $hostname"
  fi
}

create_admin_user() {
  local user="$1"
  if ! id "$user" &>/dev/null; then
    log "Creating user $user"
    useradd -m -s /bin/bash "$user"
    passwd -d "$user"
    usermod -aG sudo "$user"
  else
    log "User $user exists"
  fi
}

install_ssh_key() {
  local user="$1"
  local ak="/home/$user/.ssh/authorized_keys"
  mkdir -p "$(dirname "$ak")"
  touch "$ak"
  chown "$user:$user" "$ak"
  chmod 600 "$ak"

  if [ -f /root/.ssh/authorized_keys ]; then
    log "Copying provider SSH key to $user"
    grep -Fvx -f "$ak" /root/.ssh/authorized_keys \
      | while read -r key; do
          echo "$key" >>"$ak"
        done
  fi

  if [ -n "${PUBKEY-}" ] && ! grep -qxF "$PUBKEY" "$ak"; then
    log "Installing PUBKEY for $user"
    echo "$PUBKEY" >>"$ak"
  fi
}

secure_ssh() {
  local user="$1"
  local cfg="/etc/ssh/sshd_config"
  log "Securing SSH"
  grep -qxF "PermitRootLogin no" "$cfg" \
    || echo "PermitRootLogin no" >>"$cfg"
  grep -qxF "PasswordAuthentication no" "$cfg" \
    || echo "PasswordAuthentication no" >>"$cfg"
  install_ssh_key "$user"
  systemctl reload ssh
}

update_packages() {
  log "Updating & upgrading packages"
  apt-get update -y
  apt-get upgrade -y
}

install_tools() {
  log "Installing essential tools"
  local pkgs=(vim htop unzip zip curl wget net-tools)
  for pkg in "${pkgs[@]}"; do
    dpkg -l "$pkg" &>/dev/null || apt-get install -y "$pkg"
  done
}

configure_firewall() {
  log "Configuring UFW"
  apt-get install -y ufw
  ufw --force reset
  ufw default deny incoming
  ufw default allow outgoing
  ufw allow 22/tcp
  ufw allow 80/tcp
  ufw allow 443/tcp
  ufw --force enable
}

enable_auto_updates() {
  log "Enabling unattended-upgrades"
  apt-get install -y unattended-upgrades
  dpkg-reconfigure --priority=low unattended-upgrades
  local cfg="/etc/apt/apt.conf.d/50unattended-upgrades"
  sed -i 's|^Unattended-Upgrade::Automatic-Reboot .*|Unattended-Upgrade::Automatic-Reboot "true";|' "$cfg"
  sed -i 's|^//Unattended-Upgrade::Automatic-Reboot-Time.*|Unattended-Upgrade::Automatic-Reboot-Time "02:00";|' "$cfg"
}

apply_hardening() {
  log "Applying sysctl hardening"
  local sysctl="/etc/sysctl.conf"
  for line in \
    "net.ipv4.ip_forward=0" \
    "net.ipv4.conf.all.accept_redirects=0" \
    "net.ipv4.conf.all.send_redirects=0" \
    "kernel.randomize_va_space=2" \
    "vm.swappiness=10" \
    "fs.suid_dumpable=0"; do
    grep -qxF "$line" "$sysctl" || echo "$line" >>"$sysctl"
  done
  sysctl -p
}

install_fail2ban() {
  log "Installing Fail2Ban"
  apt-get install -y fail2ban
  cat >/etc/fail2ban/jail.d/sshd.local <<EOF
[sshd]
enabled = true
port    = ssh
filter  = sshd
logpath = /var/log/auth.log
maxretry = 5
EOF
  systemctl enable --now fail2ban
}

install_timesync() {
  log "Installing Chrony"
  apt-get install -y chrony
  systemctl enable --now chrony
}

install_intrusion_detection() {
  log "Installing auditd & logwatch"
  apt-get install -y auditd logwatch
  systemctl enable --now auditd
}

import_dotfiles() {
  local user="$1"
  local repo="${DOTFILES_REPO:-}"
  local branch="${DOTFILES_BRANCH:-}"
  [ -z "$repo" ] && { log "Skipping dotfiles import"; return; }
  log "Importing dotfiles from $repo"
  local dest="/home/$user/dotfiles"
  if [ -d "$dest/.git" ]; then
    git -C "$dest" pull
  else
    if [ -n "$branch" ]; then
      git clone --branch "$branch" "$repo" "$dest"
    else
      git clone "$repo" "$dest"
    fi
    chown -R "$user:$user" "$dest"
  fi
  for file in "$dest"/.*; do
    local base=$(basename "$file")
    case "$base" in .|..|.git) continue ;; esac
    local link="/home/$user/$base"
    [ -L "$link" ] && [ "$(readlink "$link")" = "$file" ] && continue
    [ -e "$link" ] && mv "$link" "$link".bak
    ln -sf "$file" "$link"
    chown -h "$user:$user" "$link"
  done
}

main() {
  [ "$(id -u)" -eq 0 ] || { log "Must run as root"; exit 1; }
  ask_for_inputs
  log "Bootstrap start"
  set_hostname "$HOSTNAME_INPUT"
  create_admin_user "$ADMIN_USER"
  secure_ssh "$ADMIN_USER"
  update_packages
  install_tools
  configure_firewall
  enable_auto_updates
  apply_hardening
  install_fail2ban
  install_timesync
  install_intrusion_detection
  import_dotfiles "$ADMIN_USER"
  log "Bootstrap complete"
}

main
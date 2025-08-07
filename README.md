# VPS Bootstrap Script

This repository contains an idempotent Bash script to provision and harden a fresh Ubuntu VPS from zero. You can drop it into a Git-tracked repo, push changes, and invoke it on any new server to reproduce the exact same setup.

## Key Features

1. Set system hostname  
2. Create a non-root administrative user with sudo  
3. Secure SSH (disable root login & password auth, import SSH keys)  
4. Update & upgrade all packages  
5. Install essential tools (vim, htop, curl, etc.)  
6. Configure UFW firewall (default deny incoming; allow 22, 80, 443)  
7. Enable unattended security updates with auto-reboot  
8. Apply basic sysctl hardening & kernel tweaks  
9. Install and configure Fail2Ban  
10. Install Chrony for time synchronization  
11. Install auditd & logwatch for intrusion detection  
12. Optional dotfiles import (via a Git repo)  

Every step is wrapped in a function, logs its actions, and checks before applying changes—so you can safely re-run.

---

## Prerequisites

- A fresh Ubuntu VPS (18.04, 20.04, 22.04+)  
- Root SSH access  
- Internet connection  
- Git installed on the VPS (will be installed by the script if missing)  

---

## Environment Variables

- `PUBKEY` (optional)  
  Your SSH public key (if your cloud provider didn’t inject one).

- `DOTFILES_REPO` (optional)  
  Git URL of your dotfiles repo, e.g. `git@github.com:you/dotfiles.git`.

- `DOTFILES_BRANCH` (optional)  
  Branch to clone from your dotfiles repo (defaults to the remote default).

---

## Configuration

Edit `bootstrap.sh` to customize:

- UFW rules in `configure_firewall()` if you need additional ports  

Ensure the script is executable:

```bash
chmod +x bootstrap.sh
```

---

## Usage

1. Clone or initialize your local repo:

   ```bash
   mkdir vps-bootstrap && cd vps-bootstrap
   git init
   cp /path/to/bootstrap.sh .
   git add bootstrap.sh
   git commit -m "Initial bootstrap script"
   ```

2. Push to your remote:

   ```bash
   git remote add origin git@github.com:youruser/vps-bootstrap.git
   git push -u origin master
   ```

3. On a fresh Ubuntu VPS:

   ```bash
   ssh root@VPS_IP

   # Ensure Git is available
   apt-get update -y
   apt-get install -y git

   # Clone your bootstrap repo
   git clone git@github.com:youruser/vps-bootstrap.git
   cd vps-bootstrap

   # Run the bootstrap script
   PUBKEY="ssh-rsa AAAA… your@key" \
   DOTFILES_REPO="git@github.com:youruser/dotfiles.git" \
   DOTFILES_BRANCH="main" \
   ./bootstrap.sh
   ```

4. When complete, exit root and SSH in as your new admin user:

   ```bash
   ssh adminuser@VPS_IP
   ```

---

## Re-running & Updates

Pull any updates from your Git repo and re-run the script to apply new changes. Its idempotent checks guarantee it won’t duplicate entries or break existing configs.

---

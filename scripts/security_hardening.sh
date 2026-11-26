#!/usr/bin/env bash
# Linux Server Security Hardening - RHEL 9/10
# Review the settings before running on production systems.

set -Eeuo pipefail
IFS=$'\n\t'

LOG_DIR="./logs"
BACKUP_ROOT="./backup"
REPORT_DIR="./reports"
TIMESTAMP="$(date +%Y%m%d_%H%M%S)"
LOG_FILE="${LOG_DIR}/hardening_${TIMESTAMP}.log"
BACKUP_DIR="${BACKUP_ROOT}/${TIMESTAMP}"
REPORT_FILE="${REPORT_DIR}/security_audit_${TIMESTAMP}.txt"

mkdir -p "$LOG_DIR" "$BACKUP_ROOT" "$REPORT_DIR"

log() {
  printf '[%s] %s\n' "$(date '+%F %T')" "$*" | tee -a "$LOG_FILE"
}

require_root() {
  if [[ "$EUID" -ne 0 ]]; then
    echo "Please run as root: sudo $0"
    exit 1
  fi
}

check_os() {
  if [[ ! -r /etc/os-release ]]; then
    echo "Cannot identify operating system."
    exit 1
  fi
  # shellcheck disable=SC1091
  source /etc/os-release
  if [[ "${ID:-}" != "rhel" || "${VERSION_ID%%.*}" != "9" && "${VERSION_ID%%.*}" != "10" ]]; then
    echo "This script is intended for RHEL 9 or RHEL 10. Detected: ${PRETTY_NAME:-unknown}"
    exit 1
  fi
}

backup_configs() {
  log "Creating configuration backup at $BACKUP_DIR"
  mkdir -p "$BACKUP_DIR"
  local paths=()
  for path in /etc/ssh /etc/selinux /etc/firewalld /etc/security; do
    [[ -e "$path" ]] && paths+=("$path")
  done
  if (("${#paths[@]}" > 0)); then
    tar -czf "$BACKUP_DIR/configs.tar.gz" "${paths[@]}" 2>>"$LOG_FILE"
    log "Configuration backup created."
  fi
}

audit_system() {
  {
    echo "RHEL Security Audit"
    echo "Generated: $(date)"
    echo "Host: $(hostname -f 2>/dev/null || hostname)"
    echo "OS: $(grep '^PRETTY_NAME=' /etc/os-release | cut -d= -f2- | tr -d '"')"
    echo
    echo "=== SELinux ==="
    getenforce 2>&1 || true
    echo
    echo "=== Firewall ==="
    if command -v firewall-cmd >/dev/null 2>&1; then
      firewall-cmd --state 2>&1 || true
      firewall-cmd --list-all 2>&1 || true
    else
      echo "firewalld not installed"
    fi
    echo
    echo "=== SSH effective settings ==="
    sshd -T 2>/dev/null | grep -E '^(permitrootlogin|maxauthtries|logingracetime|x11forwarding) ' || true
    echo
    echo "=== Pending package updates ==="
    dnf check-update 2>&1 || true
    echo
    echo "=== Failed systemd services ==="
    systemctl --failed --no-legend 2>&1 || true
  } | tee "$REPORT_FILE"
  log "Audit report saved to $REPORT_FILE"
}

harden_ssh() {
  local conf="/etc/ssh/sshd_config.d/00-local-hardening.conf"
  mkdir -p /etc/ssh/sshd_config.d
  cat > "$conf" <<'EOF'
# Managed by linux-server-security-hardening
PermitRootLogin no
MaxAuthTries 4
LoginGraceTime 30
X11Forwarding no
EOF

  if sshd -t; then
    if systemctl reload sshd; then
      log "SSH hardening applied and sshd reloaded."
    else
      log "ERROR: sshd reload failed. Restore the backup before continuing."
      return 1
    fi
  else
    log "ERROR: SSH configuration validation failed. Removing new drop-in."
    rm -f "$conf"
    return 1
  fi
}

configure_firewall() {
  dnf install -y firewalld
  systemctl enable --now firewalld
  # Keep the standard SSH service allowed to avoid locking out remote admins.
  firewall-cmd --permanent --add-service=ssh
  firewall-cmd --reload
  log "firewalld enabled; SSH service allowed. Review other required ports manually."
}

configure_selinux() {
  dnf install -y policycoreutils
  if grep -Eq '^SELINUX=disabled' /etc/selinux/config; then
    sed -i 's/^SELINUX=disabled/SELINUX=enforcing/' /etc/selinux/config
    log "SELinux set to enforcing in config. A reboot may be required."
  else
    sed -i 's/^SELINUX=permissive/SELINUX=enforcing/' /etc/selinux/config
    if command -v setenforce >/dev/null 2>&1; then
      setenforce 1 || log "Could not enable enforcing mode immediately; check SELinux status."
    fi
    log "SELinux enforcing configuration applied."
  fi
}

configure_password_quality() {
  dnf install -y libpwquality
  mkdir -p /etc/security/pwquality.conf.d
  cat > /etc/security/pwquality.conf.d/99-local-hardening.conf <<'EOF'
# Managed by linux-server-security-hardening
minlen = 12
minclass = 3
retry = 3
EOF
  log "Password quality policy file created. Verify PAM integration for your environment."
}

update_system() {
  log "Applying available package updates."
  dnf upgrade -y
  log "Package update completed."
}

disable_optional_services() {
  local service
  for service in cups avahi-daemon bluetooth rpcbind; do
    if systemctl list-unit-files "${service}.service" --no-legend 2>/dev/null | grep -q "${service}.service"; then
      systemctl disable --now "$service" 2>/dev/null || log "Could not disable $service (may be absent or required)."
      log "Attempted to disable $service."
    fi
  done
  log "Review service dependencies before disabling services on production hosts."
}

apply_hardening() {
  backup_configs
  harden_ssh
  configure_firewall
  configure_selinux
  configure_password_quality
  disable_optional_services
  update_system
  audit_system
  log "Hardening workflow finished. Review logs and audit report."
}

show_menu() {
  cat <<'EOF'

=========================================
 RHEL 9/10 Linux Server Security Hardening
=========================================
1) Run security audit only
2) Apply security hardening
3) Exit
EOF
  read -r -p "Choose an option [1-3]: " choice
  case "$choice" in
    1) audit_system ;;
    2)
      echo "WARNING: This changes SSH, firewall, SELinux, password policy and packages."
      read -r -p "Continue? Type YES: " confirm
      [[ "$confirm" == "YES" ]] || { echo "Cancelled."; return; }
      apply_hardening
      ;;
    3) exit 0 ;;
    *) echo "Invalid option." ;;
  esac
}

require_root
check_os
show_menu

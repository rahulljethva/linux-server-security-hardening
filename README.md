# Linux Server Security Hardening (RHEL 9/10)

A Bash-based system administration project that audits and applies selected baseline security settings on Red Hat Enterprise Linux 9 and 10.

## Features

- Security audit report for SELinux, firewalld, SSH settings, pending updates, and failed systemd services.
- Timestamped backups of selected configuration directories before hardening.
- SSH baseline: disables direct root login, limits authentication attempts, sets a login grace period, and disables X11 forwarding.
- Enables firewalld and explicitly allows the standard SSH service.
- Configures SELinux for enforcing mode.
- Adds a password-quality policy file using `libpwquality`.
- Offers optional disabling of commonly unused services.
- Updates installed packages with DNF.
- Writes execution logs and an audit report.

## Supported platform

- Red Hat Enterprise Linux 9
- Red Hat Enterprise Linux 10

The script intentionally checks for `ID=rhel`; derivatives such as Rocky Linux, AlmaLinux, and CentOS Stream are not currently targeted.

## Project structure

```text
linux-server-security-hardening/
├── scripts/
│   └── security_hardening.sh
├── logs/
├── backup/
├── reports/
├── .gitignore
└── README.md
```

## Requirements

- RHEL 9 or RHEL 10
- Bash
- Root or sudo access
- DNF and systemd
- Network access for package installation and updates

## Installation and usage

Clone the repository:

```bash
git clone https://github.com/rahulljethva/linux-server-security-hardening.git
cd linux-server-security-hardening
```

Make the script executable:

```bash
chmod +x scripts/security_hardening.sh
```

Run it:

```bash
sudo ./scripts/security_hardening.sh
```

Choose:
1. **Run security audit only** — collects current system information and creates a report.
2. **Apply security hardening** — backs up selected configuration directories, applies the settings, updates packages, and generates a report.
3. **Exit**

## Important safety notes

- Test in a disposable RHEL virtual machine before using this on any important server.
- Applying hardening changes SSH access, firewall rules, SELinux configuration, password-quality settings, services, and installed packages.
- Keep an active console or out-of-band access session when changing SSH or firewall settings.
- The script allows the standard SSH service, but it cannot know every application's required ports. Add required services/ports before applying firewall changes.
- If SSH uses a non-standard port, update the firewall rules before running the hardening option.
- SELinux may require a reboot when changing from disabled mode to enforcing mode.
- The password quality file alone does not guarantee PAM enforcement; verify the PAM configuration and your organization's password policy.
- Disabling services may affect workloads. Review service dependencies first.
- This project is a learning baseline, not a compliance certification or a substitute for a security assessment.

## Output

Runtime output is created in the project directory:
- `logs/` — timestamped execution logs
- `backup/` — timestamped configuration archives
- `reports/` — security audit reports

## Disclaimer

Use at your own risk. Review the script and adapt it to your environment before execution.

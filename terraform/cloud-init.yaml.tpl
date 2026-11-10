#cloud-config
# -----------------------------------------------------------------------------
# Minimal cloud-init bootstrap for the Linux Server Hardening Toolkit.
#
# This bootstraps ONLY what is needed to get an admin login and a baseline:
#   * create a sudo-capable admin user
#   * inject the provided SSH public keys
#   * install ufw + fail2ban
#   * disable root/password SSH auth via a drop-in file
#
# Full host hardening (firewall policy, SSH tuning, auto-updates, backups,
# monitoring) is performed afterwards by the Ansible playbook in ../ansible.
# -----------------------------------------------------------------------------

users:
  - name: ${admin_user}
    gecos: "Hardening toolkit admin"
    groups: [sudo]
    shell: /bin/bash
    sudo: "ALL=(ALL) NOPASSWD:ALL"
    lock_passwd: true
    ssh_authorized_keys:
%{ for key in ssh_public_keys ~}
      - "${key}"
%{ endfor ~}

# Refresh the package index but do not force a full upgrade here.
package_update: true
package_upgrade: false

# Minimal baseline; the Ansible playbook configures these properly.
packages:
  - ufw
  - fail2ban

# Disable root login and password authentication at the drop-in layer, leaving
# the main sshd_config untouched. Ansible applies the definitive SSH policy.
write_files:
  - path: /etc/ssh/sshd_config.d/99-cloud-init.conf
    owner: root:root
    permissions: "0644"
    content: |
      # Managed by cloud-init — hardening-toolkit
      PermitRootLogin no
      PasswordAuthentication no
      ChallengeResponseAuthentication no
      KbdInteractiveAuthentication no
      PubkeyAuthentication yes

runcmd:
  - systemctl restart ssh || systemctl restart sshd

final_message: "hardening-toolkit cloud-init finished after $UPTIME seconds"

# /etc/fail2ban/jail.d/acma-sshd.local
[DEFAULT]
bantime = 3600
findtime = 600
maxretry = 5
ignoreip = 127.0.0.1/8 ::1 __IGNORE_IPS__

[sshd]
enabled = true
port = __SSH_PORT__
mode = normal

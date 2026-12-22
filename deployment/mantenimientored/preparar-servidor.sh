#!/usr/bin/env bash
# Prepara el VPS: actualizaciones, Docker, cortafuegos y SSH solo con clave. Idempotente. Ejecutar como root.
set -euo pipefail
export DEBIAN_FRONTEND=noninteractive
USUARIO=${USUARIO:-ubuntu}

# No se cierra la contraseña si no hay antes una clave con la que entrar.
[ -s "/home/$USUARIO/.ssh/authorized_keys" ] || { echo "Falta la clave SSH de $USUARIO: no se toca nada" >&2; exit 1; }

apt-get update -q
apt-get -y -q -o Dpkg::Options::=--force-confold full-upgrade
apt-get install -y -q ca-certificates curl git openssl ufw unattended-upgrades restic

if ! command -v docker > /dev/null; then
  install -m 755 -d /etc/apt/keyrings
  curl -fsSL https://download.docker.com/linux/ubuntu/gpg -o /etc/apt/keyrings/docker.asc
  . /etc/os-release
  echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.asc] https://download.docker.com/linux/ubuntu $VERSION_CODENAME stable" > /etc/apt/sources.list.d/docker.list
  apt-get update -q
  apt-get install -y -q docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin
fi

if [ ! -e /swapfile ]; then
  fallocate -l 4G /swapfile; chmod 600 /swapfile; mkswap /swapfile > /dev/null; swapon /swapfile
  echo '/swapfile none swap sw 0 0' >> /etc/fstab
fi

cat > /etc/ssh/sshd_config.d/00-mantenimientored.conf <<'F'
PasswordAuthentication no
KbdInteractiveAuthentication no
PermitRootLogin no
X11Forwarding no
MaxAuthTries 3
F
sshd -t
systemctl reload ssh

cat > /etc/apt/apt.conf.d/20auto-upgrades <<'F'
APT::Periodic::Update-Package-Lists "1";
APT::Periodic::Unattended-Upgrade "1";
F

# Docker publica puertos por delante de ufw: por eso Compose solo expone 80 y 443.
ufw default deny incoming
ufw default allow outgoing
ufw allow 22/tcp
ufw allow 80/tcp
ufw allow 443
ufw --force enable
echo "Servidor preparado"
[ ! -e /var/run/reboot-required ] || echo "REINICIO PENDIENTE"

#!/usr/bin/env bash
set -euo pipefail

uid=${DEV_UID:-1000}
gid=${DEV_GID:-${uid}}

init_volume() {
  local target="$1" source="/usr/src/dev-server/$2" owner="$3"
  if [[ -z $(ls -A "$target") ]]; then
    chown -R "$owner" "$source"
    cp -a "$source/." "$target/"
  fi
  chown "$owner" "$target"
}

# Setup locale
if [[ -n "${LOCALES:-}" ]]; then
  tmp=$(mktemp)
  awk '
    BEGIN { n = split(ENVIRON["LOCALES"], locales) }
    { for (i = 1; i <= n; i++) if (index($0, "#" locales[i] " ") == 1) { $0 = substr($0, 2); break } }
    1
  ' /etc/locale.gen >"$tmp"
  cat "$tmp" >/etc/locale.gen
  rm -f "$tmp"
  locale-gen
fi

# Setup auto update
touch /var/log/auto-update.log /var/log/auto-cleanup.log
chown root:wheel /var/log/auto-update.log /var/log/auto-cleanup.log
chmod 0664 /var/log/auto-update.log /var/log/auto-cleanup.log
echo -n "running auto update… " &&
  sudo -u auradmin flock -n /tmp/auto-update.lock auto-update.sh >/var/log/auto-update.log 2>&1 &&
  echo done. ||
  (
    echo
    cat /var/log/auto-update.log; exit 1
  )

# Setup dev user
init_volume /home/dev home "$uid:$gid"
groupmod -g "$gid" dev
usermod -u "$uid" dev
usermod -d /home/dev dev

# Setup SSH
rm -rf /etc/ssh/ssh_host_*_key
ssh-keygen -t ed25519 -N '' -f /etc/ssh/ssh_host_ed25519_key >/dev/null
ssh_authorized_keys=""
if [[ -n "${SSH_AUTHORIZED_KEYS_FILE:-}" ]]; then
  if [[ -r "${SSH_AUTHORIZED_KEYS_FILE}" ]]; then
    ssh_authorized_keys+="$(cat "${SSH_AUTHORIZED_KEYS_FILE}")"$'\n'
  else
    echo ${SSH_AUTHORIZED_KEYS_FILE} is not readable >&2
    exit 1
  fi
fi
if [[ -n "${SSH_AUTHORIZED_KEYS:-}" ]]; then
  ssh_authorized_keys+="${SSH_AUTHORIZED_KEYS}"$'\n'
fi
if [[ -n "${ssh_authorized_keys}" ]]; then
  install -dm 0700 -o dev -g dev /home/dev/.ssh
  printf '%s\n' "${ssh_authorized_keys}" >/home/dev/.ssh/authorized_keys
  chown dev: /home/dev/.ssh/authorized_keys
  chmod 0600 /home/dev/.ssh/authorized_keys
fi
unset SSH_AUTHORIZED_KEYS_FILE SSH_AUTHORIZED_KEYS ssh_authorized_keys

# Setup supervisor
sed -i \
  -e "/^username=/s/changeme/$(tr -dc 'a-zA-Z0-9' </dev/urandom | head -c 20)/" \
  -e "/^password=/s/changeme/$(tr -dc 'a-zA-Z0-9' </dev/urandom | head -c 20)/" \
  /etc/supervisord.conf

exec "$@"

FROM archlinux

# Setup pacman
RUN sed -i \
  -e '/^NoExtract.*usr\/share\/\(man\|info\)/s/^/#/' \
  -e '/^NoExtract.*\(locale\|i18n\)/s/^/#/' \
  /etc/pacman.conf
RUN pacman -Syu --noconfirm \
  && pacman -S --noconfirm $(pacman -Qnq)

# Prepare yay installation
RUN pacman -S --noconfirm base-devel git
RUN useradd -rmd /var/lib/auradmin -G wheel auradmin \
  && echo 'auradmin ALL=(root) NOPASSWD: ALL' >/etc/sudoers.d/auradmin

USER auradmin

# Install yay
RUN mkdir -p /tmp/build
RUN cd /tmp/build \
  && git clone https://aur.archlinux.org/yay.git \
  && cd yay \
  && makepkg -si --noconfirm \
  && cd \
  && rm -rf /tmp/build

# Install packages
RUN yay -S --noconfirm \
  cronie \
  dnsutils \
  fastfetch \
  gitflow-next-bin \
  go \
  jq \
  man-db \
  man-pages \
  mosh \
  neovim \
  ntfysh-bin \
  nvm \
  openssh \
  supervisor \
  tmux \
  tree \
  zsh
# Install neovim dependencies
RUN yay -S --noconfirm \
  fd \
  fzf \
  ripgrep \
  tree-sitter-cli

# Cleanup
RUN yay -Scc --noconfirm

USER root

# Setup locale
RUN sed -i '/^#en_US\.UTF-8 /s/#//' /etc/locale.gen \
  && locale-gen \
  && echo 'LANG=en_US.UTF-8' >/etc/locale.conf

# Setup dev user
RUN groupadd -g 1000 dev \
  && useradd -md /usr/src/dev-server/home -u 1000 -g 1000 -s /bin/zsh dev
#   && passwd -d dev && passwd -e dev # remove password (the user can set a new one with `passwd`)

# Setup user shell
RUN echo 'export PATH="$PATH:$(go env GOPATH)/bin"' >>/usr/src/dev-server/home/.zprofile \
  && echo 'source /usr/share/nvm/init-nvm.sh' >>/usr/src/dev-server/home/.zshrc \
  && echo "alias vim='nvim --clean'" >>/usr/src/dev-server/home/.zshrc \
  && echo 'fastfetch --logo-position auto' >>/usr/src/dev-server/home/.zshrc \
  && chown dev: /usr/src/dev-server/home/.zprofile /usr/src/dev-server/home/.zshrc

# Setup SSH
RUN cat >/etc/ssh/sshd_config.d/00-user.conf <<EOF
PasswordAuthentication no
KbdInteractiveAuthentication no
PubkeyAuthentication yes
PermitRootLogin no
AllowUsers dev
EOF
RUN mkdir -p /var/run/sshd
RUN install -dm 0700 -o dev -g dev /usr/src/dev-server/home/.ssh \
  && touch /usr/src/dev-server/home/.ssh/authorized_keys \
  && chown dev: /usr/src/dev-server/home/.ssh/authorized_keys \
  && chmod 0600 /usr/src/dev-server/home/.ssh/authorized_keys

# Install and setup NetBird
RUN curl -fsSL https://pkgs.netbird.io/install.sh | sh
ENV NB_DAEMON_ADDR=unix:///tmp/netbird.sock
RUN echo "export NB_DAEMON_ADDR=${NB_DAEMON_ADDR}" >>/etc/environment \
  && rm -rf /var/log/netbird

# Setup auto update
RUN cat >/usr/local/bin/auto-update.sh <<'EOF' \
  && chown auradmin: /usr/local/bin/auto-update.sh \
  && chmod 0774 /usr/local/bin/auto-update.sh
#!/usr/bin/env bash
set -euo pipefail

date
yay -Sy --noconfirm archlinux-keyring
yay -Su --noconfirm

if pgrep -x supervisord; then
  sudo supervisorctl restart all
fi
EOF
RUN echo '0 1 * * * auradmin /usr/sbin/flock -n /tmp/auto-update.lock /usr/local/bin/auto-update.sh >/var/log/auto-update.log 2>&1' >/etc/cron.d/auto-update
RUN cat >/usr/local/bin/auto-cleanup.sh <<'EOF' \
  && chown auradmin: /usr/local/bin/auto-cleanup.sh \
  && chmod 0774 /usr/local/bin/auto-cleanup.sh
#!/usr/bin/env bash
set -euo pipefail

date
yay -Sc --noconfirm
EOF
RUN echo '0 0 * * 0 auradmin /usr/sbin/flock -n /tmp/auto-update.lock /usr/local/bin/auto-cleanup.sh >/var/log/auto-cleanup.log 2>&1' >>/etc/cron.d/auto-update
RUN touch /var/log/auto-update.log /var/log/auto-cleanup.log
RUN chown root:wheel /var/log/auto-update.log /var/log/auto-cleanup.log
RUN chmod 0664 /var/log/auto-update.log /var/log/auto-cleanup.log

# Setup supervisor
RUN groupadd -r supervisor \
  && install -vo root -g supervisor -d /var/log/supervisor \
  && usermod -aG supervisor dev
COPY --chown=root:supervisor --chmod=640 supervisord.conf /etc/supervisord.conf
CMD ["/usr/bin/supervisord", "-c", "/etc/supervisord.conf"]

# Setup entrypoint
EXPOSE 22
VOLUME ["/home/dev"]
COPY --chmod=755 docker-entrypoint.sh /usr/local/bin/docker-entrypoint.sh
ENTRYPOINT ["docker-entrypoint.sh"]

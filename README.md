# Dev Server

SSH Arch linux development server with Neovim, tmux, NetBird, Mosh and unattended daily package updates.

<div style="display: flex; flex-wrap: wrap; gap: .5em; margin: 1.6em 0 -.3em">
  <a href="https://hub.docker.com/r/2manyvcos/dev-server" target="_blank">
    <img alt="Docker Image Version" src="https://img.shields.io/docker/v/2manyvcos/dev-server?logo=docker&label=2manyvcos%2Fdev-server" />
  </a>
  <a href="https://github.com/2manyvcos/dev-server" target="_blank">
    <img alt="Git Repository" src="https://img.shields.io/github/stars/2manyvcos/dev-server?label=Source" />
  </a>
</div>

## Configuration

| Environment                | Description                                                                                                                           | Default    |
| -------------------------- | ------------------------------------------------------------------------------------------------------------------------------------- | ---------- |
| `DEV_UID`                  | UID for the `dev` user.                                                                                                               | `1000`     |
| `DEV_GID`                  | GID for the `dev` user group.                                                                                                         | `$DEV_UID` |
| `LOCALES`                  | Space separated list of locales to be enabled.                                                                                        |            |
| `SSH_AUTHORIZED_KEYS`      | Authorized keys for the `dev` user. This option overrides existing keys in `/home/dev/.ssh/authorized_keys` on every container start. |            |
| `SSH_AUTHORIZED_KEYS_FILE` | See `SSH_AUTHORIZED_KEYS`.                                                                                                            |            |

The home directory `/home/dev` is a volume in order to persist user data. You may still want to explicitely map it to a named volume or bind mount.

NetBird allows you to connect securely to your container from wherever you are. Alternatively, you can expose port 22 for direct SSH access.
NetBird state lives at `/home/dev/.config/netbird`.

## Setup

Run the following steps once on your host after initially starting your container:

```sh
# Join your NetBird network
docker exec -u dev $CONTAINER_NAME netbird up --hostname $NETBIRD_HOSTNAME

# Create and setup an SSH key (you can also use SSH_AUTHORIZED_KEYS[_FILE] instead)
ssh-keygen -t ed25519 -C "dev@$NETBIRD_HOSTNAME" -f id_dev-server
docker cp id_dev-server.pub $CONTAINER_NAME:/home/dev/.ssh/authorized_keys
```

## Connecting to your host

```sh
ssh dev@$NETBIRD_HOST
```

I'd recommend creating a config file at `~/.ssh/config`:

```ssh-config
Host dev-server
    User dev
    HostName $NETBIRD_HOSTNAME
    IdentityFile ~/.ssh/id_dev-server
    IdentitiesOnly yes

Host dev
    User dev
    HostName $NETBIRD_HOSTNAME
    IdentityFile ~/.ssh/id_dev-server
    IdentitiesOnly yes
    RequestTTY yes
    RemoteCommand tmux -u new -As shellfish-1
```

This allows you to connect to a persistent tmux session by simply running `ssh dev`. You can change the session name (`shellfish-1`) to anything you like, but the default name works well with the [Secure ShellFish](https://secureshellfish.app) iOS app.
Use `ssh dev-server` to connect to your container directly.

## Service management

Use `supervisorctl` to control your services.

```sh
supervisorctl help
supervisorctl status # lists all configured services
supervisorctl tail -f netbird # prints and follows netbird logs
```

## Recommendations

Some recommendations for setting up your container:

```sh
# Oh My Zsh:
sh -c "$(curl -fsSL https://raw.githubusercontent.com/ohmyzsh/ohmyzsh/master/tools/install.sh)"
# configure Oh My Zsh via ~/.zshrc (e.g. `plugins=(docker docker-compose git nvm)`)
# check if you want to adapt anything from ~/.zshrc.pre-oh-my-zsh (NOTE: don't init NVM manually when using the Oh My Zsh plugin)

# Go:
go env -w GOPRIVATE=git.example.com # <- personal Git server

# Git:
git config --global user.email someone@example.com
git config --global user.name Someone
git config --global credential.helper store
git config --global pull.rebase true
git config --global init.defaultbranch main
git config --global core.editor 'nvim --clean'

# Ntfy:
mkdir -p ~/.config/ntfy
chmod 0700 ~/.config/ntfy
cat >~/.config/ntfy/client.yml <<EOF
default-host: "${NTFY_URL}"
default-token: "${NTFY_TOKEN}"
# # OR:
# default-user: "${NTFY_USER}"
# default-password: "${NTFY_PASSWORD}"
EOF
chmod 0600 ~/.config/ntfy/client.yml
# Then you can use `ntfy publish TOPIC MESSAGE`
```

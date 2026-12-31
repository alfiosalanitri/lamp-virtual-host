# NAME
***lamp_virtual_host** - create or delete an apache virtual host with database mysql support, custom fast-cgi php version and 
ssl certificate*

> 📖 Full write-up (how it works, design choices, limitations): [alfiosalanitri.it/projects/lamp-virtual-host](https://www.alfiosalanitri.it/projects/lamp-virtual-host)

# DESCRIPTION
`lamp_virtual_host` is a bash script that creates and deletes Apache virtual hosts on a LAMP stack. For each website it can also:

- create a database with its own user (MySQL or MariaDB)
- give it a dedicated PHP-FPM pool, with the PHP version you choose where the distribution allows several
- add an SSL certificate: [mkcert](https://github.com/FiloSottile/mkcert) in development, [Let's Encrypt](https://certbot.eff.org/) in production
- install WordPress, PrestaShop or Laravel

It runs on Debian, Ubuntu, Arch Linux, Fedora and their derivatives.

# SUPPORTED DISTRIBUTIONS
| Family | Virtual hosts | PHP-FPM | Web user |
| --- | --- | --- | --- |
| Debian, Ubuntu, Raspberry Pi OS | `/etc/apache2/sites-available` | choose among the installed versions | `www-data` |
| Arch Linux | `/etc/httpd/conf/lamp-vhosts` | system version, always used | `http` |
| Fedora, RHEL and derivatives | `/etc/httpd/conf.d` | system version | `apache` |

In every case each website gets its own PHP-FPM pool.

Notes:
- **Arch**: the repositories ship one PHP version only, so there is no version to choose. Older versions from the AUR (`php81` and similar) are not detected. The installer runs `pacman -Syu`, which also upgrades the system.
- **RHEL, Rocky, AlmaLinux**: enable [EPEL](https://docs.fedoraproject.org/en-US/epel/) first, for certbot, mkcert and composer.
- **Arch, websites in `/home`**: the `httpd` service has `ProtectHome=on`. The script stops and tells you how to allow the access, or move the website to a directory such as `/srv/www`.
- **SELinux**: the script labels the website files with `chcon`. This has not been tested on an enforcing system.
- The web server user must be able to enter every directory above your website: a private home directory (`chmod 700`) is not enough.

# INSTALLATION
```bash
git clone https://github.com/alfiosalanitri/lamp-virtual-host.git
cd lamp-virtual-host
./install.sh
```
`install.sh` installs what is missing (Apache, PHP-FPM, MariaDB, wget, tar, unzip, composer and mkcert or certbot), enables the Apache modules and copies the script into `/usr/local/bin`.

```bash
./install.sh --ssl certbot      # public server
./install.sh --db none -y       # no database server, no questions
./install.sh --dry-run          # show the commands only
./install.sh -h                 # all the options
```

If you already have a LAMP stack, install only the script:
```bash
sudo make install               # copy into /usr/local/bin
sudo make link                  # or symlink, to update with git pull
sudo make uninstall
```
On Arch, when you don't use `install.sh`, add `IncludeOptional conf/lamp-vhosts/*.conf` to `httpd.conf`.

# USAGE
Create a directory named like your domain, then pass it to the script:

```bash
mkdir -p /srv/www/www.example.com
lamp_virtual_host /srv/www/www.example.com
lamp_virtual_host -a example.com,shop.example.com -d public /srv/www/www.example.com
```

| Option | Meaning | Default |
| --- | --- | --- |
| `-a` | aliases, comma separated | none |
| `-d` | public directory, relative to the website directory | `public_html` |
| `-h` | help | |

The script then asks, in this order:

1. environment: development or production
2. create or delete
3. database and database user (optional)
4. PHP-FPM, and its version on Debian and Ubuntu (create only)
5. application to install (create only)
6. SSL certificate (create only)

In production, the DNS of the domain and of every alias must already point to your server.

![usage](./demo-usage.gif)

# REQUIREMENTS
- A supported distribution (see above)
- Stack Lamp: Apache (required), Php (required), Mysql or MariaDB (optional)
- php-fpm (optional, required on Arch)
- [mkcert](https://github.com/FiloSottile/mkcert#linux) for development stage or [certbot](https://certbot.eff.org/) for production stage, to activate the ssl certificate (optional)
- wget, tar, unzip and [composer](https://getcomposer.org/) for application installation (optional)

# DELETING A VIRTUAL HOST
Deletion removes the vhost, its PHP-FPM pool, the `/etc/hosts` line and, if you ask for it, the database and its user. In development it removes the mkcert files, in production it also runs `certbot delete` for the domain. Your website files are kept.

# TROUBLESHOOTING
| Problem | What to do |
| --- | --- |
| `Apache not restarted` | `sudo apachectl configtest` shows the broken line |
| `403 Forbidden` | check that the web server user can enter every directory above the website |
| The browser does not trust the local certificate | run `mkcert -install` once, as your user |
| `this virtual host already exists` | run the script again and choose delete, or remove the leftover `<domain>.conf` |

# DEVELOPMENT
Project conventions are in [AGENTS.md](AGENTS.md), terms and design decisions in [CONTEXT.md](CONTEXT.md).

```bash
make check              # shellcheck + bats, the system is not touched
make check-docker       # same, without installing anything
make test-integration   # real LAMP stack in a disposable container
make test-integration DISTRO=fedora:42
make clean              # remove the docker images built by the targets above
```
Other values for `DISTRO`: `debian:bookworm` (default), `ubuntu:24.04`, `archlinux:latest` (x86_64 only).

# AUTHOR: 
lamp_virtual_host is written by Alfio Salanitri www.alfiosalanitri.it and is licensed under the [MIT License](LICENSE). 

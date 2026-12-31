# NAME
***lamp_virtual_host** - create or delete an apache virtual host with database mysql support, custom fast-cgi php version and 
ssl certificate*

> 📖 Full write-up (how it works, design choices, limitations): [alfiosalanitri.it/projects/lamp-virtual-host](https://www.alfiosalanitri.it/projects/lamp-virtual-host)

# DESCRIPTION
With lamp_virtual_host bash script you can add/delete an apache virtual host to/from your LAMP stack. You can also to add a database with custom user associated and choose one of yours fast-cgi php module if installed.

If you choose development environment option, the script will add the ssl certificate with mkcert package if installed on your machine.
If you choose production environment, the script will add the ssl certificate with certbot and let's encrypt. Note that this step requires the dns for domain and aliases setted to your server ip address before run the script.

You can also choose if auto install Wordpress, Prestashop or Laravel application in your virtual host. (see demo gif)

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
![usage](./demo-usage.gif)

# REQUIREMENTS
- A supported distribution (see above)
- Stack Lamp: Apache (required), Php (required), Mysql or MariaDB (optional)
- php-fpm (optional, required on Arch)
- [mkcert](https://github.com/FiloSottile/mkcert#linux) for development stage or [certbot](https://certbot.eff.org/) for production stage, to activate the ssl certificate (optional)
- wget, tar, unzip and [composer](https://getcomposer.org/) for application installation (optional)

# Applications which may be installed
- Wordpress
- Prestashop
- Laravel
       
# DELETING A VIRTUAL HOST
Deletion removes the vhost, its PHP-FPM pool, the `/etc/hosts` line and, if you ask for it, the database and its user. In development it removes the mkcert files, in production it also runs `certbot delete` for the domain. Your website files are kept.

# DEVELOPMENT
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

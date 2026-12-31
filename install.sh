#!/usr/bin/env bash
#
# Install the LAMP stack, the optional tools and the lamp_virtual_host script
# on Debian/Ubuntu, Arch Linux or Fedora/RHEL. Only what is missing gets installed.
#
# Usage: ./install.sh [options]   (./install.sh -h)

set -euo pipefail

# LVH_ROOT is a filesystem prefix used by the test suite. Leave it empty.
LVH_ROOT=${LVH_ROOT:-}
source_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)

ssl=""
database="mariadb"
prefix="/usr/local"
assume_yes=0
dry_run=0
script_only=0

usage() {
cat << EOF
Usage: ./install.sh [options]

  --ssl mkcert|certbot|none   certificate tool (asked if omitted)
  --db mariadb|mysql|none     database server (default: mariadb, mysql: Ubuntu, Fedora)
  --prefix DIR                install the script in DIR/bin (default: /usr/local)
  --script-only               install only the lamp_virtual_host script
  -y, --yes                   do not ask for confirmation (--ssl defaults to none)
  --dry-run                   print the commands without running them
  -h, --help                  show this help
EOF
}

die() { echo "Error: $*" >&2; exit 1; }
info() { echo "==> $*"; }

# run a command as root, or only print it with --dry-run
as_root() {
  if [ "$dry_run" -eq 1 ]; then
    echo "+ $*"
  elif [ "$(id -u)" -eq 0 ]; then
    "$@"
  else
    sudo "$@"
  fi
}

has_command() { command -v "$1" > /dev/null 2>&1; }

has_package() {
  case $family in
    debian) dpkg-query -W -f='${Status}' "$1" 2>/dev/null | grep -q "install ok installed" ;;
    arch) pacman -Q "$1" > /dev/null 2>&1 ;;
    fedora) rpm -q "$1" > /dev/null 2>&1 ;;
  esac
}

has_fpm() {
  case $family in
    debian) compgen -G "$LVH_ROOT/etc/php/*/fpm/pool.d/www.conf" > /dev/null ;;
    arch) [ -f "$LVH_ROOT/etc/php/php-fpm.d/www.conf" ] ;;
    fedora) [ -f "$LVH_ROOT/etc/php-fpm.d/www.conf" ] ;;
  esac
}

parse_options() {
  while [ $# -gt 0 ]; do
    case $1 in
      --ssl|--db|--prefix)
        [ $# -ge 2 ] || die "$1 needs a value"
        case $1 in
          --ssl) ssl=$2 ;;
          --db) database=$2 ;;
          --prefix) prefix=$2 ;;
        esac
        shift
        ;;
      --script-only) script_only=1 ;;
      -y|--yes) assume_yes=1 ;;
      --dry-run) dry_run=1 ;;
      -h|--help) usage; exit 0 ;;
      *) usage >&2; die "unknown option $1" ;;
    esac
    shift
  done

  case $ssl in ""|mkcert|certbot|none) ;; *) die "--ssl must be mkcert, certbot or none" ;; esac
  case $database in mariadb|mysql|none) ;; *) die "--db must be mariadb, mysql or none" ;; esac
  case $prefix in /*) ;; *) die "--prefix must be an absolute path" ;; esac
}

# set distro_id and family, or stop if the distribution is not supported
check_distribution() {
  local os_release="$LVH_ROOT/etc/os-release" like
  [ -r "$os_release" ] || die "cannot read $os_release, unsupported system"
  # shellcheck source=/dev/null
  distro_id=$(. "$os_release" && echo "${ID:-unknown}")
  # shellcheck source=/dev/null
  like=$(. "$os_release" && echo "${ID_LIKE:-}")
  case " $distro_id $like " in
    *" debian "*|*" ubuntu "*) family="debian" ;;
    *" arch "*) family="arch" ;;
    *" fedora "*|*" rhel "*) family="fedora" ;;
    *) die "unsupported distribution '$distro_id' (supported: Debian, Ubuntu, Arch, Fedora, RHEL and derivatives)" ;;
  esac
  info "Distribution: $distro_id ($family family)"
  if [ "$database" = "mysql" ] && { [ "$distro_id" = "debian" ] || [ "$family" = "arch" ]; }; then
    die "$distro_id has no mysql-server package: use --db mariadb, or install MySQL first and use --db none"
  fi
}

ask_ssl_tool() {
  [ -z "$ssl" ] || return 0
  if [ "$assume_yes" -eq 1 ]; then
    ssl="none"
    return 0
  fi
  echo "Which tool do you want for SSL certificates?"
  echo "  mkcert: local development    certbot: public server with Let's Encrypt"
  local choice PS3="Type the choice number: "
  select choice in mkcert certbot none; do
    if [ -n "$choice" ]; then
      ssl=$choice
      return 0
    fi
  done
  die "no SSL tool selected"
}

# add the package to the list, if the command is missing
need_command() { has_command "$1" || packages+=("$2"); }
need_package() { has_package "$1" || packages+=("$1"); }

# fill the packages array with what is missing
find_missing_packages() {
  local tool apache="apache2" apachectl="apache2ctl" db_package="$database-server"
  packages=()
  case $family in
    arch) apache="apache" apachectl="httpd" db_package="mariadb" ;;
    fedora) apache="httpd" apachectl="httpd" ;;
  esac

  need_command sudo sudo
  need_command "$apachectl" "$apache"
  need_command php php
  has_fpm || packages+=(php-fpm)
  case $family in
    debian)
      has_command php && has_package php-mysql || packages+=(php-mysql)
      need_package libapache2-mod-fcgid
      ;;
    fedora)
      need_package php-mysqlnd
      need_package mod_ssl
      ;;
  esac
  if [ "$database" != "none" ] && ! has_command mysql && ! has_command mariadb; then
    packages+=("$db_package")
  fi
  for tool in wget tar unzip composer; do
    need_command "$tool" "$tool"
  done
  case $ssl in
    mkcert)
      need_command mkcert mkcert
      case $family in
        debian) need_package libnss3-tools ;;
        arch) need_package nss ;;
        fedora) need_package nss-tools ;;
      esac
      ;;
    certbot) need_command certbot certbot ;;
  esac
}

install_packages() {
  find_missing_packages
  if [ ${#packages[@]} -eq 0 ]; then
    info "All dependencies are already installed"
    return 0
  fi

  info "Packages to install: ${packages[*]}"
  # Arch does not support partial upgrades
  [ "$family" != "arch" ] || info "pacman -Syu also upgrades the whole system"
  if [ "$assume_yes" -eq 0 ] && [ "$dry_run" -eq 0 ]; then
    local answer=""
    read -r -p "Continue? [y/N] " answer || true
    [[ "$answer" =~ ^[Yy]$ ]] || die "aborted"
  fi
  case $family in
    debian)
      as_root apt-get update
      as_root env DEBIAN_FRONTEND=noninteractive apt-get install -y "${packages[@]}"
      ;;
    arch) as_root pacman -Syu --needed --noconfirm "${packages[@]}" ;;
    fedora) as_root dnf install -y "${packages[@]}" ;;
  esac
}

configure_debian() {
  as_root a2enmod ssl proxy_fcgi setenvif fcgid
  as_root service apache2 restart
}

# enable modules, php extensions and the directory of the virtual hosts
configure_arch() {
  local conf="$LVH_ROOT/etc/httpd/conf/httpd.conf" vhosts="$LVH_ROOT/etc/httpd/conf/lamp-vhosts"
  local php_ini="$LVH_ROOT/etc/php/php.ini" module extension

  for module in ssl socache_shmcb proxy proxy_fcgi; do
    as_root sed -i "s|^#[[:space:]]*\(LoadModule ${module}_module \)|\1|" "$conf"
  done
  as_root mkdir -p "$vhosts" "$LVH_ROOT/var/www"
  if ! grep -q '^IncludeOptional conf/lamp-vhosts/' "$conf" 2>/dev/null; then
    as_root sh -c "printf '\nIncludeOptional conf/lamp-vhosts/*.conf\n' >> '$conf'"
  fi
  # listen on 443, unless the user configuration already does it
  if ! grep -qE '^[[:space:]]*(Listen[[:space:]].*443|Include[[:space:]].*httpd-ssl\.conf)' "$conf" 2>/dev/null; then
    as_root sh -c "echo 'Listen 443' > '$vhosts/00-lamp.conf'"
  fi
  for extension in mysqli pdo_mysql iconv; do
    as_root sed -i "s/^;extension=${extension}$/extension=${extension}/" "$php_ini"
  done

  if [ "$database" = "mariadb" ] && [ ! -d "$LVH_ROOT/var/lib/mysql/mysql" ]; then
    as_root mariadb-install-db --user=mysql --basedir=/usr --datadir=/var/lib/mysql
  fi
}

configure_services() {
  info "Configuring apache"
  if [ "$family" = "debian" ]; then
    configure_debian
    return 0
  fi

  [ "$family" != "arch" ] || configure_arch
  # unlike Debian, packages do not start their services
  local services=(php-fpm httpd) service
  [ "$database" = "none" ] || services+=("$([ "$database" = mysql ] && echo mysqld || echo mariadb)")
  for service in "${services[@]}"; do
    as_root systemctl enable "$service"
    as_root systemctl restart "$service"
  done
}

install_script() {
  [ -f "$source_dir/lamp_virtual_host" ] || die "lamp_virtual_host not found in $source_dir"
  info "Installing lamp_virtual_host in $prefix/bin"
  as_root install -D -m 0755 "$source_dir/lamp_virtual_host" "$prefix/bin/lamp_virtual_host"
}

main() {
  parse_options "$@"
  if [ "$script_only" -eq 0 ]; then
    check_distribution
    ask_ssl_tool
    install_packages
    configure_services
  fi
  install_script

  info "Done. Run: lamp_virtual_host /path/to/www.example.com"
  if [ "$ssl" = "mkcert" ]; then
    info "Run 'mkcert -install' once, as your user, to trust the local certificates"
  fi
}

main "$@"

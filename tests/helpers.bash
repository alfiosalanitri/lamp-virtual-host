# Sandbox for the tests: every system path is under LVH_ROOT and every
# command that would change the system is replaced by a stub.
# The stub bodies are expanded when they run, not here.
# shellcheck disable=SC2016


setup_sandbox() {
  REPO=$(cd "$BATS_TEST_DIRNAME/.." && pwd)
  export LVH_ROOT="$BATS_TEST_TMPDIR/root"
  export STUB_LOG="$BATS_TEST_TMPDIR/calls.log"
  export STUB_DB="$BATS_TEST_TMPDIR/db"
  STUBS="$BATS_TEST_TMPDIR/stubs"
  SITE="$BATS_TEST_TMPDIR/sites/example.com"

  mkdir -p "$STUBS" "$STUB_DB" "$SITE" \
    "$LVH_ROOT"/etc/apache2/{sites-available,sites-enabled,mods-enabled} \
    "$LVH_ROOT"/etc/php/8.2/fpm/pool.d "$LVH_ROOT"/var/www
  touch "$STUB_LOG" "$STUB_DB/databases" "$STUB_DB/users" \
    "$LVH_ROOT"/etc/apache2/mods-enabled/{ssl.load,fcgid.conf}
  printf '127.0.0.1\tlocalhost\n' > "$LVH_ROOT/etc/hosts"
  printf '[www]\nuser = www-data\nlisten = /run/php/php8.2-fpm.sock\n' \
    > "$LVH_ROOT/etc/php/8.2/fpm/pool.d/www.conf"

  stub sudo 'exec "$@"'
  local name
  for name in systemctl service chown fail2ban-client; do
    stub "$name" "echo \"$name \$*\" >> \"\$STUB_LOG\""
  done
  stub a2ensite 'ln -s "../sites-available/$1" "$LVH_ROOT/etc/apache2/sites-enabled/$1"'
  stub certbot 'echo "certbot $*" >> "$STUB_LOG"'
  # like mkcert, write the files in the current directory
  stub mkcert 'n=$1; [ $# -gt 1 ] && n="$1+$(($# - 1))"; touch "$n.pem" "$n-key.pem"'
  stub mysql "$(cat <<'STUB'
echo "mysql $*" >> "$STUB_LOG"
cat "${1#--defaults-extra-file=}" > "$STUB_DB/options"
sql=$(cat)
echo "sql $sql" >> "$STUB_LOG"
case $sql in
  "create database"*) echo "$sql" | cut -d'`' -f2 >> "$STUB_DB/databases" ;;
  "drop database"*) sed -i "/^$(echo "$sql" | cut -d'`' -f2)\$/d" "$STUB_DB/databases" ;;
  "show databases;") cat "$STUB_DB/databases" ;;
  "create user"*)
    case $sql in *"by 'weak'"*)
      echo "ERROR 1819 (HY000): Your password does not satisfy the current policy requirements" >&2
      exit 1 ;;
    esac
    echo "$sql" | cut -d"'" -f2 >> "$STUB_DB/users" ;;
  "drop user"*) sed -i "/^$(echo "$sql" | cut -d"'" -f2)\$/d" "$STUB_DB/users" ;;
  "select user"*) grep -Fx "$(echo "$sql" | cut -d"'" -f2)" "$STUB_DB/users" || true ;;
esac
STUB
)"
  cp "$STUBS/mysql" "$STUBS/mariadb"
  export PATH="$STUBS:$PATH"
}

stub() {
  printf '#!/usr/bin/env bash\n%s\n' "$2" > "$STUBS/$1"
  chmod +x "$STUBS/$1"
}

# vhost [options] -- answer...   each answer is a line typed by the user
vhost() {
  local args=()
  while [ "$1" != "--" ]; do args+=("$1"); shift; done
  shift
  local command
  command=$(printf '%q ' "$REPO/lamp_virtual_host" "${args[@]}")
  run bash -c 'printf "%s\n" "${@:2}" | eval "$1"' _ "$command" "$@"
}

# answers: 1=development 2=production, 1=create 2=delete, 1=Yes 2=No
# create without database, php-fpm and ssl
create_plain() { vhost "$@" "$SITE" -- 1 1 2 2 4 2; }

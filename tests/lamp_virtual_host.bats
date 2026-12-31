#!/usr/bin/env bats

load helpers

setup() {
  setup_sandbox
  CONF="$LVH_ROOT/etc/apache2/sites-available/example.com.conf"
  HOSTS="$LVH_ROOT/etc/hosts"
  POOL="$LVH_ROOT/etc/php/8.2/fpm/pool.d/examplecom.conf"
}

@test "-h shows the help and succeeds" {
  run "$REPO/lamp_virtual_host" -h
  [ "$status" -eq 0 ]
  [[ "$output" == *"Usage:"* ]]
}

@test "create: writes vhost, link, hosts line and index" {
  create_plain
  [ "$status" -eq 0 ]
  grep -q "ServerName example.com" "$CONF"
  [ -L "$LVH_ROOT/var/www/example.com" ]
  [ -L "$LVH_ROOT/etc/apache2/sites-enabled/example.com.conf" ]
  grep -qP '^127\.0\.0\.1\texample\.com$' "$HOSTS"
  [ -f "$SITE/public_html/index.php" ]
}

@test "create: aliases are added to vhost and hosts" {
  create_plain -a www.example.com,shop.example.com
  [ "$status" -eq 0 ]
  grep -q "ServerAlias www.example.com shop.example.com" "$CONF"
  grep -q "example.com www.example.com shop.example.com" "$HOSTS"
}

@test "create: uses the given path, not the current directory" {
  cd /
  create_plain
  [ "$status" -eq 0 ]
  [ "$(readlink -f "$LVH_ROOT/var/www/example.com")" = "$(readlink -f "$SITE")" ]
}

@test "create: refuses an existing virtual host" {
  create_plain
  create_plain
  [ "$status" -eq 1 ]
  [[ "$output" == *"already exists"* ]]
}

@test "create: php-fpm gets a dedicated pool" {
  vhost "$SITE" -- 1 1 2 1 1 4 2
  [ "$status" -eq 0 ]
  grep -qx '\[examplecom\]' "$POOL"
  grep -qx 'listen = /run/php/php8.2-examplecom-fpm.sock' "$POOL"
  grep -q 'proxy:unix:/run/php/php8.2-examplecom-fpm.sock' "$CONF"
}

@test "create: development ssl uses the mkcert files, also with aliases" {
  vhost -a www.example.com "$SITE" -- 1 1 2 2 4 1
  [ "$status" -eq 0 ]
  grep -q "SSLCertificateFile /var/www/example.com/example.com+1.pem" "$CONF"
  grep -q "SSLCertificateKeyFile /var/www/example.com/example.com+1-key.pem" "$CONF"
  grep -q "Redirect / https://example.com/" "$CONF"
}

@test "create: a certbot failure leaves a working http vhost" {
  stub certbot 'exit 1'
  vhost "$SITE" -- 2 1 2 2 4 1
  [ "$status" -eq 0 ]
  ! grep -q "SSLEngine" "$CONF"
  ! grep -q "Redirect" "$CONF"
}

@test "rejects invalid directory names and arguments" {
  mkdir -p "$BATS_TEST_TMPDIR/sites/bad name"
  vhost "$BATS_TEST_TMPDIR/sites/bad name" -- 1
  [ "$status" -eq 1 ]
  vhost / -- 1 2 2
  [ "$status" -eq 1 ]
  vhost -a 'x;rm' "$SITE" -- 1
  [ "$status" -eq 1 ]
  vhost -d ../outside "$SITE" -- 1
  [ "$status" -eq 1 ]
  [ -d "$LVH_ROOT/var/www" ]
}

@test "exits, without creating anything, when the input ends" {
  vhost "$SITE" -- 1
  [ "$status" -eq 1 ]
  [ ! -e "$CONF" ]
}

@test "database: creates database, user and grant" {
  vhost "$SITE" -- 1 1 1 my_db "" "" root "r00t pass" 1 alice "S3cret!'x" 2 4 2
  [ "$status" -eq 0 ]
  grep -qx my_db "$STUB_DB/databases"
  grep -qx alice "$STUB_DB/users"
  grep -qF "identified by 'S3cret!''x'" "$STUB_LOG"
  grep -qF 'grant all privileges on `my\_db`.*' "$STUB_LOG"
}

@test "database: passwords are not passed on the command line" {
  vhost "$SITE" -- 1 1 1 shop "" "" root "adminpass" 1 alice "userpass" 2 4 2
  [ "$status" -eq 0 ]
  ! grep '^mysql ' "$STUB_LOG" | grep -qE 'adminpass|userpass'
}

@test "database: a password rejected by the policy can be typed again (#16)" {
  vhost "$SITE" -- 1 1 1 shop "" "" root pass 1 alice weak "Str0ng!pass" 2 4 2
  [ "$status" -eq 0 ]
  [[ "$output" == *"policy requirements"* ]]
  grep -qx alice "$STUB_DB/users"
}

@test "database: gives up after three rejected passwords" {
  vhost "$SITE" -- 1 1 1 shop "" "" root pass 1 alice weak weak weak
  [ "$status" -eq 1 ]
  [ "$(grep -c '^sql create user' "$STUB_LOG")" -eq 3 ]
  [ ! -e "$CONF" ]
}

@test "database: rejects names that would inject sql" {
  vhost "$SITE" -- 1 1 1 'x`; drop database mysql; --'
  [ "$status" -eq 1 ]
  ! grep -q '^sql' "$STUB_LOG"
}

@test "database: delete drops database and user" {
  create_plain
  echo shop > "$STUB_DB/databases"
  echo alice > "$STUB_DB/users"
  vhost "$SITE" -- 1 2 1 shop "" "" root pass 1 alice
  [ "$status" -eq 0 ]
  [ ! -s "$STUB_DB/databases" ]
  [ ! -s "$STUB_DB/users" ]
}

@test "delete: removes everything that create added" {
  vhost "$SITE" -- 1 1 2 1 1 4 1
  vhost "$SITE" -- 1 2 2
  [ "$status" -eq 0 ]
  [ ! -e "$CONF" ]
  [ ! -L "$LVH_ROOT/var/www/example.com" ]
  [ ! -e "$POOL" ]
  [ ! -e "$SITE/example.com.pem" ]
  [ -f "$SITE/public_html/index.php" ]
  ! grep -q example.com "$HOSTS"
}

@test "delete: keeps the hosts lines of other domains" {
  create_plain
  printf '127.0.0.1\tshop.example.com\n127.0.0.1\texample.community\n' >> "$HOSTS"
  vhost "$SITE" -- 1 2 2
  [ "$status" -eq 0 ]
  grep -q "shop.example.com" "$HOSTS"
  grep -q "example.community" "$HOSTS"
  grep -q "localhost" "$HOSTS"
  ! grep -qP '\texample\.com$' "$HOSTS"
}

@test "delete: production removes the let's encrypt certificate (#11)" {
  create_plain
  mkdir -p "$LVH_ROOT/etc/letsencrypt/renewal"
  touch "$LVH_ROOT/etc/letsencrypt/renewal/example.com.conf"
  vhost "$SITE" -- 2 2 2
  [ "$status" -eq 0 ]
  grep -qx "certbot delete --cert-name example.com --non-interactive" "$STUB_LOG"
}

@test "delete: development leaves certbot alone" {
  create_plain
  mkdir -p "$LVH_ROOT/etc/letsencrypt/renewal"
  touch "$LVH_ROOT/etc/letsencrypt/renewal/example.com.conf"
  vhost "$SITE" -- 1 2 2
  [ "$status" -eq 0 ]
  ! grep -q "^certbot delete" "$STUB_LOG"
}

@test "delete: unknown virtual host fails" {
  vhost "$SITE" -- 1 2 2
  [ "$status" -eq 1 ]
  [[ "$output" == *"doesn't exists"* ]]
}

@test "database: the password is escaped in the temporary option file" {
  vhost "$SITE" -- 1 1 1 shop "" "" root 'a"b\c#d' 2 2 4 2
  [ "$status" -eq 0 ]
  grep -qxF 'password="a\"b\\c#d"' "$STUB_DB/options"
  file=$(grep -m1 -o 'defaults-extra-file=[^ ]*' "$STUB_LOG" | cut -d= -f2)
  [ ! -e "$file" ]
}

@test "a service that can't see /home stops the creation" {
  stub systemctl 'echo yes'
  run bash -c 'source "$1"; apache_service=httpd; check_home_access /home/bob/example.com/' _ "$REPO/lamp_virtual_host"
  [ "$status" -eq 1 ]
  [[ "$output" == *"ProtectHome=false"* ]]
  run bash -c 'source "$1"; apache_service=httpd; check_home_access /srv/www/example.com/' _ "$REPO/lamp_virtual_host"
  [ "$status" -eq 0 ]
}

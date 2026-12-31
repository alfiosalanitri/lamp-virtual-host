#!/usr/bin/env bats
# Arch and Fedora layouts: one php version, no a2ensite.

load helpers

setup() {
  setup_sandbox
  rm -r "$LVH_ROOT/etc/apache2" "$LVH_ROOT/etc/php"
  HTTPD="$LVH_ROOT/etc/httpd/conf/httpd.conf"
  mkdir -p "$LVH_ROOT/etc/httpd/conf"
  printf 'LoadModule %s_module modules/x.so\n' ssl proxy_fcgi > "$HTTPD"
}

arch() {
  mkdir -p "$LVH_ROOT/etc/php/php-fpm.d"
  echo 'IncludeOptional conf/lamp-vhosts/*.conf' >> "$HTTPD"
  printf '[www]\nuser = http\nlisten = /run/php-fpm/php-fpm.sock\n' > "$LVH_ROOT/etc/php/php-fpm.d/www.conf"
  CONF="$LVH_ROOT/etc/httpd/conf/lamp-vhosts/example.com.conf"
  POOL="$LVH_ROOT/etc/php/php-fpm.d/examplecom.conf"
}

fedora() {
  mkdir -p "$LVH_ROOT/etc/php-fpm.d" "$LVH_ROOT/etc/httpd/conf.d"
  printf '[www]\nuser = apache\nlisten = /run/php-fpm/www.sock\n' > "$LVH_ROOT/etc/php-fpm.d/www.conf"
  CONF="$LVH_ROOT/etc/httpd/conf.d/example.com.conf"
  POOL="$LVH_ROOT/etc/php-fpm.d/examplecom.conf"
}

@test "arch: fpm is used without asking, with a pool per website" {
  arch
  vhost "$SITE" -- 1 1 2 4 1
  [ "$status" -eq 0 ]
  grep -qx '\[examplecom\]' "$POOL"
  grep -qx 'listen = /run/php-fpm/php-fpm-examplecom.sock' "$POOL"
  grep -q 'proxy:unix:/run/php-fpm/php-fpm-examplecom.sock' "$CONF"
  grep -q 'Require all granted' "$CONF"
  grep -q 'SSLEngine on' "$CONF"
  grep -q 'systemctl restart php-fpm.service' "$STUB_LOG"
  grep -q 'systemctl restart httpd' "$STUB_LOG"
  grep -q 'chown -R http:http' "$STUB_LOG"
}

@test "arch: delete removes vhost and pool" {
  arch
  vhost "$SITE" -- 1 1 2 4 2
  vhost "$SITE" -- 1 2 2
  [ "$status" -eq 0 ]
  [ ! -e "$CONF" ]
  [ ! -e "$POOL" ]
  ! grep -q example.com "$LVH_ROOT/etc/hosts"
}

@test "arch: stops if httpd.conf does not include the vhost directory" {
  arch
  sed -i '/lamp-vhosts/d' "$HTTPD"
  vhost "$SITE" -- 1
  [ "$status" -eq 1 ]
  [[ "$output" == *"IncludeOptional"* ]]
}

@test "fedora: create and delete with php-fpm" {
  fedora
  vhost "$SITE" -- 1 1 2 1 4 2
  [ "$status" -eq 0 ]
  grep -qx 'listen = /run/php-fpm/examplecom.sock' "$POOL"
  grep -q 'Require all granted' "$CONF"
  grep -q 'chown -R apache:apache' "$STUB_LOG"
  vhost "$SITE" -- 1 2 2
  [ "$status" -eq 0 ]
  [ ! -e "$CONF" ]
  [ ! -e "$POOL" ]
}

@test "debian: vhosts keep relying on the global /var/www permissions" {
  rm -r "$LVH_ROOT/etc/httpd"
  mkdir -p "$LVH_ROOT"/etc/apache2/{sites-available,sites-enabled,mods-enabled} "$LVH_ROOT"/etc/php/8.2
  vhost "$SITE" -- 1 1 2 2 4 2
  [ "$status" -eq 0 ]
  ! grep -q '<Directory' "$LVH_ROOT/etc/apache2/sites-available/example.com.conf"
}

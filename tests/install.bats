#!/usr/bin/env bats

load helpers

setup() {
  setup_sandbox
  printf 'ID=debian\n' > "$LVH_ROOT/etc/os-release"
}

@test "dry run prints the commands and installs nothing" {
  run "$REPO/install.sh" --dry-run -y --ssl certbot --prefix "$BATS_TEST_TMPDIR/p"
  [ "$status" -eq 0 ]
  [[ "$output" == *"a2enmod ssl proxy_fcgi"* ]]
  [[ "$output" == *"+ install -D -m 0755"* ]]
  [ ! -e "$BATS_TEST_TMPDIR/p" ]
}

@test "the ssl tool can be chosen interactively" {
  stub dpkg-query 'exit 1'
  run bash -c 'echo 1 | "$1" --dry-run' _ "$REPO/install.sh"
  [ "$status" -eq 0 ]
  [[ "$output" == *"libnss3-tools"* ]]
  [[ "$output" == *"mkcert -install"* ]]
}

@test "unsupported distributions are refused" {
  printf 'ID=alpine\n' > "$LVH_ROOT/etc/os-release"
  run "$REPO/install.sh" --dry-run -y
  [ "$status" -eq 1 ]
  [[ "$output" == *"unsupported"* ]]
}

@test "mysql is refused on debian" {
  run "$REPO/install.sh" --dry-run -y --db mysql
  [ "$status" -eq 1 ]
}

@test "invalid options fail" {
  run "$REPO/install.sh" --ssl openssl
  [ "$status" -eq 1 ]
  run "$REPO/install.sh" --prefix
  [ "$status" -eq 1 ]
  run "$REPO/install.sh" --nope
  [ "$status" -eq 1 ]
}

@test "--script-only copies the script, replacing an old symlink" {
  p="$BATS_TEST_TMPDIR/p"
  mkdir -p "$p/bin"
  echo original > "$BATS_TEST_TMPDIR/old"
  ln -s "$BATS_TEST_TMPDIR/old" "$p/bin/lamp_virtual_host"
  stub sudo 'exec "$@"'
  run "$REPO/install.sh" --script-only --prefix "$p"
  [ "$status" -eq 0 ]
  [ -x "$p/bin/lamp_virtual_host" ]
  [ ! -L "$p/bin/lamp_virtual_host" ]
  [ "$(cat "$BATS_TEST_TMPDIR/old")" = original ]
}

@test "make install and uninstall honour DESTDIR and PREFIX" {
  make -C "$REPO" install DESTDIR="$BATS_TEST_TMPDIR/d" PREFIX=/usr
  [ -x "$BATS_TEST_TMPDIR/d/usr/bin/lamp_virtual_host" ]
  make -C "$REPO" uninstall DESTDIR="$BATS_TEST_TMPDIR/d" PREFIX=/usr
  [ ! -e "$BATS_TEST_TMPDIR/d/usr/bin/lamp_virtual_host" ]
}

@test "arch and derivatives use pacman" {
  printf 'ID=archarm\nID_LIKE=arch\n' > "$LVH_ROOT/etc/os-release"
  stub pacman 'exit 1'
  run "$REPO/install.sh" --dry-run -y --ssl mkcert
  [ "$status" -eq 0 ]
  [[ "$output" == *"+ pacman -Syu --needed --noconfirm"* ]]
  [[ "$output" == *"IncludeOptional conf/lamp-vhosts"* ]]
  [[ "$output" == *"+ systemctl enable php-fpm"* ]]
}

@test "fedora derivatives use dnf" {
  printf 'ID=rocky\nID_LIKE="rhel centos fedora"\n' > "$LVH_ROOT/etc/os-release"
  stub rpm 'exit 1'
  run "$REPO/install.sh" --dry-run -y
  [ "$status" -eq 0 ]
  [[ "$output" == *"+ dnf install -y"*"mod_ssl"* ]]
}

@test "make clean removes only the test images" {
  stub docker 'echo "docker $*" >> "$STUB_LOG"; [ "$1" != images ] || echo lamp-virtual-host-test:fedora-42'
  make -C "$REPO" clean
  grep -qx "docker images --format {{.Repository}}:{{.Tag}} lamp-virtual-host-test" "$STUB_LOG"
  grep -qx "docker rmi lamp-virtual-host-test:fedora-42" "$STUB_LOG"
}

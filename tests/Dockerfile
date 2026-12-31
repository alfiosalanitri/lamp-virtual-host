ARG DISTRO=debian:bookworm
FROM ${DISTRO}
RUN set -e; \
  if command -v apt-get; then \
    apt-get update; apt-get install -y --no-install-recommends bats shellcheck make ca-certificates curl; \
  elif command -v pacman; then \
    sed -i 's/^\[options\]/[options]\nDisableSandbox/' /etc/pacman.conf; \
    if [ -f /etc/pacman.d/gnupg/trustdb.gpg ]; then :; else pacman-key --init; pacman-key --populate; fi; \
    pacman -Syu --noconfirm --needed bats make curl diffutils; \
  else \
    dnf install -y bats make curl which findutils procps-ng openssl; \
  fi

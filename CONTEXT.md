# CONTEXT

## Glossary

- **Website directory**: the folder passed to the script. Its name is the **domain**. It holds `log/`, the **public directory** and, in development, the mkcert certificates.
- **Public directory**: the Apache document root, relative to the website directory (`public_html`, or `-d`).
- **Alias**: an extra host name of the same virtual host (`-a`).
- **Virtual host**: the Apache config file named `<domain>.conf`, plus the link `/var/www/<domain>` to the website directory. The link is what marks a virtual host as existing.
- **Environment**: `development` (mkcert) or `production` (certbot, Let's Encrypt).
- **Pool**: the PHP-FPM pool dedicated to one website, named after the domain without dots.
- **Family**: `debian`, `arch` or `fedora`; derivatives belong to the family whose layout they use.

## Decisions

- **The script detects the family from the directory layout**, so unknown derivatives work. `install.sh` reads `/etc/os-release` instead, because on a bare system there is no layout yet.
- **Arch always uses PHP-FPM** unless `mod_php` is loaded: without a handler Apache would send PHP sources to the browser.
- **Arch and Fedora have no PHP version menu**: their repositories ship one version. AUR packages such as `php81` are not detected.
- **`ProtectHome` is reported, not changed.** Weakening the hardening of `httpd` is the administrator's choice.
- **A certificate failure leaves an HTTP virtual host** rather than a half-created website.
- **Deletion keeps the website files.** It removes the certificate with `certbot delete` only when `production` is chosen.

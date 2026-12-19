#!/bin/sh
set -eu
[ "$(id -u)" -eq 0 ] || { echo 'Run as root.' >&2; exit 1; }
case "$(uname -m)" in armv7*|armv8l) ;; *) echo 'This installer requires an ARMv7 system.' >&2; exit 1;; esac
bundle=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
for binary in gullix-core gullix-init gullix-tui gullix-web; do
  [ -f "$bundle/$binary" ] || { echo "Missing $binary" >&2; exit 1; }
done
[ -f "$bundle/S95gullix" ] || { echo 'Missing init script' >&2; exit 1; }
mkdir -p /usr/local/bin /var/lib/gullix/logs /etc/init.d
chmod 700 /var/lib/gullix
chmod 700 /var/lib/gullix/logs
if [ -x /etc/init.d/S95gullix ]; then /etc/init.d/S95gullix stop; fi
for binary in gullix-core gullix-init gullix-tui gullix-web; do
  cp "$bundle/$binary" "/usr/local/bin/$binary.new"
  chmod 755 "/usr/local/bin/$binary.new"
  mv -f "/usr/local/bin/$binary.new" "/usr/local/bin/$binary"
done
cp "$bundle/S95gullix" /etc/init.d/S95gullix.new
chmod 755 /etc/init.d/S95gullix.new
mv -f /etc/init.d/S95gullix.new /etc/init.d/S95gullix
if [ -f /var/lib/gullix/config/core.ini ]; then
  /etc/init.d/S95gullix start
else
  echo 'Installed. Create a device identity before starting the service:'
  echo '  gullix-init --dir /var/lib/gullix --name Gullix-V3S'
  echo '  /etc/init.d/S95gullix start'
fi

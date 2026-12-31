#!/bin/sh
#
# Seed the ARM configuration files on first boot.
#
# ARM owns arm.yaml and apprise.yaml: its web interface writes the settings
# back to them, as the "arm" user (10037). This script creates them when they
# are absent, owned by that user, and never touches them again.
#
# Without it, the container would create them itself from its defaults, owned
# by root: the web interface could then read the settings but not save them.
#
set -eu

for conf in arm.yaml apprise.yaml; do
    SRC="/etc/quadlets/arm/$conf"
    DST="/var/lib/quadlets/arm/config/$conf"

    if [ -e "$DST" ]; then
        echo "Keeping existing $DST (ARM owns it)"
        continue
    fi

    echo "Seeding $DST from $SRC"
    install -m 0640 -o 10037 -g 10000 "$SRC" "$DST"
done

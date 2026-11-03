#!/bin/bash
# Lets DivanMode keep the Mac awake with the lid closed.
#
# Installs a sudoers rule that allows exactly two commands without a password:
#   /usr/bin/pmset -a disablesleep 1   (lid closed = only the screen turns off)
#   /usr/bin/pmset -a disablesleep 0   (normal sleep)
# Nothing else runs as root. DivanMode then toggles it from its menu and settings.
#
#   Scripts/allow-lid-mode.sh               install the rule (asks for your password once)
#   Scripts/allow-lid-mode.sh --uninstall   remove it and restore normal sleep
set -euo pipefail

RULE=/etc/sudoers.d/divanmode-lid
PMSET=/usr/bin/pmset

if [ "${1:-}" = "--uninstall" ]; then
    sudo "$PMSET" -a disablesleep 0 || true
    sudo rm -f "$RULE"
    echo "Removed $RULE; normal sleep restored."
    exit 0
fi

TMP=$(mktemp)
trap 'rm -f "$TMP"' EXIT
printf '%%admin ALL=(root) NOPASSWD: %s -a disablesleep 1, %s -a disablesleep 0\n' "$PMSET" "$PMSET" > "$TMP"

# Validate before installing so a typo can never break sudo.
sudo visudo -cf "$TMP" >/dev/null
sudo install -m 440 -o root -g wheel "$TMP" "$RULE"
echo "Installed $RULE. DivanMode can now switch lid mode on and off."

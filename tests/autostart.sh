# Run inside the VM as the owner and as another user in the same group.
set -eu
export XDG_RUNTIME_DIR="/run/user/$UID"
entry="$HOME/.config/autostart/FlClashX.desktop"
unit=flclashx-autostart
launcher=/run/current-system/sw/bin/flclashx
old=/opt/FlClashX/FlClashX
binary="$(dirname "$(dirname "$(readlink -f "$launcher")")")/share/flclashx/FlClashX"

desktop() {
    printf '%s\n' '[Desktop Entry]' Type=Application Name=FlClashX \
        'Comment=FlClashX startup script' "Exec=$1" StartupNotify=false Terminal=false
}

wait_for_repair() {
    for _ in {1..50}; do
        if grep -Fqx "Exec=$launcher" "$entry"; then
            desktop "$launcher" | diff -u - "$entry"
            return
        fi
        sleep 0.1
    done
    systemctl --user status "$unit.path" "$unit.service" || true
    exit 1
}

test ! -e "$entry"
mkdir -p "$(dirname "$entry")"
if [ "$(id -un)" = bob ]; then
    desktop "$old" > "$entry"
    systemctl --user start "$unit.path" "$unit.service"
    if systemctl --user is-active --quiet "$unit.path"; then exit 1; fi
    desktop "$old" | diff -u - "$entry"
    exit 0
fi

systemctl --user is-active "$unit.path"
desktop "$binary" > "$entry"
wait_for_repair

# Simulate an existing 0.4.2 entry at activation, without any inotify event.
systemctl --user stop "$unit.path"
desktop "$old" > "$entry"
systemctl --user restart nixos-activation.service
wait_for_repair
systemctl --user is-active "$unit.path"

for _ in {1..3}; do
    rm "$entry"
    desktop "$binary" > "$entry.tmp"
    mv "$entry.tmp" "$entry"
    wait_for_repair
done

systemctl --user daemon-reload
systemctl --user cat app-FlClashX@autostart.service | grep -F "$launcher"

stamp=$(stat -c '%y' "$entry")
systemctl --user start "$unit.service"
test "$stamp" = "$(stat -c '%y' "$entry")"

# New fields, changed order, a long comment and CRLF must survive unchanged.
with_actions() {
    printf '%s\r\n' "# Exec=$binary" '[Desktop Entry]' 'Icon=flclashx' \
        "Exec = $1" 'StartupNotify=true' 'Name=FlClashX' 'Type=Application' \
        "Comment=$binary" 'Actions=Other;' '' '[Desktop Action Other]' \
        'Name=Other' "Exec=$binary"
    printf '# %1500s\r\n' end
}
with_actions "$binary" > "$entry"
systemctl --user start "$unit.service"
with_actions "$launcher" | diff -u - "$entry"

for section in '[Desktop Action Other]' '[Desktop Entry]'; do
    printf '%s\n' "$section" "Exec=$old" "Exec=$binary" > "$entry"
    systemctl --user start "$unit.service"
    printf '%s\n' "$section" "Exec=$old" "Exec=$binary" | diff -u - "$entry"
done

desktop "$binary --custom" > "$entry"
systemctl --user start "$unit.service"
desktop "$binary --custom" | diff -u - "$entry"
rm "$entry"
desktop "$old" > "$HOME/target"
ln -s "$HOME/target" "$entry"
systemctl --user start "$unit.service"
test -L "$entry"
desktop "$old" | diff -u - "$HOME/target"
rm "$entry"
sleep 0.5
test ! -e "$entry"
systemctl --user is-active "$unit.path"

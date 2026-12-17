#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname -- "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
export HOME="$tmp" ATOM_BIN_DIR="$tmp/bin" PATH="$tmp/bin:/usr/bin:/bin"
export XDG_DATA_HOME="$tmp/data" TELEAPP_DIR="$tmp/custom path" PYTHONDONTWRITEBYTECODE=1
unset PYTHONPATH TELEAPP_PYTHON
for dir in "$TELEAPP_DIR" "$XDG_DATA_HOME/teleapp" "$HOME/Projeler/TeleApp"; do
    mkdir -p "$dir/teleapp"
    touch "$dir/teleapp/__init__.py"
    echo 'import os; print(os.path.dirname(os.path.dirname(__file__)))' > "$dir/teleapp/panel_cli.py"
done
[[ $(config/bin/phone-control) == "$TELEAPP_DIR" ]]
unset TELEAPP_DIR
[[ $(config/bin/phone-control) == "$XDG_DATA_HOME/teleapp" ]]
[[ $(XDG_DATA_HOME="$tmp/empty" config/bin/phone-control) == "$HOME/Projeler/TeleApp" ]]
mkdir "$ATOM_BIN_DIR"
cat > "$ATOM_BIN_DIR/phone-control" <<'EOF'
#!/bin/sh
echo "$3" >> "$HOME/routes"
echo 192.0.2.1:5555
EOF
cat > "$ATOM_BIN_DIR/scrcpy" <<'EOF'
#!/bin/sh
if [ ! -f "$HOME/retry" ]; then touch "$HOME/retry"; exit 2; fi
EOF
chmod +x "$ATOM_BIN_DIR"/*
timeout 5 config/bin/phone-mirror --route local --reconnect
[[ $(<"$HOME/routes") == $'local\nlocal' ]]

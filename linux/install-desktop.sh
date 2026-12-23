#!/usr/bin/env bash
# Compila Tiqotiqo para Linux (release) y lo instala para tu usuario:
#   ~/.local/share/tiqotiqo-app/                  la app (tus datos van aparte, en ~/.local/share/app.inlitx.tiqo)
#   ~/.local/share/applications/app.inlitx.tiqo.desktop   entrada en el menú de aplicaciones
#   ~/.local/share/icons/hicolor/256x256/apps/app.inlitx.tiqo.png
# Sin sudo. Para quitarlo: linux/install-desktop.sh --uninstall
set -euo pipefail

ID=app.inlitx.tiqo
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
DATA="${XDG_DATA_HOME:-$HOME/.local/share}"
APP_DIR="$DATA/tiqotiqo-app"
DESKTOP="$DATA/applications/$ID.desktop"
ICON="$DATA/icons/hicolor/256x256/apps/$ID.png"

if [[ "${1:-}" == "--uninstall" ]]; then
  [[ -x "$APP_DIR/tiqo" ]] && rm -rf "$APP_DIR"
  rm -f "$DESKTOP" "$ICON"
  rm -f "${XDG_CONFIG_HOME:-$HOME/.config}/autostart/$ID.desktop"
  update-desktop-database "$DATA/applications" 2>/dev/null || true
  echo "Tiqotiqo desinstalado (tus datos siguen en su sitio)."
  exit 0
fi

if [[ "${1:-}" != "--no-build" ]]; then
  (cd "$ROOT" && flutter build linux --release)
fi

BUNDLE="$ROOT/build/linux/x64/release/bundle"
[[ -x "$BUNDLE/tiqo" ]] || { echo "No encuentro $BUNDLE/tiqo: compila primero." >&2; exit 1; }

# Solo se borra una instalación anterior de la app, nunca una carpeta con datos.
if [[ -e "$APP_DIR" && ! -x "$APP_DIR/tiqo" ]]; then
  echo "$APP_DIR existe y no es una instalación de Tiqotiqo: no la toco." >&2
  exit 1
fi
rm -rf "$APP_DIR"
mkdir -p "$APP_DIR" "$(dirname "$DESKTOP")" "$(dirname "$ICON")"
cp -r "$BUNDLE/." "$APP_DIR/"
cp "$ROOT/assets/brand/icon.png" "$ICON"

cat > "$DESKTOP" <<EOF
[Desktop Entry]
Type=Application
Name=Tiqotiqo
GenericName=Tasks and calendar
GenericName[es]=Tareas y calendario
Comment=Tasks, calendar, habits, Focus, notes and studies
Comment[es]=Tareas, calendario, hábitos, Focus, notas y estudios
Exec="$APP_DIR/tiqo" %U
Icon=$ID
Terminal=false
Categories=Office;ProjectManagement;Calendar;
Keywords=tasks;todo;calendar;habits;pomodoro;focus;notes;
Keywords[es]=tareas;calendario;hábitos;pomodoro;focus;notas;
StartupWMClass=$ID
StartupNotify=true
X-GNOME-UsesNotifications=true
EOF

update-desktop-database "$DATA/applications" 2>/dev/null || true
gtk-update-icon-cache -q "$DATA/icons/hicolor" 2>/dev/null || true
echo "Instalado: búscalo como «Tiqotiqo» en el menú de aplicaciones."

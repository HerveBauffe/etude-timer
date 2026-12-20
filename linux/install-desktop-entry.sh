#!/bin/sh
# Ajoute Étude Timer au menu des applications de l'utilisateur, avec son icône.
# Sous Wayland (GNOME, KDE…), c'est la seule façon d'avoir l'icône dans le dock :
# le compositeur associe la fenêtre à l'entrée de bureau par son identifiant.
# Installe aussi l'extension GNOME Shell qui montre la progression du bloc dans la barre du haut.
# À relancer si le dossier de l'appli est déplacé. Rien n'est installé hors de ~/.local/share.
set -eu
DIR=$(cd "$(dirname "$0")" && pwd)
ID=be.etudetimer.etude_timer
DATA=${XDG_DATA_HOME:-$HOME/.local/share}

mkdir -p "$DATA/applications" "$DATA/icons/hicolor/256x256/apps"
cp "$DIR/data/app_icon.png" "$DATA/icons/hicolor/256x256/apps/$ID.png"
cat > "$DATA/applications/$ID.desktop" <<DESKTOP
[Desktop Entry]
Type=Application
Name=Étude Timer
Comment=Suivi du temps d'étude par cours
Exec="$DIR/etude_timer"
Icon=$ID
Terminal=false
Categories=Education;Utility;
StartupWMClass=$ID
DESKTOP
command -v update-desktop-database >/dev/null 2>&1 && update-desktop-database "$DATA/applications" || true
command -v gtk-update-icon-cache >/dev/null 2>&1 && gtk-update-icon-cache -q "$DATA/icons/hicolor" || true
echo "Entrée de bureau installée : $DATA/applications/$ID.desktop"

EXT=etude-timer@etudetimer.be
if [ -d "$DIR/gnome-extension/$EXT" ]; then
  mkdir -p "$DATA/gnome-shell/extensions"
  rm -rf "$DATA/gnome-shell/extensions/$EXT"
  cp -r "$DIR/gnome-extension/$EXT" "$DATA/gnome-shell/extensions/$EXT"
  command -v gnome-extensions >/dev/null 2>&1 && gnome-extensions enable "$EXT" 2>/dev/null || true
  echo "Extension GNOME installée : déconnecte-toi puis reconnecte-toi une fois pour voir la barre."
fi

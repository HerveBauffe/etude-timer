#!/usr/bin/env bash
# Build Linux release + paquet RPM (Fedora, openSUSE…).
# Prérequis (Fedora) : sudo dnf install clang cmake ninja-build pkgconf-pkg-config gtk3-devel xz-devel rpm-build
# Option :  ./scripts/build_rpm.sh --no-build   → réutilise le bundle déjà compilé.
#
# Installation : /opt/etude-timer (bundle Flutter), lanceur /usr/bin/etude-timer, entrée de bureau
# et icône système. Les données restent dans le dossier par défaut de l'utilisateur
# (le mode portable ne s'active que si « EtudeTimerData » existe déjà à côté de l'exécutable).
set -euo pipefail
cd "$(dirname "$0")/.."

command -v rpmbuild >/dev/null || { echo "rpmbuild introuvable : sudo dnf install rpm-build" >&2; exit 1; }

if [ "${1:-}" != "--no-build" ]; then
  # Flutter peut réutiliser une police d'icônes allégée d'un ancien build (les icônes ajoutées depuis
  # s'affichent alors en carrés) : on efface les ressources en cache avant chaque build.
  rm -rf build/flutter_assets build/app/intermediates/flutter
  flutter build linux --release --split-debug-info=build/debug-info
fi

REL=build/linux/x64/release/bundle
[ -d "$REL" ] || { echo "Dossier de build introuvable : $REL" >&2; exit 1; }

# Version de pubspec.yaml : « 2.4.0+1 » → Version 2.4.0, Release 1.
FULL=$(sed -n 's/^version: *//p' pubspec.yaml)
VERSION=${FULL%%+*}
RELEASE=${FULL#*+}
[ "$RELEASE" = "$FULL" ] && RELEASE=1
ID=be.etudetimer.etude_timer
# Noms des bibliothèques embarquées (lib/), points échappés, séparés par « | ».
BUNDLED_LIBS=$(ls "$REL/lib" | sed 's/[.]/[.]/g' | paste -sd'|')

TOP=$(pwd)/build/rpm
rm -rf "$TOP"
mkdir -p "$TOP"/{BUILD,RPMS,SOURCES,SPECS,SRPMS}

# Entrée de bureau : l'identifiant doit correspondre à APPLICATION_ID (icône du dock sous Wayland).
cat > "$TOP/SOURCES/$ID.desktop" <<DESKTOP
[Desktop Entry]
Type=Application
Name=Étude Timer
Comment=Suivi du temps d'étude par cours
Exec=/usr/bin/etude-timer
Icon=$ID
Terminal=false
Categories=Education;
StartupWMClass=$ID
DESKTOP

cat > "$TOP/SPECS/etude-timer.spec" <<SPEC
# Bundle Flutter précompilé : pas de paquet debuginfo, pas de retouche des binaires.
%global debug_package %{nil}
%global __os_install_post %{nil}
# Les bibliothèques embarquées ne sont ni exportées ni exigées du système ; leurs propres
# dépendances (GTK, epoxy…) restent détectées automatiquement.
%global __provides_exclude_from ^/opt/etude-timer/.*\$
# libjvm.so : exigé par libdartjni.so (paquet jni), qui ne sert que sous Android.
%global __requires_exclude ^($BUNDLED_LIBS|libjvm[.]so)


Name:           etude-timer
Version:        $VERSION
Release:        $RELEASE%{?dist}
Summary:        Suivi du temps d'étude par cours (Pomodoro, Flow Zone)
License:        Proprietary
ExclusiveArch:  x86_64
Requires:       gtk3
Recommends:     libnotify
Recommends:     libcanberra-gtk3

%description
Étude Timer mesure le temps d'étude par cours (minuteurs Pomodoro et Flow Zone),
avec statistiques, planning et synchronisation WebDAV.

%install
mkdir -p %{buildroot}/opt/etude-timer %{buildroot}%{_bindir} \\
  %{buildroot}%{_datadir}/applications %{buildroot}%{_datadir}/icons/hicolor/256x256/apps
cp -a $TOP/../linux/x64/release/bundle/. %{buildroot}/opt/etude-timer/
# Le script d'entrée de bureau par utilisateur ne sert qu'au bundle tar.gz.
rm -f %{buildroot}/opt/etude-timer/install-desktop-entry.sh
# Extension GNOME Shell (barre du haut) : chaque utilisateur l'active une fois
# (gnome-extensions enable etude-timer@etudetimer.be, puis déconnexion / reconnexion).
mkdir -p %{buildroot}%{_datadir}/gnome-shell/extensions
mv %{buildroot}/opt/etude-timer/gnome-extension/etude-timer@etudetimer.be %{buildroot}%{_datadir}/gnome-shell/extensions/
rmdir %{buildroot}/opt/etude-timer/gnome-extension
ln -s /opt/etude-timer/etude_timer %{buildroot}%{_bindir}/etude-timer
install -m 644 $TOP/SOURCES/$ID.desktop %{buildroot}%{_datadir}/applications/$ID.desktop
install -m 644 %{buildroot}/opt/etude-timer/data/app_icon.png \\
  %{buildroot}%{_datadir}/icons/hicolor/256x256/apps/$ID.png

%files
/opt/etude-timer
%{_bindir}/etude-timer
%{_datadir}/applications/$ID.desktop
%{_datadir}/icons/hicolor/256x256/apps/$ID.png
%{_datadir}/gnome-shell/extensions/etude-timer@etudetimer.be
SPEC

rpmbuild --define "_topdir $TOP" -bb "$TOP/SPECS/etude-timer.spec"

mkdir -p dist
RPM=$(find "$TOP/RPMS" -name '*.rpm' | head -n1)
cp "$RPM" dist/
OUT=dist/$(basename "$RPM")

echo
echo "Paquet RPM : $OUT ($(du -h "$OUT" | cut -f1))"
echo "Installation : sudo dnf install ./$OUT"

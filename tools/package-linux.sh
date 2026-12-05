#!/bin/sh
# package-linux.sh [VERSION] [PLUGIN.3gx]: a portable Linux build of Stars Deluxe in dist/
# (git-ignored), for desktop Linux and Steam Deck (desktop mode / SteamOS).
# Takes the self-built azahar binary (.local/azahar-linux-build, see emulator/README.md
# "Desktop (Linux / Steam Deck) build"), bundles Qt with linuxdeploy when available,
# and adds the HD font, the title logo, the title theme and the plugin next to the
# executable (stars_overlay.cpp looks beside the executable first).
#
# Without linuxdeploy/appimagetool the result is a plain tarball that needs the
# system Qt 6 it was built against; with them it also produces an AppImage, which
# is the recommended form for Steam Deck / SteamOS (immutable system).
set -eu
R=$(cd "$(dirname "$0")/.." && pwd); cd "$R"
V="${1:-0.1.0-beta.2}"
PLUGIN="${2:-}"
B=".local/azahar-linux-build"
SRC=".local/azahar-src"
OUT="dist/StarsDeluxe-$V-linux-x86_64"
TAR="dist/StarsDeluxe-$V-linux-x86_64.tar.gz"
die() { echo "package-linux: $*" >&2; exit 1; }

exe=$(find "$B/bin" -maxdepth 2 -type f -name azahar | head -n 1)
[ -n "$exe" ] || die "no azahar binary under $B/bin (build it first)"
if [ -z "$PLUGIN" ]; then
    if [ -f plugin/usum-onescreen.3gx ]; then PLUGIN="plugin/usum-onescreen.3gx"
    else PLUGIN=".local/release/usum-onescreen-$V.3gx"; fi
fi
[ -f "$PLUGIN" ] || die "no plugin at $PLUGIN (build it with tools/build-plugin.sh, or download it from the release)"

rm -rf "$OUT" "$TAR"; mkdir -p "$OUT"
cp "$exe" "$OUT/stars-deluxe"
chmod +x "$OUT/stars-deluxe"
# Bundled shared libraries the build left beside the binary, if any.
for so in "$(dirname "$exe")"/*.so*; do [ -f "$so" ] && cp "$so" "$OUT/" || true; done

cp art/logo/stars-deluxe-logo.png "$OUT/title-logo.png"
cp art/music/stars-deluxe-title.m4a "$OUT/title-theme.m4a"
cp "$SRC/src/android/app/src/main/assets/fonts/Nunito.ttf" "$OUT/Nunito.ttf"
cp "$PLUGIN" "$OUT/usum-onescreen.3gx"

cp LICENSE "$OUT/LICENSE-StarsDeluxe.txt"
cp docs/PLAYING.md "$OUT/PLAYING.md"
mkdir -p "$OUT/licenses"
cp licenses/* "$OUT/licenses/"
cp plugin/THIRD-PARTY.md "$OUT/licenses/THIRD-PARTY.md"

# Desktop entry (Steam Deck desktop mode and any freedesktop desktop).
cat > "$OUT/stars-deluxe.desktop" <<'EOF'
[Desktop Entry]
Type=Application
Name=Stars Deluxe
Comment=Pokémon Ultra Sun on one widescreen HD screen (bring your own game)
Exec=stars-deluxe
Icon=stars-deluxe
Categories=Game;Emulator;
Keywords=Pokemon;Ultra Sun;3DS;Azahar;
Terminal=false
EOF
cp art/logo/stars-deluxe-logo.png "$OUT/stars-deluxe.png"

# Launcher shim: run the bundled binary regardless of the caller's cwd, so the
# title assets and plugin next to the executable are always found.
cat > "$OUT/run.sh" <<'EOF'
#!/bin/sh
cd "$(cd "$(dirname "$0")" && pwd)"
exec ./stars-deluxe "$@"
EOF
chmod +x "$OUT/run.sh"

if command -v linuxdeploy >/dev/null 2>&1 && command -v appimagetool >/dev/null 2>&1; then
    APPDIR="dist/StarsDeluxe.AppDir"
    rm -rf "$APPDIR"; mkdir -p "$APPDIR/usr/bin" "$APPDIR/usr/share/applications" "$APPDIR/usr/share/icons/hicolor/512x512/apps"
    cp "$OUT/stars-deluxe" "$APPDIR/usr/bin/"
    cp "$OUT/stars-deluxe.desktop" "$APPDIR/usr/share/applications/"
    cp "$OUT/stars-deluxe.png" "$APPDIR/usr/share/icons/hicolor/512x512/apps/stars-deluxe.png"
    cp "$OUT/title-logo.png" "$OUT/title-theme.m4a" "$OUT/Nunito.ttf" "$OUT/usum-onescreen.3gx" "$APPDIR/usr/bin/"
    # Bundle only the Qt plugins the app uses, instead of linuxdeploy-plugin-qt's whole
    # plugin directory: desktop distros add plugins with missing optional dependencies
    # (e.g. KDE's kimg_jxr needs libjpegxr, which aborts the qt plugin on CachyOS).
    QT_PLUGINS=$( (command -v qmake6 >/dev/null 2>&1 && qmake6 -query QT_INSTALL_PLUGINS) || echo /usr/lib/qt6/plugins)
    for p in platforms/libqxcb.so platforms/libqwayland.so platforms/libqoffscreen.so platforms/libqminimal.so \
             xcbglintegrations/libqxcb-egl-integration.so xcbglintegrations/libqxcb-glx-integration.so \
             wayland-shell-integration/libxdg-shell.so wayland-decoration-client/libbradient.so \
             wayland-graphics-integration-client/libqt-plugin-wayland-egl.so \
             wayland-graphics-integration-client/libvulkan-server.so \
             imageformats/libqgif.so imageformats/libqico.so imageformats/libqjpeg.so \
             imageformats/libqsvg.so imageformats/libqwebp.so iconengines/libqsvgicon.so \
             multimedia/libffmpegmediaplugin.so tls/libqopensslbackend.so tls/libqcertonlybackend.so \
             platforminputcontexts/libibusplatforminputcontextplugin.so \
             platforminputcontexts/libcomposeplatforminputcontextplugin.so; do
        if [ -f "$QT_PLUGINS/$p" ]; then
            mkdir -p "$APPDIR/usr/plugins/$(dirname "$p")"
            cp "$QT_PLUGINS/$p" "$APPDIR/usr/plugins/$p"
        fi
    done
    printf '[Paths]\nPrefix = ..\nPlugins = plugins\nImports = qml\nQml2Imports = qml\n' > "$APPDIR/usr/bin/qt.conf"
    linuxdeploy --appdir "$APPDIR" >/dev/null
    appimagetool "$APPDIR" "dist/StarsDeluxe-$V-linux-x86_64.AppImage" >/dev/null
    echo "package-linux: dist/StarsDeluxe-$V-linux-x86_64.AppImage"
else
    echo "package-linux: no linuxdeploy/appimagetool on PATH; tarball needs the system Qt 6 it was built against"
fi

tar -C dist -czf "$TAR" "$(basename "$OUT")"
echo "package-linux: $TAR ($(du -h "$TAR" | cut -f1))"

#!/bin/sh
# package-distros.sh [VERSION]: Fedora .rpm + Debian/Ubuntu .deb packages for the
# VetTV-Studios Linux build, wrapping the AppImage made by tools/package-linux.sh.
# The AppImage is the distro-agnostic payload (it bundles Qt and the game binary);
# these packages only install it under /opt/stars-deluxe with a `stars-deluxe`
# launcher, a desktop entry and an icon, so the same package content works on
# Fedora, Debian and Ubuntu. Needs nfpm (https://nfpm.goreleaser.com) on PATH.
set -eu
R=$(cd "$(dirname "$0")/.." && pwd); cd "$R"
V="${1:-0.1.0-beta.3}"
BASE="${V%%-*}"                 # 0.1.0
PRE="${V#*-}"                    # beta.3
[ "$PRE" != "$V" ] || PRE=""
APPIMAGE="dist/StarsDeluxe-$V-linux-x86_64.AppImage"
TARDIR="dist/StarsDeluxe-$V-linux-x86_64"
STAGE="dist/distro-stage"
die() { echo "package-distros: $*" >&2; exit 1; }
[ -f "$APPIMAGE" ] || die "no $APPIMAGE (run tools/package-linux.sh $V first, with linuxdeploy/appimagetool)"
[ -d "$TARDIR" ] || die "no $TARDIR (run tools/package-linux.sh $V first)"
command -v nfpm >/dev/null 2>&1 || die "nfpm not on PATH (https://github.com/goreleaser/nfpm/releases)"

rm -rf "$STAGE"; mkdir -p "$STAGE/licenses"
cp "$APPIMAGE" "$STAGE/StarsDeluxe.AppImage"
cp "$TARDIR/stars-deluxe.desktop" "$STAGE/stars-deluxe.desktop"
cp "$TARDIR/stars-deluxe.png" "$STAGE/stars-deluxe.png"
cp "$TARDIR/PLAYING.md" "$STAGE/PLAYING.md"
cp "$TARDIR/LICENSE-StarsDeluxe.txt" "$STAGE/licenses/"
cp -r "$TARDIR/licenses/." "$STAGE/licenses/"

# Launcher: prefer FUSE; fall back to extract-and-run where FUSE is unavailable
# (unprivileged containers, some SteamOS setups).
cat > "$STAGE/stars-deluxe" <<'EOF'
#!/bin/sh
APP=/opt/stars-deluxe/StarsDeluxe.AppImage
if [ -e /dev/fuse ]; then
    exec "$APP" "$@"
else
    exec env APPIMAGE_EXTRACT_AND_RUN=1 "$APP" "$@"
fi
EOF
chmod 0755 "$STAGE/stars-deluxe" "$STAGE/StarsDeluxe.AppImage"

export STARS_VERSION="$BASE" STARS_PRERELEASE="$PRE"
build() { # $1 = deb|rpm, $2 = output file
    mkdir -p dist
    nfpm package --packager "$1" --config tools/distro/nfpm.yaml --target "$2"
}
DEB="dist/StarsDeluxe-$V-debian_amd64.deb"
DEB_UBUNTU="dist/StarsDeluxe-$V-ubuntu_amd64.deb"
RPM="dist/StarsDeluxe-$V-fedora.x86_64.rpm"
build deb "$DEB"
cp "$DEB" "$DEB_UBUNTU"   # identical payload/control: one package serves Debian and Ubuntu
build rpm "$RPM"
echo "package-distros: $DEB"
echo "package-distros: $DEB_UBUNTU (identical package, Ubuntu name)"
echo "package-distros: $RPM"

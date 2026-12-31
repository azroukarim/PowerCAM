#!/bin/sh
# PowerCAM Universal Installer for Enigma2
# Installs the tested compiled plugin.pyc on Python 3 Enigma2 images.
#
# One-line install (after this repository is published):
#   wget -qO- https://raw.githubusercontent.com/azroukarim/PowerCAM/main/install.sh | sh
#
# Options:
#   --arch TARGET     Force architecture: arm | arm64 | mipsel | mipseloe2 | sh4
#   --offline FILE    Use a local official powercam_v2-icam-*_py3.tar.gz archive
#   --no-restart      Do not restart Enigma2 after installation
#   --no-bouquet      Do not install/register the Sky DE iCAM bouquet
#   -h, --help        Show this help

set -u

REPO_RAW="${POWERCAM_REPO_RAW:-https://raw.githubusercontent.com/azroukarim/PowerCAM/main}"
FILES_BASE="${POWERCAM_FILES_BASE:-http://files.powercam.me}"
PLUGIN_REL="usr/lib/enigma2/python/Plugins/Extensions/PowerCAM"
PLUGIN_DST="/$PLUGIN_REL"
CFG_DIR="/etc/tuxbox/powercam"

ARCH_OVERRIDE=""
NO_RESTART=0
NO_BOUQUET=0
OFFLINE=""

say() { echo "[PowerCAM] $*"; }
die() { echo "[PowerCAM] ERROR: $*" >&2; exit 1; }

usage() {
	cat <<'EOF'
PowerCAM Installer for Enigma2 (compiled plugin.pyc)

Usage:
  sh install.sh [options]

Options:
  --arch TARGET     Force architecture: arm | arm64 | mipsel | mipseloe2 | sh4
  --offline FILE    Use a local official powercam_v2-icam-*_py3.tar.gz archive
  --no-restart      Do not restart Enigma2 after installation
  --no-bouquet      Do not install/register the Sky DE iCAM bouquet
  -h, --help        Show this help

Automatic detection handles arm, aarch64/arm64, mips/mipsel, mipsel OE2.0, sh4.
EOF
}

while [ $# -gt 0 ]; do
	case "$1" in
		--arch)
			[ $# -ge 2 ] || die "--arch requires a value"
			ARCH_OVERRIDE="$2"
			shift 2
			;;
		--arch=*)
			ARCH_OVERRIDE="${1#--arch=}"
			shift
			;;
		--offline)
			[ $# -ge 2 ] || die "--offline requires a file path"
			OFFLINE="$2"
			shift 2
			;;
		--offline=*)
			OFFLINE="${1#--offline=}"
			shift
			;;
		--no-restart)
			NO_RESTART=1
			shift
			;;
		--no-bouquet)
			NO_BOUQUET=1
			shift
			;;
		-h|--help)
			usage
			exit 0
			;;
		*)
			usage
			die "unknown option: $1"
			;;
	esac
done

[ "$(id -u)" = "0" ] || die "must be run as root"

fetch() {
	_url="$1"
	_out="$2"
	_fetch_url="$_url"
	# raw.githubusercontent.com can briefly serve an older object from an
	# intermediate cache after a commit. Add a changing query only for GitHub
	# raw files; the official binary URL must remain untouched.
	case "$_fetch_url" in
		https://raw.githubusercontent.com/*)
			_fetch_url="${_fetch_url}?cb=$(date +%s 2>/dev/null || echo 1)"
			;;
	esac
	if command -v wget >/dev/null 2>&1; then
		wget -q -T 30 -O "$_out" "$_fetch_url" 2>/dev/null && [ -s "$_out" ] && return 0
		wget --no-check-certificate -q -T 30 -O "$_out" "$_fetch_url" 2>/dev/null && [ -s "$_out" ] && return 0
	fi
	if command -v curl >/dev/null 2>&1; then
		curl -fsSL --connect-timeout 30 -o "$_out" "$_fetch_url" 2>/dev/null && [ -s "$_out" ] && return 0
	fi
	return 1
}

detect_arch() {
	if [ -n "$ARCH_OVERRIDE" ]; then
		echo "$ARCH_OVERRIDE"
		return
	fi
	_machine=$(uname -m 2>/dev/null || echo unknown)
	case "$_machine" in
		aarch64|arm64)
			echo "arm64"
			;;
		armv*|arm*)
			echo "arm"
			;;
		mips*)
			if cat /etc/issue /etc/oe-version /etc/os-release /etc/image-version 2>/dev/null | grep -qiE 'OE.?2\.0|opendreambox|dreamos|dream.?elite'; then
				echo "mipseloe2"
			else
				echo "mipsel"
			fi
			;;
		sh4*|sh_4*)
			echo "sh4"
			;;
		*)
			echo ""
			;;
	esac
}

TARGET=$(detect_arch)
case "$TARGET" in
	arm|arm64|mipsel|mipseloe2|sh4)
		;;
	"")
		die "unsupported CPU architecture. Use --arch arm|arm64|mipsel|mipseloe2|sh4"
		;;
	*)
		die "invalid architecture: $TARGET (expected arm|arm64|mipsel|mipseloe2|sh4)"
		;;
esac

if command -v python3 >/dev/null 2>&1; then
	PYBIN="python3"
elif command -v python >/dev/null 2>&1; then
	PYBIN="python"
else
	PYBIN=""
fi
if [ -n "$PYBIN" ]; then
	PY_VER=$($PYBIN -c 'import sys; print(sys.version_info[0])' 2>/dev/null || echo "?")
else
	PY_VER="?"
fi

_self_dir=$(dirname "$0" 2>/dev/null || echo ".")
[ -n "$_self_dir" ] || _self_dir="."
SELF_DIR=$(cd "$_self_dir" 2>/dev/null && pwd)
[ -n "$SELF_DIR" ] || SELF_DIR="."

TMP_BASE="${TMPDIR:-/tmp}"
TMP_DIR="$TMP_BASE/powercam-install.$$"
mkdir -p "$TMP_DIR" || die "cannot create temporary directory: $TMP_DIR"
cleanup() { rm -rf "$TMP_DIR"; }
trap cleanup EXIT INT TERM HUP

say "Detected CPU: $(uname -m 2>/dev/null || echo unknown) -> target: $TARGET"
say "Detected Python: $PY_VER${PYBIN:+ ($PYBIN)}"

# ---------------------------------------------------------------------------
# 1. Obtain the compiled plugin (local checkout or GitHub raw)
# ---------------------------------------------------------------------------
SRC_PLUGIN=""
if [ -f "$SELF_DIR/plugin/$PLUGIN_REL/plugin.pyc" ]; then
	SRC_PLUGIN="$SELF_DIR/plugin/$PLUGIN_REL"
	say "Using local compiled plugin."
else
	SRC_PLUGIN="$TMP_DIR/plugin/$PLUGIN_REL"
	mkdir -p "$SRC_PLUGIN" || die "cannot create plugin temp directory"
	say "Downloading compiled plugin from GitHub..."
	for _f in __init__.py plugin.pyc keymap.xml powercam.png; do
		fetch "$REPO_RAW/plugin/$PLUGIN_REL/$_f" "$SRC_PLUGIN/$_f" || \
			die "failed to download $_f (set POWERCAM_REPO_RAW or run from a cloned repository)"
	done
fi

for _f in __init__.py plugin.pyc keymap.xml powercam.png; do
	[ -s "$SRC_PLUGIN/$_f" ] || die "missing compiled plugin file: $_f"
done

# ---------------------------------------------------------------------------
# 1b. Obtain the hardened init/cam script (repository version, not vendor)
# ---------------------------------------------------------------------------
INIT_SCRIPT=""
if [ -f "$SELF_DIR/files/softcam.PowerCAM" ]; then
	INIT_SCRIPT="$SELF_DIR/files/softcam.PowerCAM"
	say "Using local hardened init script."
else
	INIT_SCRIPT="$TMP_DIR/softcam.PowerCAM"
	say "Downloading hardened init script from GitHub..."
	fetch "$REPO_RAW/files/softcam.PowerCAM" "$INIT_SCRIPT" || \
		die "failed to download files/softcam.PowerCAM (set POWERCAM_REPO_RAW or run from a cloned repository)"
fi
[ -s "$INIT_SCRIPT" ] || die "missing init script source: files/softcam.PowerCAM"

# ---------------------------------------------------------------------------
# 2. Obtain official architecture binaries (vendor cache or files.powercam.me)
# ---------------------------------------------------------------------------
TARBALL_NAME="powercam_v2-icam-${TARGET}_py3.tar.gz"
TARBALL="$TMP_DIR/$TARBALL_NAME"
if [ -n "$OFFLINE" ]; then
	[ -f "$OFFLINE" ] || die "offline archive not found: $OFFLINE"
	TARBALL="$OFFLINE"
	say "Using offline archive: $TARBALL"
elif [ -f "$SELF_DIR/vendor/$TARBALL_NAME" ]; then
	TARBALL="$SELF_DIR/vendor/$TARBALL_NAME"
	say "Using local vendor archive: $TARBALL_NAME"
else
	_url="$FILES_BASE/$TARBALL_NAME"
	say "Downloading PowerCAM binary package for $TARGET..."
	if ! fetch "$_url" "$TARBALL"; then
		fetch "https://files.powercam.me/$TARBALL_NAME" "$TARBALL" || \
			die "failed to download $TARBALL_NAME. Check internet or use --offline FILE"
	fi
fi

tar -tzf "$TARBALL" >/dev/null 2>&1 || die "invalid or corrupted archive: $TARBALL"
tar -xzf "$TARBALL" -C "$TMP_DIR" || die "failed to extract archive: $TARBALL"

PKG="$TMP_DIR"
[ -f "$PKG/etc/tuxbox/powercam/powercam" ] || die "powercam binary not found in archive"
[ -f "$PKG/etc/init.d/softcam.PowerCAM" ] || die "softcam.PowerCAM init script not found in archive"

# ---------------------------------------------------------------------------
# 3. Backup current plugin/binary (temporary, for rollback until next reboot)
# ---------------------------------------------------------------------------
BK_DIR="/tmp/powercam-backup-$(date +%Y%m%d-%H%M%S 2>/dev/null || echo now)"
mkdir -p "$BK_DIR" 2>/dev/null || true
if [ -d "$PLUGIN_DST" ]; then
	cp -a "$PLUGIN_DST" "$BK_DIR/PowerCAM" 2>/dev/null || true
fi
if [ -f "$CFG_DIR/powercam" ]; then
	cp -a "$CFG_DIR/powercam" "$BK_DIR/powercam" 2>/dev/null || true
fi
say "Backup saved to $BK_DIR"

# ---------------------------------------------------------------------------
# 4. Install binary, hash/version files and required crypto library
# ---------------------------------------------------------------------------
mkdir -p "$CFG_DIR" "$PLUGIN_DST" /etc/init.d /usr/camscript /usr/script /usr/lib || \
	die "failed to create installation directories"

cp -f "$PKG/etc/tuxbox/powercam/powercam" "$CFG_DIR/powercam" || die "failed to install powercam binary"
chmod 755 "$CFG_DIR/powercam"

for _f in powercam_hash powercam_ver.conf; do
	if [ -f "$PKG/etc/tuxbox/powercam/$_f" ]; then
		cp -f "$PKG/etc/tuxbox/powercam/$_f" "$CFG_DIR/$_f" || die "failed to install $_f"
		chmod 644 "$CFG_DIR/$_f"
	fi
done

for _lib in "$PKG"/usr/lib/libcrypto.so.*; do
	[ -f "$_lib" ] || continue
	_name=${_lib##*/}
	if [ -f "/usr/lib/$_name" ]; then
		cp -a "/usr/lib/$_name" "$BK_DIR/$_name" 2>/dev/null || true
	fi
	cp -f "$_lib" "/usr/lib/$_name" || die "failed to install $_name"
	chmod 755 "/usr/lib/$_name"
	say "Installed library: /usr/lib/$_name"
done

install_script() {
	_src="$1"
	_dst="$2"
	_mode="$3"
	if [ -f "$_src" ]; then
		cp -f "$_src" "$_dst" || die "failed to install $_dst"
		chmod "$_mode" "$_dst"
	fi
}
# Always install the hardened init/cam script. The copies inside the
# official archive block on ping/OSD wget calls and inherit LD_PRELOAD from
# HD Satelit's hds-cam-tranzitie, which makes PowerCAM hang before it
# detaches and get killed by HdsModuleAcces after its startup timeout.
install_script "$INIT_SCRIPT" /etc/init.d/softcam.PowerCAM 755
install_script "$INIT_SCRIPT" /usr/camscript/Ncam_PowerCAM.sh 755
install_script "$INIT_SCRIPT" /usr/script/PowerCAM_cam.sh 755

# ---------------------------------------------------------------------------
# 5. Install bouquet (without clobbering existing user bouquets)
# ---------------------------------------------------------------------------
if [ "$NO_BOUQUET" = "0" ] && [ -f "$PKG/etc/enigma2/userbouquet.SkyDE_ICAM.tv" ]; then
	if [ ! -f /etc/enigma2/userbouquet.SkyDE_ICAM.tv ]; then
		mkdir -p /etc/enigma2
		cp -f "$PKG/etc/enigma2/userbouquet.SkyDE_ICAM.tv" /etc/enigma2/userbouquet.SkyDE_ICAM.tv || \
			die "failed to install Sky DE iCAM bouquet"
		chmod 644 /etc/enigma2/userbouquet.SkyDE_ICAM.tv
		say "Installed Sky DE iCAM bouquet."
	else
		say "Existing userbouquet.SkyDE_ICAM.tv preserved."
	fi
	if [ -f /etc/enigma2/bouquets.tv ] && ! grep -q 'userbouquet.SkyDE_ICAM.tv' /etc/enigma2/bouquets.tv 2>/dev/null; then
		echo '#SERVICE 1:7:1:0:0:0:0:0:0:0:FROM BOUQUET "userbouquet.SkyDE_ICAM.tv" ORDER BY bouquet' >> /etc/enigma2/bouquets.tv
		say "Registered Sky DE iCAM bouquet in bouquets.tv."
	fi
fi

# ---------------------------------------------------------------------------
# 6. Install the Python plugin source and compile bytecode
# ---------------------------------------------------------------------------
# Install the repository's Python plugin source (if available). The installer
# compiles plugin.py to plugin.pyc for deterministic loading. If plugin.py is
# not available (e.g. removed from the repository), plugin.pyc is installed
# directly from the repository's compiled bytecode.
rm -f "$PLUGIN_DST/__init__.pyc" "$PLUGIN_DST/__init__.pyo" \
	"$PLUGIN_DST/plugin.pyc" "$PLUGIN_DST/plugin.pyo" 2>/dev/null || true
rm -rf "$PLUGIN_DST/__pycache__" 2>/dev/null || true

# Copy core plugin files that always exist
for _f in __init__.py plugin.pyc keymap.xml powercam.png; do
	cp -f "$SRC_PLUGIN/$_f" "$PLUGIN_DST/$_f" || die "failed to install plugin file: $_f"
	chmod 644 "$PLUGIN_DST/$_f"
done

# Conditionally copy plugin.py source (may be absent if removed from repo)
if [ -f "$SRC_PLUGIN/plugin.py" ]; then
	cp -f "$SRC_PLUGIN/plugin.py" "$PLUGIN_DST/plugin.py"
	chmod 644 "$PLUGIN_DST/plugin.py"
	# Compile plugin.py to plugin.pyc for Python 3
	python3 -c "import py_compile; py_compile.compile('$PLUGIN_DST/plugin.py', '$PLUGIN_DST/plugin.pyc', doraise=True)" 2>/dev/null || \
	    python3 - <<'PYEOF'
import py_compile, os, sys
try:
    py_compile.compile('$PLUGIN_DST/plugin.py', '$PLUGIN_DST/plugin.pyc', doraise=True)
except Exception:
    if os.path.exists('$PLUGIN_DST/plugin.pyc'):
        os.remove('$PLUGIN_DST/plugin.pyc')
PYEOF
sync
else
	# plugin.py not present; ensure plugin.pyc is in place from the repo
	# (it was downloaded in step 1 alongside __init__.py etc.)
	if [ ! -f "$PLUGIN_DST/plugin.pyc" ]; then
		die "plugin.pyc not found — source file plugin.py is required for fresh install"
	fi
fi
sync

sync
say "PowerCAM installed successfully."
say "  Target: $TARGET, Python: $PY_VER"
say "  Plugin: $PLUGIN_DST"
say "  Binary: $CFG_DIR/powercam (version: $(cat "$CFG_DIR/powercam_ver.conf" 2>/dev/null || echo unknown))"

# ---------------------------------------------------------------------------
# 7. Restart Enigma2 so the plugin appears in the plugin menu
# ---------------------------------------------------------------------------
if [ "$NO_RESTART" = "0" ]; then
	say "Restarting Enigma2..."
	if command -v init >/dev/null 2>&1; then
		init 4 >/dev/null 2>&1 || true
		sleep 2
		init 3 >/dev/null 2>&1 || true
	elif command -v systemctl >/dev/null 2>&1; then
		systemctl restart enigma2 >/dev/null 2>&1 || true
	else
		say "Please restart Enigma2 manually."
	fi
else
	say "Enigma2 restart skipped (--no-restart)."
fi

exit 0

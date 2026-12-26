#!/bin/sh
# PowerCAM Universal Uninstaller for Enigma2
#
# One-line uninstall (after this repository is published):
#   wget -qO- https://raw.githubusercontent.com/azroukarim/PowerCAM/main/uninstall.sh | sh
#
# Options:
#   --purge           Also remove /etc/tuxbox/powercam configuration files
#   --keep-bouquet    Keep Sky DE iCAM bouquet and its bouquets.tv entry
#   --no-restart      Do not restart Enigma2 after uninstallation
#   --dry-run         Show what would be removed without deleting anything
#   -h, --help        Show this help

set -u

ROOT="${POWERCAM_ROOT:-}"
case "$ROOT" in
	*/) ROOT="${ROOT%/}" ;;
esac

PLUGIN_DIR="$ROOT/usr/lib/enigma2/python/Plugins/Extensions/PowerCAM"
CFG_DIR="$ROOT/etc/tuxbox/powercam"
BOUQUET="$ROOT/etc/enigma2/userbouquet.SkyDE_ICAM.tv"
BOUQUETS_TV="$ROOT/etc/enigma2/bouquets.tv"

PURGE=0
KEEP_BOUQUET=0
NO_RESTART=0
DRY_RUN=0

say() { echo "[PowerCAM] $*"; }
die() { echo "[PowerCAM] ERROR: $*" >&2; exit 1; }

usage() {
	cat <<'EOF'
PowerCAM Universal Uninstaller for Enigma2

Usage:
  sh uninstall.sh [options]

Options:
  --purge           Also remove /etc/tuxbox/powercam configuration files
  --keep-bouquet    Keep Sky DE iCAM bouquet and its bouquets.tv entry
  --no-restart      Do not restart Enigma2 after uninstallation
  --dry-run         Show what would be removed without deleting anything
  -h, --help        Show this help

Default behavior:
  - Stops PowerCAM
  - Removes the PowerCAM plugin from the Enigma2 plugin menu
  - Removes the PowerCAM emulator binary and its hash/version files
  - Removes the PowerCAM init/cam scripts
  - Removes the Sky DE iCAM bouquet and its bouquets.tv entry
  - Preserves /etc/tuxbox/powercam configuration (oscam.*, etc.)
  - Keeps shared libcrypto libraries in /usr/lib (used by other packages)
EOF
}

while [ $# -gt 0 ]; do
	case "$1" in
		--purge)
			PURGE=1
			shift
			;;
		--keep-bouquet)
			KEEP_BOUQUET=1
			shift
			;;
		--no-restart)
			NO_RESTART=1
			shift
			;;
		--dry-run)
			DRY_RUN=1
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

remove_path() {
	_path="$1"
	if [ -e "$_path" ] || [ -L "$_path" ]; then
		if [ "$DRY_RUN" = "1" ]; then
			say "[dry-run] Would remove: $_path"
		else
			rm -rf "$_path" || die "failed to remove: $_path"
			say "Removed: $_path"
		fi
	fi
}

remove_file() {
	_path="$1"
	if [ -e "$_path" ] || [ -L "$_path" ]; then
		if [ "$DRY_RUN" = "1" ]; then
			say "[dry-run] Would remove: $_path"
		else
			rm -f "$_path" || die "failed to remove: $_path"
			say "Removed: $_path"
		fi
	fi
}

say "Uninstalling PowerCAM..."

# 1. Stop PowerCAM only (do not use softcam.PowerCAM stop: it also kills oscam)
if [ "$DRY_RUN" = "1" ]; then
	say "[dry-run] Would stop PowerCAM process (if running)"
else
	if command -v killall >/dev/null 2>&1; then
		killall powercam >/dev/null 2>&1 || true
	fi
fi

# 2. Remove the plugin from the Enigma2 plugin menu
remove_path "$PLUGIN_DIR"

# 3. Remove the emulator binary and its hash/version files
remove_file "$CFG_DIR/powercam"
remove_file "$CFG_DIR/powercam_hash"
remove_file "$CFG_DIR/powercam_ver.conf"

# 4. Remove PowerCAM init/cam scripts
remove_file "$ROOT/etc/init.d/softcam.PowerCAM"
remove_file "$ROOT/usr/camscript/Ncam_PowerCAM.sh"
remove_file "$ROOT/usr/script/PowerCAM_cam.sh"

# 5. Remove Sky DE iCAM bouquet and its registration (unless --keep-bouquet)
if [ "$KEEP_BOUQUET" = "0" ]; then
	remove_file "$BOUQUET"
	if [ -f "$BOUQUETS_TV" ] && grep -q 'userbouquet\.SkyDE_ICAM\.tv' "$BOUQUETS_TV" 2>/dev/null; then
		if [ "$DRY_RUN" = "1" ]; then
			say "[dry-run] Would remove SkyDE_ICAM entry from: $BOUQUETS_TV"
		else
			_tmp="$BOUQUETS_TV.tmp.$$"
			grep -v 'userbouquet\.SkyDE_ICAM\.tv' "$BOUQUETS_TV" > "$_tmp" || true
			if [ -f "$_tmp" ]; then
				if cat "$_tmp" > "$BOUQUETS_TV" 2>/dev/null; then
					rm -f "$_tmp"
					say "Removed Sky DE iCAM entry from: $BOUQUETS_TV"
				else
					rm -f "$_tmp"
					die "failed to update: $BOUQUETS_TV"
				fi
			fi
		fi
	fi
fi

# 6. Configuration directory: preserved by default, removed with --purge
if [ "$PURGE" = "1" ]; then
	remove_path "$CFG_DIR"
	remove_file "$ROOT/tmp/expire_date.txt"
else
	if [ -d "$CFG_DIR" ]; then
		say "Preserved configuration directory: $CFG_DIR (use --purge to remove it)"
	fi
fi

say "Shared libcrypto libraries in /usr/lib are kept (may be used by other packages)."

if [ "$DRY_RUN" != "1" ]; then
	sync
	say "PowerCAM uninstalled."
else
	say "Dry run complete: nothing was changed."
fi

# 7. Restart Enigma2 so the plugin disappears from the plugin menu
if [ "$DRY_RUN" = "0" ] && [ "$NO_RESTART" = "0" ] && [ -z "$ROOT" ]; then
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
elif [ "$NO_RESTART" = "1" ] || [ -n "$ROOT" ]; then
	if [ "$DRY_RUN" != "1" ]; then
		say "Enigma2 restart skipped."
	fi
fi

exit 0

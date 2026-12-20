#!/bin/sh
# Restore an archive created by export_config.sh in two steps:
#   --stage <archive>  validate and extract it to /tmp/AdGuardHome_import
#   --apply            install the staged files (with timestamped backups)
#   --cancel           discard the staged files
PATH="/usr/sbin:/usr/bin:/sbin:/bin"
STAGE_DIR="/tmp/AdGuardHome_import"

configpath=$(uci -q get AdGuardHome.AdGuardHome.configpath)
[ -n "$configpath" ] || configpath="/etc/AdGuardHome.yaml"

core_ok() {
	local binpath workdir
	binpath=$(uci -q get AdGuardHome.AdGuardHome.binpath)
	workdir=$(uci -q get AdGuardHome.AdGuardHome.workdir)
	[ -n "$workdir" ] || workdir="/usr/bin/AdGuardHome"
	[ -n "$binpath" ] && [ -x "$binpath" ] && "$binpath" --version >/dev/null 2>&1
}

case "$1" in
--stage)
	ARCHIVE="$2"
	[ -f "$ARCHIVE" ] || { echo "Archive not found: $ARCHIVE"; exit 1; }
	rm -rf "$STAGE_DIR"
	STAGE=$(mktemp -d "${STAGE_DIR}.XXXXXX") || exit 1
	trap 'rm -rf "$STAGE"' EXIT

	archive_size=$(wc -c < "$ARCHIVE")
	[ "$archive_size" -le 20971520 ] || { echo "Archive too large: $archive_size bytes"; exit 1; }

	listing=$(tar -tzf "$ARCHIVE" 2>/dev/null) || { echo "Not a valid tar.gz archive"; exit 1; }
	for entry in $listing; do
		case "$entry" in
			.|./) ;;
			./uci-AdGuardHome|./AdGuardHome.yaml|./manifest.txt|./upstream_dns.conf|./domain_list.txt) ;;
			*) echo "Refusing archive entry: $entry"; exit 1 ;;
		esac
	done
	if ! tar -tvzf "$ARCHIVE" 2>/dev/null | awk '
		{ total += $3; if ($3 > 5242880 || total > 15728640) bad = 1 }
		END { exit bad ? 1 : 0 }'; then
		echo "Archive members exceed the size limit"
		exit 1
	fi
	tar -xzf "$ARCHIVE" -C "$STAGE" || { echo "Extraction failed"; exit 1; }
	for f in uci-AdGuardHome AdGuardHome.yaml manifest.txt upstream_dns.conf domain_list.txt; do
		[ -h "$STAGE/$f" ] && { echo "Refusing symlink archive member: $f"; exit 1; }
	done

	if [ -f "$STAGE/AdGuardHome.yaml" ]; then
		binpath=$(uci -q get AdGuardHome.AdGuardHome.binpath)
		workdir=$(uci -q get AdGuardHome.AdGuardHome.workdir)
		[ -n "$workdir" ] || workdir="/usr/bin/AdGuardHome"
		if ! core_ok; then
			echo "No usable core, cannot validate the imported configuration"
			exit 1
		fi
		if ! "$binpath" --check-config -c "$STAGE/AdGuardHome.yaml" -w "$workdir" >/dev/null 2>&1; then
			echo "The imported AdGuardHome.yaml failed validation"
			exit 1
		fi
	fi

	# Legacy archives (no manifest, or legacy UCI keys) are migrated to the
	# current format in the staging area before anything is installed.
	LEGACY=0
	[ -f "$STAGE/manifest.txt" ] || LEGACY=1
	if [ -f "$STAGE/uci-AdGuardHome" ] && grep -qE 'option (enabled|redirect|sub_port|upstream_|downloadlinks)' "$STAGE/uci-AdGuardHome"; then
		LEGACY=1
	fi
	if [ -f "$STAGE/uci-AdGuardHome" ]; then
		MIGDIR="$STAGE/migdir"
		mkdir -p "$MIGDIR"
		cp "$STAGE/uci-AdGuardHome" "$MIGDIR/AdGuardHome"
		/usr/share/AdGuardHome/migrate_config.sh "$MIGDIR/AdGuardHome" >/dev/null 2>&1
		cp "$MIGDIR/AdGuardHome" "$STAGE/uci-AdGuardHome"
		rm -rf "$MIGDIR"
	fi

	{
		echo "Archive: $ARCHIVE"
		if [ "$LEGACY" = "1" ]; then
			echo "Format: legacy (will be migrated on import)"
		else
			echo "Format: 2"
		fi
		echo "Members:"
		for f in manifest.txt uci-AdGuardHome AdGuardHome.yaml upstream_dns.conf domain_list.txt; do
			[ -f "$STAGE/$f" ] && echo "  $f ($(wc -c < "$STAGE/$f") bytes)"
		done
		if [ -f "$STAGE/upstream_dns.conf" ] || [ -f "$STAGE/domain_list.txt" ]; then
			echo "Note: generated upstream takeover files will be discarded"
		fi
		if [ -f "$STAGE/AdGuardHome.yaml" ]; then
			echo "Schema version: $(awk -F': *' '/^schema_version:/ {print $2; exit}' "$STAGE/AdGuardHome.yaml")"
			echo "HTTP address: $(awk '
				/^http:[[:space:]]*$/ { f=1; next }
				f && /^[^[:space:]]/ { exit }
				f && /address:/ { sub(/^[^:]*:[[:space:]]*/, ""); print; exit }
			' "$STAGE/AdGuardHome.yaml")"
		fi
		echo "Validation: OK"
	} > "$STAGE/preview.txt"

	mv "$STAGE" "$STAGE_DIR" || exit 1
	echo "Archive staged. Confirm the import to install it."
	;;
--apply)
	[ -f "$STAGE_DIR/preview.txt" ] || { echo "Nothing staged"; exit 1; }
	core_ok || { echo "No usable core, cannot import"; exit 1; }

	ts=$(date +%Y%m%d-%H%M%S)
	[ -f /etc/config/AdGuardHome ] && cp -p /etc/config/AdGuardHome "/etc/config/AdGuardHome.import-backup-$ts"
	[ -f "$configpath" ] && cp -p "$configpath" "$configpath.import-backup-$ts"

	if [ -f "$STAGE_DIR/uci-AdGuardHome" ]; then
		cp "$STAGE_DIR/uci-AdGuardHome" /etc/config/AdGuardHome || { echo "Failed to install the UCI configuration"; exit 1; }
		configpath=$(uci -q get AdGuardHome.AdGuardHome.configpath)
		[ -n "$configpath" ] || configpath="/etc/AdGuardHome.yaml"
	fi

	if [ -f "$STAGE_DIR/AdGuardHome.yaml" ]; then
		binpath=$(uci -q get AdGuardHome.AdGuardHome.binpath)
		workdir=$(uci -q get AdGuardHome.AdGuardHome.workdir)
		[ -n "$workdir" ] || workdir="/usr/bin/AdGuardHome"
		if ! "$binpath" --check-config -c "$STAGE_DIR/AdGuardHome.yaml" -w "$workdir" >/dev/null 2>&1; then
			echo "The imported AdGuardHome.yaml failed validation, nothing was changed"
			[ -f "/etc/config/AdGuardHome.import-backup-$ts" ] && mv "/etc/config/AdGuardHome.import-backup-$ts" /etc/config/AdGuardHome
			exit 1
		fi
		mkdir -p "${configpath%/*}"
		cp "$STAGE_DIR/AdGuardHome.yaml" "$configpath" || { echo "Failed to install AdGuardHome.yaml"; exit 1; }
	fi

	# Generated upstream takeover files from legacy archives are not
	# installed anymore; the YAML from the archive is the single source.
	if [ -f "$STAGE_DIR/upstream_dns.conf" ] || [ -f "$STAGE_DIR/domain_list.txt" ]; then
		echo "Discarded legacy generated upstream files."
	fi

	rm -rf "$STAGE_DIR"
	/etc/init.d/AdGuardHome reload >/dev/null 2>&1 &
	echo "Configuration imported. Previous files were kept as *.import-backup-$ts."
	;;
--cancel)
	rm -rf "$STAGE_DIR"
	echo "Staged import discarded."
	;;
*)
	echo "Usage: $0 --stage <archive> | --apply | --cancel"
	exit 1
	;;
esac

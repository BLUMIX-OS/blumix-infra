#!/bin/sh
set -eu

# Runtime entrypoint for the blumix-snes image. It builds/runs/cleans a
# devkitblumix project mounted or copied into the container.
#
# Configuration (environment or arguments after the image name):
#   DIRECTORY  Project directory inside the container (default: .). It must
#              contain a Makefile following the devkitblumix example.
#   RULES      Required comma-separated ordered list of build, run, and clean,
#              e.g. RULES=build, RULES=build,run, or RULES=run,clean.
#   HEADLESS   Defaults to 1 (MesenCE headless test runner, no window). Set to
#              0 to run the MesenCE window using DISPLAY and the X11 socket.

DIRECTORY="${DIRECTORY:-.}"
RULES="${RULES:-}"
HEADLESS="${HEADLESS:-1}"
MAKE="${MAKE:-make}"
BLUMIX_HOME="${BLUMIX_HOME:-/blumix-snes}"
MESEN="${MESEN:-$BLUMIX_HOME/mesence/Mesen}"

# Allow "docker run IMAGE DIRECTORY=. RULES=build,run" as well as env vars.
while [ "$#" -gt 0 ]; do
	case "$1" in
		DIRECTORY=*)
			DIRECTORY="${1#DIRECTORY=}"
			shift
			;;
		RULES=*)
			RULES="${1#RULES=}"
			shift
			;;
		HEADLESS=*)
			HEADLESS="${1#HEADLESS=}"
			shift
			;;
		*)
			break
			;;
	esac
done

# Keep the legacy MAKE_RUN_COMMAND override used by older image versions.
if [ "${MAKE_RUN_COMMAND+x}" = x ]; then
	if [ -n "${DIRECTORY:-}" ]; then
		cd "$DIRECTORY"
	fi
	if [ -n "$MAKE_RUN_COMMAND" ]; then
		exec sh -c "$MAKE_RUN_COMMAND"
	fi
	exec sh
fi

# An explicit command replaces the rule pipeline, e.g. `docker run IMAGE sh`.
if [ "$#" -gt 0 ]; then
	if [ -n "$DIRECTORY" ]; then
		cd "$DIRECTORY"
	fi
	exec "$@"
fi

if [ ! -d "$DIRECTORY" ]; then
	echo "DIRECTORY does not exist or is not a directory: $DIRECTORY" >&2
	exit 1
fi
if [ -z "$RULES" ]; then
	echo "RULES must be set to a comma-separated list of build, run, clean" >&2
	exit 1
fi
case "$HEADLESS" in
	0|1) ;;
	*)
		echo "HEADLESS must be 0 (windowed) or 1 (headless)" >&2
		exit 1
		;;
esac

cd "$DIRECTORY"
if [ ! -f Makefile ]; then
	echo "No Makefile found in project directory: $PWD" >&2
	exit 1
fi

validate_rules() {
	old_ifs="$IFS"
	IFS=','
	for raw_rule in $RULES; do
		rule="$(printf '%s' "$raw_rule" | tr -d '[:space:]')"
		if [ -z "$rule" ]; then
			echo "Empty rule in RULES=$RULES" >&2
			IFS="$old_ifs"
			exit 1
		fi
		case "$rule" in
			build|run|clean) ;;
			*)
				echo "Unknown rule '$rule'; expected build, run, or clean" >&2
				IFS="$old_ifs"
				exit 1
				;;
		esac
	done
	IFS="$old_ifs"
}

run_rom() {
	rom="$(find "$PWD" -maxdepth 1 -type f -name '*.sfc' -printf '%T@ %p\n' 2>/dev/null \
		| sort -nr | head -n 1 | cut -d' ' -f2-)"
	if [ -z "$rom" ]; then
		echo "No .sfc ROM found in $PWD; add build to RULES or build it first" >&2
		exit 1
	fi
	if [ ! -x "$MESEN" ]; then
		echo "MesenCE not found at $MESEN; run 'make setup' or set MESEN" >&2
		exit 1
	fi

	if [ "$HEADLESS" = "0" ]; then
		if [ -z "${DISPLAY:-}" ]; then
			echo "HEADLESS=0 requires DISPLAY and the X11 socket (mount /tmp/.X11-unix and pass -e DISPLAY)" >&2
			exit 1
		fi
		case "$DISPLAY" in
			:*)
				display_num="${DISPLAY#:}"
				display_num="${display_num%%.*}"
				if [ ! -S "/tmp/.X11-unix/X${display_num}" ]; then
					echo "X11 socket /tmp/.X11-unix/X${display_num} not found; mount /tmp/.X11-unix into the container" >&2
					exit 1
				fi
				;;
		esac
		# Without /dev/dri (not passed to the container by default), Mesa cannot
		# use the host GPU. Fall back to software rendering so the window opens.
		if [ ! -d /dev/dri ] && [ "${LIBGL_ALWAYS_SOFTWARE+x}" != x ]; then
			export LIBGL_ALWAYS_SOFTWARE=1
		fi
		"$MESEN" "$rom"
	else
		timeout_secs="${MESENCE_TEST_TIMEOUT:-30}"
		headless_lua="$BLUMIX_HOME/scripts/headless.lua"
		if [ ! -f "$headless_lua" ]; then
			echo "Headless script not found: $headless_lua" >&2
			exit 1
		fi
		"$MESEN" --testRunner --enableStdout \
			--timeout="$timeout_secs" "$headless_lua" "$rom"
	fi
}

validate_rules

old_ifs="$IFS"
IFS=','
for raw_rule in $RULES; do
	rule="$(printf '%s' "$raw_rule" | tr -d '[:space:]')"
	case "$rule" in
		build)
			"$MAKE" all
			;;
		run)
			run_rom
			;;
		clean)
			"$MAKE" clean
			;;
	esac
done
IFS="$old_ifs"

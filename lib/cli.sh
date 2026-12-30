#!/usr/bin/env bash

# Display usage for bin/package.sh
#
# Outputs:
# - Usage text to stdout
#
# Returns:
# - 0 always
usage_package() {
	cat <<EOF
Usage: package.sh [OPTION]

Validate the addon and build dist/Grovekeeper-<version>.zip and dist/Grovekeeper.zip.

Options:
  -h, --help      Show this help
  -v, --version   Show version information
  --health-check  Validate the addon without building
EOF

	return 0
}

# Display usage for bin/install.sh
#
# Outputs:
# - Usage text to stdout
#
# Returns:
# - 0 always
usage_install() {
	cat <<EOF
Usage: install.sh [OPTION]

Copy the addon into <WOW_DIR>/_forever_/Interface/AddOns/Grovekeeper.
Set WOW_DIR in the environment or in .env.local.

Options:
  -h, --help      Show this help
  -v, --version   Show version information
  --health-check  Validate the addon without installing
EOF

	return 0
}

# Display usage for bin/release.sh
#
# Outputs:
# - Usage text to stdout
#
# Returns:
# - 0 always
usage_release() {
	cat <<EOF
Usage: release.sh [OPTION]

Release the version in VERSION: set the TOC version, run make ci, then commit, tag, and push to ${RELEASE_REMOTE}.
Requires main with no changes outside VERSION and the TOC.

Options:
  -h, --help      Show this help
  -v, --version   Show version information
  --health-check  Validate the addon without releasing
EOF

	return 0
}

# Parse options and handle the help, version, and health-check modes
#
# Inputs:
# - $1 repository root
# - $2 usage function name
# - remaining arguments are command line options
#
# Side Effects:
# - Writes to stderr on a bad option
#
# Returns:
# - 0 on success
# - 1 on a bad option or failed check
run_cli() {
	local root_dir="${1}"
	local usage_fn="${2}"
	shift 2

	if (($# > 1)); then
		echo "run_cli:: expected at most one option, use --help for usage" >&2
		return 1
	fi

	case "${1}" in
		-h | --help)
			"${usage_fn}"
			;;
		-v | --version)
			print_version "${root_dir}" || return 1
			;;
		--health-check)
			health_check "${root_dir}" || return 1
			;;
		*)
			echo "run_cli:: unknown option '${1}', use --help for usage" >&2
			return 1
			;;
	esac

	return 0
}

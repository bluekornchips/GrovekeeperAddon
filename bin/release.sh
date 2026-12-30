#!/usr/bin/env bash

# shellcheck source=lib/loader.sh
source "$(dirname "${BASH_SOURCE[0]}")/../lib/loader.sh"

main() {
	local root_dir
	root_dir="$(find_root_dir)" || return 1
	load_libs "${root_dir}" || return 1
	if (($# > 0)); then
		run_cli "${root_dir}" usage_release "$@"
		return $?
	fi

	release_addon "${root_dir}" || return 1

	return 0
}

if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
	set -euo pipefail
	main "$@"
	exit $?
fi

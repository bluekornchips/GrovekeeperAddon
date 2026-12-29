#!/usr/bin/env bash

# Select the Bats files affected by a list of changed files
#
# Inputs:
# - $1 newline-separated changed paths
#
# Outputs:
# - Affected test files to stdout, one per line
#
# Returns:
# - 0 always
select_tests() {
	local changed="${1}"

	local file
	while IFS= read -r file; do
		case "${file}" in
			"") ;;
			tests/*-tests.sh)
				[[ -f "${file}" ]] && printf '%s\n' "${file}"
				;;
			bin/*.sh | ci/*.sh)
				[[ -f "tests/${file%.sh}-tests.sh" ]] && printf '%s\n' "tests/${file%.sh}-tests.sh"
				;;
			*)
				# Library, addon, and config changes reach every suite.
				find tests -name '*-tests.sh' -type f
				;;
		esac
	done <<<"${changed}" | LC_ALL=C sort -u

	return 0
}

main() {
	if ! command -v bats >/dev/null 2>&1; then
		echo "main:: bats is not installed" >&2
		return 1
	fi

	local base_ref="origin/${GITHUB_BASE_REF:-main}"

	local changed
	changed="$(git diff --name-only "${base_ref}...HEAD")" || return 1

	local tests=()

	local test_file
	while IFS= read -r test_file; do
		tests+=("${test_file}")
	done < <(select_tests "${changed}")

	if ((${#tests[@]} == 0)); then
		echo "main:: no affected tests"
		return 0
	fi

	bats --timing --verbose-run "${tests[@]}" || return 1

	return 0
}

if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
	set -euo pipefail
	main "$@"
	exit $?
fi

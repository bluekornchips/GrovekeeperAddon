#!/usr/bin/env bash

# Copy the repository into a scratch fixture for one test and load its libraries
#
# Side Effects:
# - Sets FIXTURE and MOCK_BIN, sources the fixture libraries, and stubs luacheck
#
# Returns:
# - 0 on success
# - 1 when the fixture cannot be built
setup() {
	local repo_root
	repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)" || return 1
	FIXTURE="${BATS_TEST_TMPDIR}/repo"
	MOCK_BIN="${BATS_TEST_TMPDIR}/mock-bin"
	mkdir -p "${FIXTURE}" "${MOCK_BIN}" || return 1
	(cd "${repo_root}" && cp -R Grovekeeper bin ci lib VERSION .pkgmeta .luacheckrc "${FIXTURE}/") || return 1

	mock_command luacheck 0
	PATH="${MOCK_BIN}:${PATH}"
	unset WOW_DIR ENV_FILE

	source "${FIXTURE}/lib/loader.sh" || return 1
	load_libs "${FIXTURE}" || return 1

	return 0
}

# Install a stub command in MOCK_BIN
#
# Inputs:
# - $1 command name
# - $2 exit status
#
# Side Effects:
# - Writes an executable stub
#
# Returns:
# - 0 on success
mock_command() {
	printf '#!/bin/sh\nexit %s\n' "${2}" >"${MOCK_BIN}/${1}"
	chmod +x "${MOCK_BIN}/${1}"

	return 0
}

# Fail unless output contains the given text
#
# Inputs:
# - $1 expected text
#
# Side Effects:
# - Writes the mismatch to stderr
#
# Returns:
# - 0 on a match
# - 1 otherwise
assert_output() {
	[[ "${output}" == *"${1}"* ]] && return 0
	echo "assert_output:: '${1}' not in: ${output}" >&2

	return 1
}

# Run a command with only MOCK_BIN on PATH
#
# Inputs:
# - command and its arguments
#
# Returns:
# - 0 when the command succeeds
# - 1 when the command fails
with_mock_path() {
	PATH="${MOCK_BIN}"
	"$@" || return 1

	return 0
}

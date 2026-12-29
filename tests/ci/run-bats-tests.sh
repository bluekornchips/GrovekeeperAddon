#!/usr/bin/env bats

# shellcheck source=tests/test-helper.sh
source "${BATS_TEST_DIRNAME}/../test-helper.sh"

# Create a fake tests tree and source the runner
#
# Side Effects:
# - Changes into FIXTURE and sources ci/run-bats.sh
#
# Returns:
# - 0 on success
# - 1 when FIXTURE is missing
prepare_tree() {
	cd "${FIXTURE}" || return 1
	mkdir -p tests/bin tests/lib
	touch tests/bin/package-tests.sh tests/lib/cli-tests.sh
	source ci/run-bats.sh

	return 0
}

@test "select_tests:: maps a script to its suite" {
	prepare_tree

	run select_tests "bin/package.sh"
	[[ "${output}" == "tests/bin/package-tests.sh" ]]
}

@test "select_tests:: runs everything after a library change" {
	prepare_tree

	run select_tests "lib/cli.sh"
	((${#lines[@]} == 2))
}

@test "select_tests:: skips deleted suites" {
	prepare_tree

	run select_tests "tests/lib/gone-tests.sh"
	((status == 0))
	[[ -z "${output}" ]]
}

@test "main:: runs the selected suites" {
	prepare_tree
	printf '#!/bin/sh\necho bin/package.sh\n' >"${MOCK_BIN}/git"
	printf '#!/bin/sh\necho "$@"\n' >"${MOCK_BIN}/bats"
	chmod +x "${MOCK_BIN}/git" "${MOCK_BIN}/bats"

	run main
	((status == 0))
	[[ "${output}" == "--timing --verbose-run tests/bin/package-tests.sh" ]]
}

@test "main:: succeeds with no changes" {
	prepare_tree
	mock_command git 0

	run main
	((status == 0))
	assert_output "no affected tests"
}

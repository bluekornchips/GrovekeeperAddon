#!/usr/bin/env bats

# shellcheck source=tests/test-helper.sh
source "${BATS_TEST_DIRNAME}/../test-helper.sh"

@test "main:: installs from .env.local" {
	mkdir -p "${BATS_TEST_TMPDIR}/wow/_forever_"
	echo "WOW_DIR=${BATS_TEST_TMPDIR}/wow" >"${FIXTURE}/.env.local"

	run "${FIXTURE}/bin/install.sh"
	((status == 0))
	[[ -f "${BATS_TEST_TMPDIR}/wow/_forever_/Interface/AddOns/Grovekeeper/Grovekeeper.toc" ]]
}

@test "main:: fails without WOW_DIR" {
	run "${FIXTURE}/bin/install.sh"
	((status == 1))
	assert_output "set WOW_DIR"
}

@test "main:: --help prints usage" {
	run "${FIXTURE}/bin/install.sh" --help
	((status == 0))
	assert_output "Usage: install.sh"
}

@test "main:: --version prints the version" {
	run "${FIXTURE}/bin/install.sh" --version
	((status == 0))
	assert_output "version: "
}

@test "main:: --health-check needs no WOW_DIR" {
	run "${FIXTURE}/bin/install.sh" --health-check
	((status == 0))
	assert_output "health_check:: passed"
}

#!/usr/bin/env bats

# shellcheck source=tests/test-helper.sh
source "${BATS_TEST_DIRNAME}/../test-helper.sh"

@test "main:: builds the archives" {
	run "${FIXTURE}/bin/package.sh"
	((status == 0))
	[[ -f "${FIXTURE}/dist/Grovekeeper.zip" ]]
}

@test "main:: --help prints usage" {
	run "${FIXTURE}/bin/package.sh" --help
	((status == 0))
	assert_output "Usage: package.sh"
	[[ ! -d "${FIXTURE}/dist" ]]
}

@test "main:: --health-check builds nothing" {
	run "${FIXTURE}/bin/package.sh" --health-check
	((status == 0))
	assert_output "health_check:: passed"
	[[ ! -d "${FIXTURE}/dist" ]]
}

@test "main:: refuses to package an invalid addon" {
	echo 'UnitName("player")' >>"${FIXTURE}/Grovekeeper/UI.lua"

	run "${FIXTURE}/bin/package.sh"
	((status == 1))
	[[ ! -d "${FIXTURE}/dist" ]]
}

@test "main:: rejects an unknown option" {
	run "${FIXTURE}/bin/package.sh" --nope
	((status == 1))
}

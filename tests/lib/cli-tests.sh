#!/usr/bin/env bats

# shellcheck source=tests/test-helper.sh
source "${BATS_TEST_DIRNAME}/../test-helper.sh"

@test "usage_package:: names the script" {
	run usage_package
	((status == 0))
	assert_output "Usage: package.sh"
}

@test "usage_install:: names WOW_DIR" {
	run usage_install
	((status == 0))
	assert_output "WOW_DIR"
}

@test "run_cli:: handles help" {
	run run_cli "${FIXTURE}" usage_package -h
	((status == 0))
	assert_output "Usage: package.sh"
}

@test "run_cli:: prints the version" {
	run run_cli "${FIXTURE}" usage_package --version
	((status == 0))
	assert_output "version: "
}

@test "run_cli:: returns a failed health check" {
	rm "${FIXTURE}/.pkgmeta"

	run run_cli "${FIXTURE}" usage_package --health-check
	((status == 1))
	assert_output "health_check:: failed"
}

@test "run_cli:: rejects an unknown option" {
	run run_cli "${FIXTURE}" usage_package --nope
	((status == 1))
	assert_output "run_cli:: unknown option '--nope'"
}

@test "run_cli:: rejects extra options" {
	run run_cli "${FIXTURE}" usage_package -h -v
	((status == 1))
	assert_output "at most one option"
}

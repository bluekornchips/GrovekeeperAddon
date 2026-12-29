#!/usr/bin/env bats

# shellcheck source=tests/test-helper.sh
source "${BATS_TEST_DIRNAME}/../test-helper.sh"

@test "get_version:: strips line endings" {
	printf '1.2.3\r\n' >"${FIXTURE}/VERSION"

	run get_version "${FIXTURE}"
	((status == 0))
	[[ "${output}" == "1.2.3" ]]
}

@test "get_version:: fails when VERSION is missing" {
	rm "${FIXTURE}/VERSION"

	run get_version "${FIXTURE}"
	((status == 1))
	assert_output "get_version:: missing"
}

@test "get_version:: rejects a malformed version" {
	echo '../x' >"${FIXTURE}/VERSION"

	run get_version "${FIXTURE}"
	((status == 1))
	assert_output "get_version:: invalid version"
}

@test "get_commit:: prints the checkout commit" {
	local repo_root
	repo_root="$(cd "${BATS_TEST_DIRNAME}/../.." && pwd)"

	run get_commit "${repo_root}"
	((status == 0))
	[[ "${output}" =~ ^[0-9a-f]+$ ]]
}

@test "get_commit:: fails outside a checkout" {
	run get_commit "${FIXTURE}"
	((status == 1))
}

@test "print_version:: falls back to an unknown commit" {
	echo '2.0.0' >"${FIXTURE}/VERSION"

	run print_version "${FIXTURE}"
	((status == 0))
	[[ "${lines[0]}" == "version: 2.0.0" ]]
	[[ "${lines[1]}" == "commit: unknown" ]]
}

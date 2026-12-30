#!/usr/bin/env bats

# shellcheck source=tests/test-helper.sh
source "${BATS_TEST_DIRNAME}/../test-helper.sh"

@test "get_version:: strips line endings" {
	printf '## Version: 1.2.3\r\n' >"${FIXTURE}/Grovekeeper/Grovekeeper.toc"

	run get_version "${FIXTURE}"
	((status == 0))
	[[ "${output}" == "1.2.3" ]]
}

@test "get_version:: fails when the TOC is missing" {
	rm "${FIXTURE}/Grovekeeper/Grovekeeper.toc"

	run get_version "${FIXTURE}"
	((status == 1))
	assert_output "get_version:: missing"
}

@test "get_version:: rejects a malformed version" {
	echo '## Version: ../x' >"${FIXTURE}/Grovekeeper/Grovekeeper.toc"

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
	echo '## Version: 2.0.0' >"${FIXTURE}/Grovekeeper/Grovekeeper.toc"

	run print_version "${FIXTURE}"
	((status == 0))
	[[ "${lines[0]}" == "version: 2.0.0" ]]
	[[ "${lines[1]}" == "commit: unknown" ]]
}

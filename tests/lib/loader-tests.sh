#!/usr/bin/env bats

# shellcheck source=tests/test-helper.sh
source "${BATS_TEST_DIRNAME}/../test-helper.sh"

@test "source_required:: loads an existing module" {
	echo 'LOADED=1' >"${FIXTURE}/mod.sh"

	run source_required "${FIXTURE}/mod.sh"
	((status == 0))
}

@test "source_required:: fails on a missing module" {
	run source_required "${FIXTURE}/missing.sh"
	((status == 1))
	assert_output "source_required:: missing module"
}

@test "source_required:: fails when the module fails" {
	echo 'return 1' >"${FIXTURE}/bad.sh"

	run source_required "${FIXTURE}/bad.sh"
	((status == 1))
	assert_output "source_required:: failed to source"
}

@test "find_root_dir:: prints the fixture root" {
	run find_root_dir
	((status == 0))
	[[ "${output}" == "${FIXTURE}" ]]
}

@test "find_root_dir:: fails without the addon TOC" {
	rm "${FIXTURE}/Grovekeeper/Grovekeeper.toc"

	run find_root_dir
	((status == 1))
	assert_output "find_root_dir:: missing"
}

@test "load_libs:: manifest matches the modules on disk" {
	local listed
	listed="$(printf '%s\n' loader.sh "${GROVEKEEPER_LIB_MANIFEST[@]}" | sort)"

	run bash -c 'cd "$1" && printf "%s\n" *.sh | sort' _ "${FIXTURE}/lib"
	[[ "${output}" == "${listed}" ]]
}

@test "load_libs:: fails when a module is missing" {
	rm "${FIXTURE}/lib/cli.sh"

	run load_libs "${FIXTURE}"
	((status == 1))
}

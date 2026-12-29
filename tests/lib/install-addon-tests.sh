#!/usr/bin/env bats

# shellcheck source=tests/test-helper.sh
source "${BATS_TEST_DIRNAME}/../test-helper.sh"

@test "load_install_config:: prefers the environment" {
	echo 'WOW_DIR=/from/file' >"${FIXTURE}/.env.local"
	WOW_DIR="/from/env//"

	load_install_config "${FIXTURE}/.env.local"
	[[ "${WOW_DIR}" == "/from/env" ]]
}

@test "load_install_config:: reads a quoted value from the env file" {
	printf '# c\r\nWOW_DIR = "/games/World of Warcraft/" ' >"${FIXTURE}/.env.local"

	load_install_config "${FIXTURE}/.env.local"
	[[ "${WOW_DIR}" == "/games/World of Warcraft" ]]
}

@test "load_install_config:: fails when WOW_DIR is unset" {
	run load_install_config "${FIXTURE}/.env.local"
	((status == 1))
	assert_output "load_install_config:: set WOW_DIR"
}

@test "resolve_forever_root:: finds the _forever_ folder" {
	mkdir "${BATS_TEST_TMPDIR}/_forever_"

	run resolve_forever_root "${BATS_TEST_TMPDIR}"
	((status == 0))
	[[ "${output}" == "${BATS_TEST_TMPDIR}/_forever_" ]]
}

@test "resolve_forever_root:: accepts a client root" {
	mkdir -p "${BATS_TEST_TMPDIR}/WTF/Account"

	run resolve_forever_root "${BATS_TEST_TMPDIR}"
	((status == 0))
	[[ "${output}" == "${BATS_TEST_TMPDIR}" ]]
}

@test "resolve_forever_root:: fails without a client" {
	run resolve_forever_root "${BATS_TEST_TMPDIR}"
	((status == 1))
	assert_output "resolve_forever_root:: missing"
}

@test "copy_addon:: copies every shipped file" {
	run copy_addon "${FIXTURE}" "${BATS_TEST_TMPDIR}"
	((status == 0))
	diff -r "${FIXTURE}/Grovekeeper" "${BATS_TEST_TMPDIR}/Interface/AddOns/Grovekeeper"
}

@test "copy_addon:: refuses a symlinked destination" {
	mkdir -p "${BATS_TEST_TMPDIR}/Interface/AddOns"
	ln -s "${MOCK_BIN}" "${BATS_TEST_TMPDIR}/Interface/AddOns/Grovekeeper"

	run copy_addon "${FIXTURE}" "${BATS_TEST_TMPDIR}"
	((status == 1))
	assert_output "is a symlink"
}

@test "copy_addon:: refuses a file destination" {
	mkdir -p "${BATS_TEST_TMPDIR}/Interface/AddOns"
	touch "${BATS_TEST_TMPDIR}/Interface/AddOns/Grovekeeper"

	run copy_addon "${FIXTURE}" "${BATS_TEST_TMPDIR}"
	((status == 1))
	assert_output "is not a directory"
}

@test "copy_addon:: copies nothing when a source file is missing" {
	rm "${FIXTURE}/Grovekeeper/UI.lua"

	run copy_addon "${FIXTURE}" "${BATS_TEST_TMPDIR}"
	((status == 1))
	assert_output "missing source file"
	[[ ! -e "${BATS_TEST_TMPDIR}/Interface" ]]
}

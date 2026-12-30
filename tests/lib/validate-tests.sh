#!/usr/bin/env bats

# shellcheck source=tests/test-helper.sh
source "${BATS_TEST_DIRNAME}/../test-helper.sh"

@test "list_addon_files:: lists the TOC, license, and loaded files" {
	printf '## Title: x\r\n# note\r\n\r\n  A.lua \r\n' >"${FIXTURE}/Grovekeeper/Grovekeeper.toc"

	run list_addon_files "${FIXTURE}"
	((status == 0))
	[[ "${lines[*]}" == "Grovekeeper.toc LICENSE A.lua" ]]
}

@test "validate_toc:: accepts the shipped TOC" {
	run validate_toc "${FIXTURE}"
	((status == 0))
}

@test "validate_toc:: rejects a missing header" {
	sed -i.bak '/^## Author:/d' "${FIXTURE}/Grovekeeper/Grovekeeper.toc"

	run validate_toc "${FIXTURE}"
	((status == 1))
	assert_output "missing required TOC header: Author"
}

@test "validate_toc:: rejects a non-Forever interface" {
	sed -i.bak 's/^## Interface:.*/## Interface: 11509, 16001/' "${FIXTURE}/Grovekeeper/Grovekeeper.toc"

	run validate_toc "${FIXTURE}"
	((status == 1))
	assert_output "Interface must be"
}

@test "validate_toc:: rejects a malformed version" {
	sed -i.bak 's/^## Version:.*/## Version: 9.9/' "${FIXTURE}/Grovekeeper/Grovekeeper.toc"

	run validate_toc "${FIXTURE}"
	((status == 1))
	assert_output "invalid version '9.9'"
}

@test "validate_toc:: rejects a missing loaded file" {
	rm "${FIXTURE}/Grovekeeper/Codec.lua"

	run validate_toc "${FIXTURE}"
	((status == 1))
	assert_output "missing or empty addon file: Codec.lua"
}

@test "validate_pkgmeta:: accepts the shipped .pkgmeta" {
	run validate_pkgmeta "${FIXTURE}"
	((status == 0))
}

@test "validate_pkgmeta:: rejects a wrong move-folders source" {
	sed -i.bak 's|Grovekeeper/Grovekeeper|Other/Grovekeeper|' "${FIXTURE}/.pkgmeta"

	run validate_pkgmeta "${FIXTURE}"
	((status == 1))
	assert_output "Grovekeeper/Grovekeeper: Grovekeeper"
}

@test "validate_pkgmeta:: rejects a missing ignore entry" {
	touch "${FIXTURE}/NOTES.md"

	run validate_pkgmeta "${FIXTURE}"
	((status == 1))
	assert_output "- NOTES.md"
}

@test "check_forbidden_apis:: accepts the shipped Lua" {
	run check_forbidden_apis "${FIXTURE}"
	((status == 0))
}

@test "check_forbidden_apis:: rejects identity, messaging, and dynamic code APIs" {
	local api
	for api in UnitName C_ChatInfo.SendChatMessage C_ChatInfo.SendAddonMessage loadstring RunScript; do
		echo "local x = ${api}()" >"${FIXTURE}/Grovekeeper/Bad.lua"

		run check_forbidden_apis "${FIXTURE}"
		((status == 1))
		assert_output "Bad.lua"
	done
}

@test "check_forbidden_apis:: ignores longer identifiers" {
	echo 'local MyUnitNameCache = 1' >"${FIXTURE}/Grovekeeper/Ok.lua"

	run check_forbidden_apis "${FIXTURE}"
	((status == 0))
}

@test "check_global_frame_names:: accepts anonymous frames" {
	run check_global_frame_names "${FIXTURE}"
	((status == 0))
}

@test "check_global_frame_names:: rejects named frames" {
	local call
	for call in 'CreateFrame("Frame", "Named")' 'CreateFrame("Frame", name, parent)' 'pcall(CreateFrame, "Button", "Named")'; do
		echo "local f = ${call}" >"${FIXTURE}/Grovekeeper/Bad.lua"

		run check_global_frame_names "${FIXTURE}"
		((status == 1))
		assert_output "check_global_frame_names::"
	done
}

@test "run_luacheck:: skips when luacheck is absent" {
	rm "${MOCK_BIN}/luacheck"
	run with_mock_path run_luacheck "${FIXTURE}"
	((status == 0))
}

@test "run_luacheck:: fails when luacheck reports issues" {
	mock_command luacheck 2

	run run_luacheck "${FIXTURE}"
	((status == 1))
}

@test "health_check:: passes on the shipped addon" {
	run health_check "${FIXTURE}"
	((status == 0))
	assert_output "health_check:: passed"
}

@test "health_check:: counts every failed check" {
	rm "${FIXTURE}/.pkgmeta"
	mock_command luacheck 1

	run health_check "${FIXTURE}"
	((status == 1))
	assert_output "failed with 2 error(s)"
}

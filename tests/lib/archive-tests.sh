#!/usr/bin/env bats

# shellcheck source=tests/test-helper.sh
source "${BATS_TEST_DIRNAME}/../test-helper.sh"

@test "cleanup_package_tmpdir:: removes and clears the directory" {
	PACKAGE_TMPDIR="${BATS_TEST_TMPDIR}/tmp"
	mkdir "${PACKAGE_TMPDIR}"

	cleanup_package_tmpdir
	[[ ! -d "${BATS_TEST_TMPDIR}/tmp" ]]
	[[ -z "${PACKAGE_TMPDIR}" ]]
}

@test "build_archive:: fails without an archiver" {
	run with_mock_path build_archive "${BATS_TEST_TMPDIR}/a.zip" "${FIXTURE}" .luacheckrc
	((status == 1))
	assert_output "build_archive:: missing zip or bsdtar"
}

@test "verify_archive:: accepts matching entries" {
	build_archive "${BATS_TEST_TMPDIR}/a.zip" "${FIXTURE}" .luacheckrc .pkgmeta

	run verify_archive "${BATS_TEST_TMPDIR}/a.zip" .pkgmeta .luacheckrc
	((status == 0))
}

@test "verify_archive:: rejects a missing entry" {
	build_archive "${BATS_TEST_TMPDIR}/a.zip" "${FIXTURE}" .luacheckrc

	run verify_archive "${BATS_TEST_TMPDIR}/a.zip" .luacheckrc Grovekeeper/Codec.lua
	((status == 1))
	assert_output "verify_archive:: unexpected contents"
}

@test "verify_archive:: fails without a listing tool" {
	run with_mock_path verify_archive "${BATS_TEST_TMPDIR}/a.zip" .luacheckrc
	((status == 1))
	assert_output "verify_archive:: missing unzip or bsdtar"
}

@test "package_addon:: publishes both archives and leaves no temp files" {
	sed -i.bak 's/^## Version:.*/## Version: 9.8.7/' "${FIXTURE}/Grovekeeper/Grovekeeper.toc"
	echo 'stray' >"${FIXTURE}/Grovekeeper/stray.txt"

	run package_addon "${FIXTURE}"
	((status == 0))
	cmp "${FIXTURE}/dist/Grovekeeper-9.8.7.zip" "${FIXTURE}/dist/Grovekeeper.zip"
	[[ "$(find "${FIXTURE}/dist" -mindepth 1 | wc -l)" -eq 2 ]]
	verify_archive "${FIXTURE}/dist/Grovekeeper.zip" Grovekeeper/Grovekeeper.toc Grovekeeper/LICENSE \
		Grovekeeper/Codec.lua Grovekeeper/Market.lua \
		Grovekeeper/Ledger.lua Grovekeeper/Professions.lua Grovekeeper/Trades.lua \
		Grovekeeper/Scanner.lua Grovekeeper/Shopping.lua Grovekeeper/UI.lua Grovekeeper/ShoppingUI.lua \
		Grovekeeper/Grovekeeper.lua
}

@test "package_addon:: cleans up when verification fails" {
	# Stub verification to fail
	#
	# Returns:
	# - 1 always
	verify_archive() { return 1; }

	run package_addon "${FIXTURE}"
	((status == 1))
	[[ -z "$(ls -A "${FIXTURE}/dist")" ]]
}

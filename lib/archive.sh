#!/usr/bin/env bash

PACKAGE_TMPDIR=""

# Remove the temporary directory created by package_addon
#
# Side Effects:
# - Deletes PACKAGE_TMPDIR and clears it
#
# Returns:
# - 0 always
cleanup_package_tmpdir() {
	if [[ -n "${PACKAGE_TMPDIR}" && -d "${PACKAGE_TMPDIR}" ]]; then
		rm -rf -- "${PACKAGE_TMPDIR}"
	fi

	PACKAGE_TMPDIR=""

	return 0
}

# Build a zip archive with zip or bsdtar
#
# Inputs:
# - $1 absolute archive path
# - $2 base directory
# - remaining arguments are paths relative to the base directory
#
# Side Effects:
# - Writes the archive; writes to stderr when no archiver exists
#
# Returns:
# - 0 when the archive is written
# - 1 on failure
build_archive() {
	local zip_path="${1}"
	local base_dir="${2}"
	shift 2

	if command -v zip >/dev/null 2>&1; then
		(cd "${base_dir}" && zip -q -X "${zip_path}" "$@") || return 1
	elif command -v bsdtar >/dev/null 2>&1; then
		bsdtar --format zip -cf "${zip_path}" -C "${base_dir}" "$@" || return 1
	else
		echo "build_archive:: missing zip or bsdtar archiver" >&2
		return 1
	fi

	return 0
}

# Check that an archive holds exactly the expected entries
#
# Inputs:
# - $1 archive path
# - remaining arguments are expected entry paths
#
# Side Effects:
# - Writes to stderr on a mismatch or when no listing tool exists
#
# Returns:
# - 0 when the entries match
# - 1 otherwise
verify_archive() {
	local zip_path="${1}"
	shift

	local actual
	if command -v unzip >/dev/null 2>&1; then
		actual="$(unzip -Z1 "${zip_path}")" || return 1
	elif command -v bsdtar >/dev/null 2>&1; then
		actual="$(bsdtar -tf "${zip_path}")" || return 1
	else
		echo "verify_archive:: missing unzip or bsdtar" >&2
		return 1
	fi

	actual="$(LC_ALL=C sort <<<"${actual}")"

	local expected
	expected="$(printf '%s\n' "$@" | LC_ALL=C sort)"
	if [[ "${actual}" != "${expected}" ]]; then
		echo "verify_archive:: unexpected contents in ${zip_path}" >&2
		return 1
	fi

	return 0
}

# Build, verify, and publish the addon archives under dist
#
# Inputs:
# - $1 repository root
#
# Outputs:
# - One status line per published archive
#
# Side Effects:
# - Writes dist/Grovekeeper-<version>.zip and dist/Grovekeeper.zip
#
# Returns:
# - 0 when both archives are published
# - 1 on failure
package_addon() {
	local root_dir="${1}"
	local dist_dir="${root_dir}/dist"

	local version
	version="$(get_version "${root_dir}")" || return 1

	local files=()

	local file
	while IFS= read -r file; do
		files+=("Grovekeeper/${file}")
	done < <(list_addon_files "${root_dir}")

	mkdir -p "${dist_dir}" || return 1
	PACKAGE_TMPDIR="$(mktemp -d "${dist_dir}/Grovekeeper.XXXXXX")" || return 1
	trap cleanup_package_tmpdir EXIT

	local tmp_archive="${PACKAGE_TMPDIR}/Grovekeeper.zip"
	if ! build_archive "${tmp_archive}" "${root_dir}" "${files[@]}" \
		|| ! verify_archive "${tmp_archive}" "${files[@]}" \
		|| ! cp -f "${tmp_archive}" "${PACKAGE_TMPDIR}/served.zip"; then
		cleanup_package_tmpdir
		return 1
	fi

	mv -f "${tmp_archive}" "${dist_dir}/Grovekeeper-${version}.zip" || return 1
	mv -f "${PACKAGE_TMPDIR}/served.zip" "${dist_dir}/Grovekeeper.zip" || return 1
	cleanup_package_tmpdir

	echo "package_addon:: packaged ${dist_dir}/Grovekeeper-${version}.zip"
	echo "package_addon:: packaged ${dist_dir}/Grovekeeper.zip"

	return 0
}

#!/usr/bin/env bash

# Read the release version from the VERSION file
#
# Inputs:
# - $1 repository root
#
# Outputs:
# - Version string to stdout
#
# Side Effects:
# - Writes to stderr when the version is missing or malformed
#
# Returns:
# - 0 when VERSION holds a MAJOR.MINOR.PATCH version
# - 1 otherwise
get_version() {
	local version_path="${1}/VERSION"
	if [[ ! -f "${version_path}" ]]; then
		echo "get_version:: missing ${version_path}" >&2
		return 1
	fi

	local version
	version="$(tr -d '\r\n' <"${version_path}")"
	if [[ ! "${version}" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
		echo "get_version:: invalid version '${version}' in ${version_path}" >&2
		return 1
	fi

	printf '%s\n' "${version}"

	return 0
}

# Read the short git commit of a checkout
#
# Inputs:
# - $1 repository root
#
# Outputs:
# - Short commit hash to stdout
#
# Returns:
# - 0 when the commit is known
# - 1 when git or the commit is unavailable
get_commit() {
	local root_dir="${1}"
	[[ -e "${root_dir}/.git" ]] || return 1
	command -v git >/dev/null 2>&1 || return 1
	git -C "${root_dir}" rev-parse --short HEAD 2>/dev/null || return 1

	return 0
}

# Print version and commit information
#
# Inputs:
# - $1 repository root
#
# Outputs:
# - Version and commit lines to stdout
#
# Returns:
# - 0 on success
# - 1 when the version cannot be read
print_version() {
	local root_dir="${1}"

	local version
	version="$(get_version "${root_dir}")" || return 1

	local commit
	commit="$(get_commit "${root_dir}")" || commit="unknown"

	printf 'version: %s\ncommit: %s\n' "${version}" "${commit}"

	return 0
}

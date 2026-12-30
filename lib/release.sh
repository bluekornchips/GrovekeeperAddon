#!/usr/bin/env bash

RELEASE_REMOTE="tk"
RELEASE_FILES=(VERSION Grovekeeper/Grovekeeper.toc)

# Check that a version can be released from this checkout
#
# Inputs:
# - $1 repository root
# - $2 version from the VERSION file
#
# Side Effects:
# - Writes to stderr on the first failed check
#
# Returns:
# - 0 when the release can start
# - 1 otherwise
check_release() {
	local root_dir="${1}"
	local version="${2}"
	if [[ "$(git -C "${root_dir}" symbolic-ref --short HEAD)" != "main" ]]; then
		echo "check_release:: switch to main first" >&2
		return 1
	fi

	if [[ -n "$(git -C "${root_dir}" status --porcelain -- . "${RELEASE_FILES[@]/#/:!}")" ]]; then
		echo "check_release:: commit or stash changes outside ${RELEASE_FILES[*]} first" >&2
		return 1
	fi

	if git -C "${root_dir}" rev-parse -q --verify "refs/tags/v${version}" >/dev/null; then
		echo "check_release:: tag v${version} already exists, bump VERSION first" >&2
		return 1
	fi

	return 0
}

# Release the version in the VERSION file
#
# Inputs:
# - $1 repository root
#
# Side Effects:
# - Sets the TOC version, runs CI, and commits RELEASE_FILES when they changed
# - Pushes main and the tag to RELEASE_REMOTE, which starts the release workflow
#
# Returns:
# - 0 when the release is pushed
# - 1 on failure
release_addon() {
	local root_dir="${1}"

	local version
	version="$(get_version "${root_dir}")" || return 1
	check_release "${root_dir}" "${version}" || return 1

	local toc_file="${root_dir}/Grovekeeper/Grovekeeper.toc"

	local toc
	toc="$(sed "s/^## Version:.*/## Version: ${version}/" "${toc_file}")" || return 1
	printf '%s\n' "${toc}" >"${toc_file}" || return 1

	if ! make -C "${root_dir}" ci; then
		echo "release_addon:: CI failed, nothing was committed" >&2
		return 1
	fi

	if ! git -C "${root_dir}" diff --quiet HEAD -- "${RELEASE_FILES[@]}"; then
		git -C "${root_dir}" commit -m "Release ${version}" -- "${RELEASE_FILES[@]}" || return 1
	fi

	git -C "${root_dir}" tag -a "v${version}" -m "Release ${version}" || return 1

	if ! git -C "${root_dir}" push --atomic "${RELEASE_REMOTE}" main "v${version}"; then
		echo "release_addon:: retry with: git push --atomic ${RELEASE_REMOTE} main v${version}" >&2
		return 1
	fi

	return 0
}

#!/usr/bin/env bash

REQUIRED_TOC_HEADERS=(Interface Title Notes Author Version SavedVariables X-License)
ADDON_DOC_FILES=(LICENSE PRIVACY.md README.md)

FORBIDDEN_APIS=(
	UnitName UnitFullName UnitNameUnmodified UnitNameFromGUID UnitPVPName GetUnitName UnitGUID
	GetGuildInfo GetGuildRosterInfo BNGetInfo GetPlayerInfoByGUID C_BattleNet
	SendAddonMessage SendAddonMessageLogged SendChatMessage SendCautionaryChatMessage BNSendWhisper
	loadstring loadfile dofile setfenv getfenv RunScript
)

# List the files the addon ships: the TOC, every file it loads, and the docs
#
# Inputs:
# - $1 repository root
#
# Outputs:
# - One path per line, relative to the Grovekeeper folder
#
# Returns:
# - 0 on success
# - 1 when the TOC cannot be read
list_addon_files() {
	local toc_file="${1}/Grovekeeper/Grovekeeper.toc"
	printf '%s\n' "Grovekeeper.toc" "${ADDON_DOC_FILES[@]}"
	[[ -f "${toc_file}" ]] || return 1
	tr -d '\r' <"${toc_file}" | sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//' -e '/^#/d' -e '/^$/d'

	return 0
}

# Check TOC headers, the version, and that every shipped file exists
#
# Inputs:
# - $1 repository root
#
# Side Effects:
# - Writes to stderr on the first failed check
#
# Returns:
# - 0 when the TOC is valid
# - 1 when a check fails
validate_toc() {
	local root_dir="${1}"
	local addon_dir="${root_dir}/Grovekeeper"
	local toc_file="${addon_dir}/Grovekeeper.toc"
	if [[ ! -f "${toc_file}" ]]; then
		echo "validate_toc:: missing ${toc_file}" >&2
		return 1
	fi

	local header
	for header in "${REQUIRED_TOC_HEADERS[@]}"; do
		if ! grep -Eq "^## ${header}:[[:space:]]+[^[:space:]]" "${toc_file}"; then
			echo "validate_toc:: missing required TOC header: ${header}" >&2
			return 1
		fi
	done

	if ! grep -Eq '^## Interface:[[:space:]]+16[0-9]{3}[[:space:]]*$' "${toc_file}"; then
		echo "validate_toc:: Interface must be a single Forever 16xxx version" >&2
		return 1
	fi

	local version
	version="$(get_version "${root_dir}")" || return 1
	local toc_version
	toc_version="$(tr -d '\r' <"${toc_file}" | sed -n 's/^## Version:[[:space:]]*//p')"
	if [[ "${toc_version}" != "${version}" ]]; then
		echo "validate_toc:: TOC Version does not match VERSION ${version}" >&2
		return 1
	fi

	local file
	while IFS= read -r file; do
		if [[ ! -s "${addon_dir}/${file}" ]]; then
			echo "validate_toc:: missing or empty addon file: ${file}" >&2
			return 1
		fi
	done < <(list_addon_files "${root_dir}")

	return 0
}

# Check that .pkgmeta packages the addon folder and ignores every other root entry
#
# Inputs:
# - $1 repository root
#
# Side Effects:
# - Writes to stderr on the first failed check
#
# Returns:
# - 0 when .pkgmeta is valid
# - 1 when a check fails
validate_pkgmeta() {
	local root_dir="${1}"
	local pkgmeta="${root_dir}/.pkgmeta"
	if [[ ! -f "${pkgmeta}" ]]; then
		echo "validate_pkgmeta:: missing ${pkgmeta}" >&2
		return 1
	fi

	local required=("package-as: Grovekeeper" "Grovekeeper/Grovekeeper: Grovekeeper")

	local path
	for path in "${root_dir}"/*; do
		[[ "${path##*/}" == "Grovekeeper" ]] || required+=("- ${path##*/}")
	done

	local entries
	entries="$(sed 's/^[[:space:]]*//' "${pkgmeta}")"

	local line
	for line in "${required[@]}"; do
		if ! grep -Fxq -- "${line}" <<<"${entries}"; then
			echo "validate_pkgmeta:: missing entry '${line}'" >&2
			return 1
		fi
	done

	return 0
}

# Fail when addon Lua uses an identity, messaging, or dynamic code API
#
# Inputs:
# - $1 repository root
#
# Outputs:
# - Matching source lines to stdout
#
# Side Effects:
# - Writes to stderr when a forbidden API is found
#
# Returns:
# - 0 when no forbidden API is present
# - 1 when a forbidden API is found or no Lua files exist
check_forbidden_apis() {
	local addon_dir="${1}/Grovekeeper"
	local names
	names="$(printf '|%s' "${FORBIDDEN_APIS[@]}")"

	local status=0
	grep -EnwH "${names#|}" "${addon_dir}"/*.lua || status=$?
	((status == 1)) && return 0

	echo "check_forbidden_apis:: forbidden API found or Lua files unreadable in ${addon_dir}" >&2

	return 1
}

# Fail when a CreateFrame call gives its frame a global name
#
# Inputs:
# - $1 repository root
#
# Outputs:
# - Matching source lines to stdout
#
# Side Effects:
# - Writes to stderr when a named frame is found
#
# Returns:
# - 0 when every frame is anonymous
# - 1 when a named frame is found
check_global_frame_names() {
	local addon_dir="${1}/Grovekeeper"
	local matches
	matches="$(grep -EnH 'CreateFrame[[:space:]]*[(,][[:space:]]*[^,)]+,' "${addon_dir}"/*.lua \
		| grep -Ev 'CreateFrame[[:space:]]*[(,][[:space:]]*[^,)]+,[[:space:]]*nil[[:space:]]*[,)]' || true)"
	[[ -z "${matches}" ]] && return 0

	printf '%s\n' "${matches}"
	echo "check_global_frame_names:: CreateFrame must pass nil as the frame name" >&2

	return 1
}

# Run luacheck over the addon when luacheck is installed
#
# Inputs:
# - $1 repository root
#
# Outputs:
# - luacheck report to stdout
#
# Returns:
# - 0 when luacheck is absent or clean
# - 1 when luacheck reports issues
run_luacheck() {
	local root_dir="${1}"
	command -v luacheck >/dev/null 2>&1 || return 0
	luacheck --quiet --config "${root_dir}/.luacheckrc" "${root_dir}/Grovekeeper" || return 1

	return 0
}

# Run every addon validation check
#
# Inputs:
# - $1 repository root
#
# Side Effects:
# - Writes a pass or fail line
#
# Returns:
# - 0 when all checks pass
# - 1 when any check fails
health_check() {
	local root_dir="${1}"
	local checks=(validate_toc validate_pkgmeta check_forbidden_apis check_global_frame_names run_luacheck)
	local errors=0

	local check
	for check in "${checks[@]}"; do
		"${check}" "${root_dir}" || errors=$((errors + 1))
	done

	if ((errors > 0)); then
		echo "health_check:: failed with ${errors} error(s)" >&2
		return 1
	fi

	echo "health_check:: passed"

	return 0
}

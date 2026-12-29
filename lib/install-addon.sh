#!/usr/bin/env bash

# Resolve WOW_DIR from the environment or the env file
#
# Inputs:
# - $1 env file path
# - WOW_DIR from the environment, which wins over the file
#
# Side Effects:
# - Sets WOW_DIR without surrounding whitespace or trailing slashes
#
# Returns:
# - 0 when WOW_DIR is set
# - 1 when WOW_DIR is empty
load_install_config() {
	local env_file="${1}"
	WOW_DIR="${WOW_DIR:-}"

	if [[ -z "${WOW_DIR}" && -f "${env_file}" ]]; then
		local line
		while IFS= read -r line || [[ -n "${line}" ]]; do
			line="${line%$'\r'}"
			if [[ "${line}" =~ ^[[:space:]]*WOW_DIR[[:space:]]*=(.*)$ ]]; then
				WOW_DIR="${BASH_REMATCH[1]}"
			fi
		done <"${env_file}"
	fi

	WOW_DIR="${WOW_DIR%"${WOW_DIR##*[![:space:]]}"}"
	WOW_DIR="${WOW_DIR#"${WOW_DIR%%[![:space:]]*}"}"
	if [[ "${WOW_DIR}" =~ ^\"(.*)\"$ || "${WOW_DIR}" =~ ^\'(.*)\'$ ]]; then
		WOW_DIR="${BASH_REMATCH[1]}"
	fi

	while [[ "${WOW_DIR}" == */ && "${WOW_DIR}" != "/" ]]; do
		WOW_DIR="${WOW_DIR%/}"
	done

	if [[ -z "${WOW_DIR}" ]]; then
		echo "load_install_config:: set WOW_DIR in .env.local or the environment" >&2
		return 1
	fi

	return 0
}

# Resolve the Forever client root from WOW_DIR
#
# Inputs:
# - $1 World of Warcraft directory or client root
#
# Outputs:
# - Client root path to stdout
#
# Side Effects:
# - Writes to stderr when no client root is found
#
# Returns:
# - 0 when a client root is printed
# - 1 otherwise
resolve_forever_root() {
	local wow_dir="${1}"
	if [[ -d "${wow_dir}/_forever_" ]]; then
		printf '%s\n' "${wow_dir}/_forever_"
		return 0
	fi

	if [[ -d "${wow_dir}/WTF/Account" ]]; then
		printf '%s\n' "${wow_dir}"
		return 0
	fi

	echo "resolve_forever_root:: missing Forever directory ${wow_dir}/_forever_" >&2

	return 1
}

# Copy the shipped addon files into the client AddOns folder
#
# Inputs:
# - $1 repository root
# - $2 client root
#
# Outputs:
# - Status line to stdout
#
# Side Effects:
# - Creates Interface/AddOns/Grovekeeper and overwrites the shipped files
#
# Returns:
# - 0 when every file is copied
# - 1 when a path check or copy fails
copy_addon() {
	local root_dir="${1}"
	local addon_dir="${root_dir}/Grovekeeper"
	local dest_dir="${2}/Interface/AddOns/Grovekeeper"
	if [[ -L "${dest_dir}" ]]; then
		echo "copy_addon:: ${dest_dir} is a symlink; remove it before copying" >&2
		return 1
	fi

	if [[ -e "${dest_dir}" && ! -d "${dest_dir}" ]]; then
		echo "copy_addon:: ${dest_dir} exists and is not a directory" >&2
		return 1
	fi

	local files=()

	local file
	while IFS= read -r file; do
		if [[ ! -f "${addon_dir}/${file}" ]]; then
			echo "copy_addon:: missing source file ${addon_dir}/${file}" >&2
			return 1
		fi

		files+=("${addon_dir}/${file}")
	done < <(list_addon_files "${root_dir}")

	mkdir -p "${dest_dir}" || return 1
	cp -f "${files[@]}" "${dest_dir}/" || return 1
	echo "copy_addon:: installed ${dest_dir}"

	return 0
}

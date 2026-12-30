#!/usr/bin/env bash

GROVEKEEPER_LIB_MANIFEST=(
	"get-version.sh"
	"cli.sh"
	"validate.sh"
	"archive.sh"
	"install-addon.sh"
	"release.sh"
)

# Source a shell module that must exist
#
# Inputs:
# - $1 module path
#
# Side Effects:
# - Sources the module; writes to stderr on failure
#
# Returns:
# - 0 when the module loads
# - 1 when the module is missing or fails to load
source_required() {
	local module_path="${1}"
	if [[ ! -f "${module_path}" ]]; then
		echo "source_required:: missing module: ${module_path}" >&2
		return 1
	fi

	if ! source "${module_path}"; then
		echo "source_required:: failed to source: ${module_path}" >&2
		return 1
	fi

	return 0
}

# Find the repository root that holds this loader
#
# Outputs:
# - Repository root path to stdout
#
# Side Effects:
# - Writes to stderr when the root has no addon TOC
#
# Returns:
# - 0 when the root is found
# - 1 when the root is not a Grovekeeper checkout
find_root_dir() {
	local root_dir
	root_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)" || return 1

	if [[ ! -f "${root_dir}/Grovekeeper/Grovekeeper.toc" ]]; then
		echo "find_root_dir:: missing Grovekeeper/Grovekeeper.toc under ${root_dir}" >&2
		return 1
	fi

	printf '%s\n' "${root_dir}"

	return 0
}

# Source every module in GROVEKEEPER_LIB_MANIFEST in order
#
# Inputs:
# - $1 repository root
#
# Side Effects:
# - Sources each manifest module
#
# Returns:
# - 0 when every module loads
# - 1 when any module fails to load
load_libs() {
	local root_dir="${1}"

	local module
	for module in "${GROVEKEEPER_LIB_MANIFEST[@]}"; do
		source_required "${root_dir}/lib/${module}" || return 1
	done

	return 0
}

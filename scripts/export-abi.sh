#!/usr/bin/env bash
#
# export-abi.sh
#
# Builds the contracts with `forge build` and exports the ABI of
# ShortlistRegistry to a stable, versioned path: abi/ShortlistRegistry.json
#
# This file is intended to be attached to releases so that backend and
# frontend consumers can integrate against a stable contract interface.
#
# Usage:
#   ./scripts/export-abi.sh          # write abi/ShortlistRegistry.json
#   ./scripts/export-abi.sh --check  # fail if the committed ABI is stale
#
# Requirements:
#   - forge (Foundry)
#   - jq
#
set -euo pipefail

CHECK_ONLY=0
case "${1:-}" in
  "") ;;
  --check) CHECK_ONLY=1 ;;
  -h|--help)
    sed -n '2,20p' "$0"
    exit 0
    ;;
  *)
    echo "error: unknown argument '${1}'. Use --check or no arguments." >&2
    exit 2
    ;;
esac

# Resolve the repository root regardless of where the script is invoked from.
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"

CONTRACT_NAME="ShortlistRegistry"
ARTIFACT_PATH="${REPO_ROOT}/out/${CONTRACT_NAME}.sol/${CONTRACT_NAME}.json"
ABI_DIR="${REPO_ROOT}/abi"
ABI_PATH="${ABI_DIR}/${CONTRACT_NAME}.json"

# Fail loudly if required tooling is unavailable.
if ! command -v forge >/dev/null 2>&1; then
  echo "error: 'forge' not found in PATH. Install Foundry: https://getfoundry.sh" >&2
  exit 1
fi

if ! command -v jq >/dev/null 2>&1; then
  echo "error: 'jq' not found in PATH. Install jq to export the ABI." >&2
  exit 1
fi

echo "==> Building contracts with forge build"
(
  cd "${REPO_ROOT}"
  forge build
)

# Fail loudly if the compiled artifact is missing.
if [[ ! -f "${ARTIFACT_PATH}" ]]; then
  echo "error: compiled artifact not found at ${ARTIFACT_PATH}" >&2
  echo "       Did 'forge build' succeed and does ${CONTRACT_NAME}.sol exist?" >&2
  exit 1
fi

# Extract to a temp file first so a failed run never leaves a partial ABI.
TMP_ABI="$(mktemp)"
trap 'rm -f "${TMP_ABI}"' EXIT

echo "==> Extracting ABI from ${ARTIFACT_PATH}"
if ! jq --sort-keys '.abi' "${ARTIFACT_PATH}" > "${TMP_ABI}"; then
  echo "error: failed to extract ABI from ${ARTIFACT_PATH}" >&2
  exit 1
fi

# Sanity check: the ABI must be a non-empty JSON array.
if ! jq -e 'type == "array" and length > 0' "${TMP_ABI}" >/dev/null 2>&1; then
  echo "error: extracted ABI is not a non-empty JSON array" >&2
  exit 1
fi

if [[ "${CHECK_ONLY}" -eq 1 ]]; then
  if [[ ! -f "${ABI_PATH}" ]]; then
    echo "error: ${ABI_PATH} is missing. Run ./scripts/export-abi.sh and commit it." >&2
    exit 1
  fi
  if ! diff -u "${ABI_PATH}" "${TMP_ABI}"; then
    echo "error: ${ABI_PATH} is out of date. Run ./scripts/export-abi.sh and commit it." >&2
    exit 1
  fi
  echo "==> ${ABI_PATH} is up to date"
  exit 0
fi

mkdir -p "${ABI_DIR}"
mv "${TMP_ABI}" "${ABI_PATH}"
trap - EXIT

echo "==> ABI exported to ${ABI_PATH}"

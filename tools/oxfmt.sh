#!/bin/bash
set -Eeu -o pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
readonly SCRIPT_DIR
# shellcheck disable=SC1091
. "$SCRIPT_DIR"/colored_echo.sh

if command -v oxfmt &>/dev/null; then
  OXFMT=oxfmt
else
  OXFMT="$SCRIPT_DIR"/oxfmt
  if [[ ! -x "$OXFMT" ]]; then
    echo_warn "Required dependency 'oxfmt' is missing, download it."
    case $(uname -m) in
      x86_64 | aarch64)
        ASSET=oxfmt-$(uname -m)-unknown-linux-musl
        ;;
      *)
        echo_error "Error: Unsupported architecture: $(uname -m)"
        exit 1
        ;;
    esac
    readonly ASSET
    # Read the version from the npm registry because the GitHub repository also releases
    # Oxlint and the crates, so its latest release is not necessarily an Oxfmt one
    if ! VERSION=$(curl -fsS --proto '=https' --tlsv1.2 https://registry.npmjs.org/oxfmt/latest \
      | grep -o '"version":"[^"]*"' \
      | cut -d'"' -f4); then
      echo_error "Failed to fetch the latest version of oxfmt."
      exit 1
    fi
    readonly VERSION
    # Install from a temporary file so that a failed download does not leave an empty executable
    TEMP_FILE=$(mktemp)
    readonly TEMP_FILE
    trap 'rm -f "$TEMP_FILE"' EXIT
    curl -fL# "https://github.com/oxc-project/oxc/releases/download/oxfmt_v${VERSION}/${ASSET}.tar.gz" \
      | tar xzf - -O "$ASSET" >"$TEMP_FILE"
    install -m 755 "$TEMP_FILE" "$OXFMT"
  fi
fi
readonly OXFMT

"$OXFMT" "$@"

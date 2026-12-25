#!/bin/bash
set -Eeu -o pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
readonly SCRIPT_DIR
# shellcheck disable=SC1091
. "$SCRIPT_DIR"/colored_echo.sh

if command -v oxlint &>/dev/null; then
  OXLINT=oxlint
else
  OXLINT="$SCRIPT_DIR"/oxlint
  if [[ ! -x "$OXLINT" ]]; then
    echo_warn "Required dependency 'oxlint' is missing, download it."
    case $(uname -m) in
      x86_64 | aarch64)
        ASSET=oxlint-$(uname -m)-unknown-linux-musl
        ;;
      *)
        echo_error "Error: Unsupported architecture: $(uname -m)"
        exit 1
        ;;
    esac
    readonly ASSET
    # Read the version from the npm registry because the GitHub repository also releases
    # Oxfmt and the crates, so its latest release is not necessarily an Oxlint one
    if ! VERSION=$(curl -fsS --proto '=https' --tlsv1.2 https://registry.npmjs.org/oxlint/latest \
      | grep -o '"version":"[^"]*"' \
      | cut -d'"' -f4); then
      echo_error "Failed to fetch the latest version of oxlint."
      exit 1
    fi
    readonly VERSION
    # Install from a temporary file so that a failed download does not leave an empty executable
    TEMP_FILE=$(mktemp)
    readonly TEMP_FILE
    trap 'rm -f "$TEMP_FILE"' EXIT
    curl -fL# "https://github.com/oxc-project/oxc/releases/download/oxlint_v${VERSION}/${ASSET}.tar.gz" \
      | tar xzf - -O "$ASSET" >"$TEMP_FILE"
    install -m 755 "$TEMP_FILE" "$OXLINT"
  fi
fi
readonly OXLINT

"$OXLINT" "$@"

#!/usr/bin/env bash
set -euo pipefail

stage=$(mktemp -d)
trap 'rm -f -- "$stage/"*; rmdir -- "$stage"' EXIT
declare -A release_digests
gh api --paginate "repos/$GITHUB_REPOSITORY/releases/$RELEASE_ID/assets?per_page=100" \
  --jq '.[] | [.name, (.digest // "unknown")] | @tsv' > "$stage/existing-assets"
while IFS=$'\t' read -r name digest; do
  release_digests["$name"]=$digest
done < "$stage/existing-assets"

failed=0
attach_package() {
  local group=$1 file=$2 name=${3:-$2}
  local source="artifacts/$group/$file"
  # A failed matrix job may leave the other architecture ready for publication.
  if [[ ! -d "artifacts/$group" ]]; then
    return
  fi
  if [[ ! -s "$source" ]]; then
    echo "::error::Missing $file in artifact $group."
    failed=1
    return
  fi

  local checksum existing
  checksum=$(sha256sum "$source")
  checksum=${checksum%% *}
  existing=${release_digests[$name]:-}
  if [[ -n "$existing" ]]; then
    if [[ "$existing" == "sha256:$checksum" ]]; then
      return
    fi
    if [[ "${REPLACE_EXISTING:-0}" != "1" ]]; then
      echo "::warning::$name already exists with different or unverified bytes. Its release assets were preserved."
      return
    fi
  fi

  cp "$source" "$stage/$name"
  upload_args=()
  if [[ -n "$existing" || "${REPLACE_EXISTING:-0}" == "1" ]]; then
    upload_args+=(--clobber)
  fi
  if ! gh release upload --repo "$GITHUB_REPOSITORY" "${upload_args[@]}" -- "$RELEASE_TAG" "$stage/$name"; then
    failed=1
  fi
}

attach_package desktop-macos-universal "Gullix-$APP_VERSION-macos-universal.dmg"
for arch in amd64 arm64; do
  attach_package "desktop-windows-$arch" "Gullix-Windows-$arch-Setup.exe" "Gullix-$APP_VERSION-windows-$arch-Setup.exe"
  attach_package "desktop-windows-$arch" "Gullix-$APP_VERSION-windows-$arch.zip"
  for extension in tar.gz deb rpm pkg.tar.zst; do
    attach_package "desktop-linux-$arch" "Gullix-$APP_VERSION-linux-$arch.$extension"
    attach_package gullix-tui-linux "Gullix-node-$RELEASE_VERSION-linux-$arch.$extension"
  done
  attach_package gullix-tui-windows "Gullix-TUI-$RELEASE_VERSION-windows-$arch-Setup.exe"
  attach_package "docker-tui-$arch" "Gullix-TUI-$RELEASE_VERSION-docker-$arch.tar.gz"
done
for extension in tar.gz deb rpm pkg.tar.zst; do
  attach_package gullix-tui-linux "Gullix-node-$RELEASE_VERSION-linux-x86.$extension"
done
attach_package gullix-tui-windows "Gullix-TUI-$RELEASE_VERSION-windows-x86-Setup.exe"
attach_package gullix-tui-linux "Gullix-node-$RELEASE_VERSION-linux-armv7.tar.gz"
attach_package gullix-v3s-application "gullix-v3s_${RELEASE_VERSION}-${OPKG_REVISION}_v3s_armv7_glibc.ipk"
attach_package gullix-v3s-application "Gullix-V3S-$RELEASE_VERSION-$OPKG_REVISION-linux-armv7.tar.gz"
for arch in amd64 arm64 armv7; do
  attach_package "openwrt-gateway-$arch" "Gullix-Gateway-$RELEASE_VERSION-openwrt-$arch.tar.gz"
  attach_package "openwrt-gateway-$arch" "Gullix-Gateway-$RELEASE_VERSION-openwrt-$arch.ipk"
  attach_package "openwrt-gateway-apk" "Gullix-Gateway-$RELEASE_VERSION-openwrt-$arch.apk"
done

if [[ -d artifacts/android-unsigned ]]; then
  echo 'The unsigned Android APK is available in the android-unsigned workflow artifact for signing.' >> "$GITHUB_STEP_SUMMARY"
fi
if ! bash .github/scripts/publish-release-checksums.sh; then
  failed=1
fi
exit "$failed"

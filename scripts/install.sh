#!/usr/bin/env bash
set -euo pipefail

repo="amxv/fidelius"
version="${FIDELIUS_VERSION:-latest}"
install_dir="${FIDELIUS_INSTALL_DIR:-${HOME}/.local/bin}"

die() {
  printf '[fidelius install] ERROR: %s\n' "$*" >&2
  exit 1
}

log() {
  printf '[fidelius install] %s\n' "$*"
}

command -v curl >/dev/null 2>&1 || die "curl is required"
if command -v shasum >/dev/null 2>&1; then
  checksum_file() { shasum -a 256 "$1" | awk '{print $1}'; }
elif command -v sha256sum >/dev/null 2>&1; then
  checksum_file() { sha256sum "$1" | awk '{print $1}'; }
else
  die "shasum or sha256sum is required"
fi

os="$(uname -s)"
arch="$(uname -m)"
case "${os}" in
  Darwin)
    # uname -m says x86_64 in a Rosetta terminal too, so ask for the chip itself.
    if [[ "${arch}" == "x86_64" && "$(PATH="${PATH}:/usr/sbin" sysctl -n hw.optional.arm64 2>/dev/null)" != 1 ]]; then
      [[ -e "${install_dir}/fidelius" ]] || die "fidelius needs a Mac with Apple silicon"
      log "no newer version is available for Intel Macs; ${install_dir}/fidelius is unchanged"
      exit 0
    fi
    asset_name="fidelius-darwin-arm64.tar.gz"
    # Older releases have no Mac download of this name.
    first="0.4.4"
    if [[ "${version}" != "latest" && -z "${FIDELIUS_ASSET_URL:-}" \
      && "$(printf '%s\n' "${version#v}" "${first}" | sort -V | head -n 1)" != "${first}" ]]; then
      die "fidelius ${version#v} isn't available for Macs through this installer, which installs ${first} and newer"
    fi
    ;;
  Linux)
    case "${arch}" in
      x86_64|amd64) asset_name="fidelius-linux-amd64.tar.gz" ;;
      aarch64|arm64) asset_name="fidelius-linux-arm64.tar.gz" ;;
      *) die "unsupported Linux architecture: ${arch}" ;;
    esac
    ;;
  *)
    die "Fidelius currently supports macOS and Linux"
    ;;
esac

if [[ -n "${FIDELIUS_ASSET_URL:-}" ]]; then
  asset_url="${FIDELIUS_ASSET_URL}"
elif [[ "${version}" == "latest" ]]; then
  asset_url="https://github.com/${repo}/releases/latest/download/${asset_name}"
else
  [[ "${version}" == v* ]] || version="v${version}"
  asset_url="https://github.com/${repo}/releases/download/${version}/${asset_name}"
fi
checksum_url="${FIDELIUS_CHECKSUM_URL:-${asset_url}.sha256}"

temporary="$(mktemp -d "${TMPDIR:-/tmp}/fidelius-install.XXXXXX")"
trap 'rm -rf "${temporary}"' EXIT
archive="${temporary}/${asset_name}"
checksum="${archive}.sha256"

download_file() {
  local url="$1"
  local destination="$2"
  curl \
    --fail \
    --location \
    --silent \
    --show-error \
    --connect-timeout 10 \
    --max-time 120 \
    --retry 3 \
    --retry-delay 1 \
    "${url}" \
    -o "${destination}"
}

log "downloading ${asset_url}"
download_file "${asset_url}" "${archive}" || die "download failed"
download_file "${checksum_url}" "${checksum}" || die "checksum download failed"

expected="$(awk 'NR==1 {print $1}' "${checksum}")"
actual="$(checksum_file "${archive}")"
[[ -n "${expected}" && "${actual}" == "${expected}" ]] || die "SHA-256 verification failed"

mkdir -p "${temporary}/payload"
tar -xzf "${archive}" -C "${temporary}/payload"
[[ -x "${temporary}/payload/fidelius" ]] || die "release is missing the fidelius binary"

mkdir -p "${install_dir}"
binary_temp="${install_dir}/.fidelius.install.$$"
rm -f "${binary_temp}"
if [[ "${os}" == "Linux" && -d "${temporary}/payload/fidelius-ui" ]]; then
  # Resolve the CLI and helpers through one atomic symlink switch.
  payload="${temporary}/payload"
  for helper in gtk qt; do
    [[ -x "${payload}/fidelius-ui/${helper}" ]] || die "release is missing the ${helper} prompt"
  done
  packages="${install_dir}/.fidelius-packages"
  mkdir -p "${packages}"
  if [[ ! -d "${packages}/${actual}" ]]; then
    staged="$(mktemp -d "${packages}/stage.XXXXXX")"
    trap 'rm -rf "${temporary}" "${staged}"' EXIT
    cp -R "${payload}/." "${staged}/"
    mv -T "${staged}" "${packages}/${actual}" || [[ -d "${packages}/${actual}" ]]
  fi
  identity=io.github.amxv.Fidelius
  data_home="${XDG_DATA_HOME:-${HOME}/.local/share}"
  icon_dir="${data_home}/icons/hicolor/scalable/apps"
  mkdir -p "${data_home}/applications" "${icon_dir}"
  install -m 0644 "${payload}/fidelius-ui/${identity}.svg" "${icon_dir}/${identity}.svg"
  install -m 0644 "${payload}/fidelius-ui/${identity}.desktop" "${data_home}/applications/${identity}.desktop"
  ln -s ".fidelius-packages/${actual}/fidelius" "${binary_temp}"
else
  # Also support installing older CLI-only Linux archives by version.
  install -m 0755 "${temporary}/payload/fidelius" "${binary_temp}"
fi
mv -f "${binary_temp}" "${install_dir}/fidelius"
log "installed fidelius to ${install_dir}/fidelius"

if [[ "${os}" == "Darwin" ]]; then
  command -v codesign >/dev/null 2>&1 || die "codesign is required on macOS"
  [[ -x "${temporary}/payload/Fidelius.app/Contents/MacOS/fidelius-ui" ]] || die "release is missing Fidelius.app"
  codesign --verify --deep --strict "${temporary}/payload/Fidelius.app" || die "Fidelius.app signature verification failed"

  app_destination="${install_dir}/Fidelius.app"
  if [[ -x "${app_destination}/Contents/MacOS/fidelius-ui" ]] && pgrep -f -x "${app_destination}/Contents/MacOS/fidelius-ui" >/dev/null 2>&1; then
    die "Fidelius is currently open; close the prompt and run the installer again"
  fi
  app_temp="${install_dir}/.Fidelius.app.install.$$"
  rm -rf "${app_temp}"
  cp -R "${temporary}/payload/Fidelius.app" "${app_temp}"
  rm -rf "${app_destination}"
  mv "${app_temp}" "${app_destination}"
  log "installed Fidelius.app to ${app_destination}"

fi

case ":${PATH}:" in
  *":${install_dir}:"*) ;;
  *)
    printf '\n%s is not currently on PATH. Add this to your shell profile:\n  export PATH="%s:$PATH"\n' "${install_dir}" "${install_dir}"
    ;;
esac

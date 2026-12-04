#!/bin/bash
# 框架、测试与 Demo 共用入口，额外参数（如 --lint）转发给 SwiftFormat。
set -euo pipefail
cd -P "$(dirname "$0")/.."

version=0.64.0
archive_sha256=95ea62625d0b898a7af870293311ae6f09e4a3147ecd900593687e4b9ab2fd98
cache_dir="$PWD/.build/format-tools/$version"
formatter="$cache_dir/swiftformat"

if [[ ! -x "$formatter" ]]; then
  mkdir -p "$cache_dir"
  staging="$(mktemp -d "$cache_dir/download.XXXXXX")"
  trap 'rm -rf "$staging"' EXIT
  curl --fail --location --silent --show-error --retry 2 \
    "https://github.com/nicklockwood/SwiftFormat/releases/download/$version/swiftformat.zip" \
    --output "$staging/swiftformat.zip"
  (cd "$staging" && printf '%s  swiftformat.zip\n' "$archive_sha256" | shasum -a 256 --check)
  unzip -p "$staging/swiftformat.zip" swiftformat > "$staging/swiftformat"
  chmod +x "$staging/swiftformat"
  # 解包完成后再原子替换，并行构建也只能读到完整工具。
  mv -f "$staging/swiftformat" "$formatter"
fi

"$formatter" Package.swift Sources Tests Examples --config .swiftformat --cache ignore "$@"

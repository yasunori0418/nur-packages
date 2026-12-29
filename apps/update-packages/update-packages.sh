# shellcheck shell=bash
# パッケージ更新スクリプト:
#   1) tack で src の pin (.tack/pins.lock.json) を更新
#   2) pin が動いたパッケージだけ派生固有 hash
#      (vendorHash / npmDepsHash / pnpmDeps.hash) を nix-update で再計算
#   3) treefmt でフォーマット
#   4) 差分を表示 (コミットは手動)
#
# `nix run .#update-packages` から呼ばれる想定。tack / nix-update / nix / jq /
# yq は PATH に揃っていることを前提とする (default.nix の runtimeInputs で注入)。
# GitHub API の匿名アクセスは 1 時間 60 回までなので、GITHUB_TOKEN の設定を推奨する。
set -euo pipefail

# devShell (direnv) 由来の PYTHONPATH が残っていると、runtimeInputs の
# nix-update より別ビルドの nix_update モジュールが優先される。
unset PYTHONPATH

# リポジトリルートを特定 (git 前提)
if ! ROOT="$(git rev-parse --show-toplevel 2>/dev/null)"; then
    echo "ERROR: git リポジトリ内で実行してください" >&2
    exit 1
fi
cd "$ROOT"

PINS=".tack/pins.toml"
LOCK=".tack/pins.lock.json"

# vendorHash / npmDepsHash / pnpmDeps.hash を持つパッケージ。pkgs 追加時はここを更新する。
# 名前は pins.toml の [inputs.sources.<name>] と flake の attribute 名に一致させる。
HASH_PKGS=(
    k1Low-deck
    laminate
    roots
    safe-chain
    secretlint
)

has_hash() {
    local pkg
    for pkg in "${HASH_PKGS[@]}"; do
        [ "$pkg" != "$1" ] || return 0
    done
    return 1
}

# pin のバージョン。タグを追う pin はタグ、コミットを追う pin は rev の先頭 7 桁。
locked_version() {
    [ -f "$LOCK" ] || return 0
    jq -r --arg name "$1" '.[$name] // empty | .tag // .rev[:7]' "$LOCK"
}

names="$(yq -p toml -o json '.inputs.sources // {}' "$PINS" | jq -r 'keys[]')"

updated=()
failed=()
for name in $names; do
    echo "=== $name ==="
    before="$(locked_version "$name")"
    if ! tack update "$name"; then
        echo "FAILED: $name (tack update)"
        failed+=("$name")
        continue
    fi
    if [ "$before" = "$(locked_version "$name")" ]; then
        continue
    fi
    updated+=("$name")
    if has_hash "$name" && ! nix-update --flake --version=skip "$name"; then
        echo "FAILED: $name (nix-update)"
        failed+=("$name")
    fi
done

echo
if [ "${#updated[@]}" -eq 0 ]; then
    echo "更新はありません"
fi

echo "=== nix fmt ==="
nix fmt

echo
echo "=== 差分サマリ ==="
git --no-pager diff --stat
echo
echo "内容を確認して 'git diff' で精査し、問題なければ手動でコミットしてください。"

if [ "${#failed[@]}" -gt 0 ]; then
    echo "WARN: 以下のパッケージの更新に失敗しました。手動で確認してください:" >&2
    printf '  - %s\n' "${failed[@]}" >&2
    exit 1
fi

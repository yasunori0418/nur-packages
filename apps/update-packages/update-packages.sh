# shellcheck shell=bash
# パッケージ更新スクリプト。パッケージごとに次の処理を行う:
#   1) tack で src の pin (.tack/pins.lock.json) を更新
#   2) pin が動いたパッケージだけ派生固有 hash
#      (vendorHash / npmDepsHash / pnpmDeps.hash) を nix-update で再計算
#   3) treefmt でフォーマット
#
# オプション無しでは差分を表示するだけで、コミットは手動で行う。
# --commit を付けると、ビルドできたパッケージを 1 つずつコミットする。
# 失敗したパッケージは変更を破棄して次へ進み、最後に終了コード 1 を返す。
#
# `nix run .#update-packages` から呼ばれる想定。tack / nix-update / nix / jq /
# yq は PATH に揃っていることを前提とする (default.nix の runtimeInputs で注入)。
# GitHub API の匿名アクセスは 1 時間 60 回までなので、GITHUB_TOKEN の設定を推奨する。
set -euo pipefail

# devShell (direnv) 由来の PYTHONPATH が残っていると、runtimeInputs の
# nix-update より別ビルドの nix_update モジュールが優先される。
unset PYTHONPATH

commit=false
case "${1:-}" in
"") ;;
--commit) commit=true ;;
*)
    echo "usage: update-packages [--commit]" >&2
    exit 2
    ;;
esac

# リポジトリルートを特定 (git 前提)
if ! ROOT="$(git rev-parse --show-toplevel 2>/dev/null)"; then
    echo "ERROR: git リポジトリ内で実行してください" >&2
    exit 1
fi
cd "$ROOT"

# 失敗したパッケージの変更を破棄するとき、無関係な変更を巻き込まないようにする。
if $commit && [ -n "$(git status --porcelain)" ]; then
    echo "ERROR: --commit は変更の無い作業ツリーで実行してください" >&2
    exit 1
fi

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

# 1 つのパッケージを更新する。失敗したら、その工程を示して 1 を返す。
# 条件式の中から呼ぶため set -e は効かない。失敗は工程ごとに明示して拾う。
update_package() {
    local name="$1" before after
    before="$(locked_version "$name")"
    if ! tack update "$name"; then
        echo "FAILED: $name (tack update)"
        return 1
    fi
    after="$(locked_version "$name")"
    if [ "$before" = "$after" ]; then
        return 0
    fi
    updated+=("$name")

    if has_hash "$name" && ! nix-update --flake --version=skip "$name"; then
        echo "FAILED: $name (nix-update)"
        return 1
    fi
    $commit || return 0

    if ! nix build --no-link ".#$name"; then
        echo "FAILED: $name (nix build)"
        return 1
    fi
    if ! nix fmt "pkgs/$name"; then
        echo "FAILED: $name (nix fmt)"
        return 1
    fi
    if ! git commit -qam "update($name): ${before:-new} -> $after"; then
        echo "FAILED: $name (git commit)"
        return 1
    fi
}

updated=()
failed=()
for name in $names; do
    echo "=== $name ==="
    if ! update_package "$name"; then
        failed+=("$name")
        if $commit; then
            git restore --staged --worktree .
        fi
    fi
done

echo
if [ "${#updated[@]}" -eq 0 ]; then
    echo "更新はありません"
fi

if ! $commit; then
    echo "=== nix fmt ==="
    nix fmt
    echo
    echo "=== 差分サマリ ==="
    git --no-pager diff --stat
    echo
    echo "内容を確認して 'git diff' で精査し、問題なければ手動でコミットしてください。"
fi

if [ "${#failed[@]}" -gt 0 ]; then
    echo "WARN: 以下のパッケージの更新に失敗しました。手動で確認してください:" >&2
    printf '  - %s\n' "${failed[@]}" >&2
    exit 1
fi

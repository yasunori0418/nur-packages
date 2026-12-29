#!/usr/bin/env bats
# tack・nix-update・nix をスタブに差し替え、一時的な git リポジトリで
# update-packages.sh の振る舞いを確かめる。

bats_require_minimum_version 1.5.0
load ../test_helper

setup() {
    setup_stubs
    export HOME="$BATS_TEST_TMPDIR"
    # 一時ディレクトリより上にある git リポジトリを拾わせない。
    export GIT_CEILING_DIRECTORIES="$BATS_TEST_TMPDIR"
    export GIT_AUTHOR_NAME=test GIT_AUTHOR_EMAIL=test@example.invalid
    export GIT_COMMITTER_NAME=test GIT_COMMITTER_EMAIL=test@example.invalid

    REPO="$BATS_TEST_TMPDIR/repo"
    git init -q "$REPO"
    cd "$REPO" || return
    mkdir -p .tack pkgs/pict pkgs/roots pkgs/secretlint
    cat >.tack/pins.toml <<'EOF'
[inputs.nixpkgs]
url = "github:NixOS/nixpkgs"

[inputs.sources.secretlint]
url = "github:secretlint/secretlint"

[inputs.sources.roots]
url = "github:k1LoW/roots"

[inputs.sources.pict]
url = "github:microsoft/pict"
EOF
    lock '{"nixpkgs":"1","secretlint":"1","roots":"1","pict":"1"}' >.tack/pins.lock.json
    for name in pict roots secretlint; do
        echo "hash 1" >"pkgs/$name/default.nix"
    done
    git add -A
    git commit -qm init

    # 上流の最新版。tack update <name> は、この版を lock に書く。
    export UPSTREAM="$BATS_TEST_TMPDIR/upstream.json"
    cp .tack/pins.lock.json "$UPSTREAM"

    # $FAIL_TACK・$FAIL_HASH のパッケージだけ失敗させる。
    export FAIL_TACK="" FAIL_HASH="" FAIL_BUILD=""
    stub tack <<'EOF'
[ "$2" != "$FAIL_TACK" ] || exit 1
jq --arg n "$2" --slurpfile up "$UPSTREAM" '.[$n] = $up[0][$n]' .tack/pins.lock.json >"$UPSTREAM.new"
cat "$UPSTREAM.new" >.tack/pins.lock.json
EOF
    stub nix-update <<'EOF'
echo "PYTHONPATH=${PYTHONPATH-unset}" >>"$CALLS"
name="${*: -1}"
[ "$name" != "$FAIL_HASH" ] || exit 1
echo "hash updated" >"pkgs/$name/default.nix"
EOF
    stub nix <<'EOF'
[ "$*" != "build --no-link .#$FAIL_BUILD" ]
EOF
}

# lock <{"pin 名":"tag"} の JSON>   pins.lock.json の形に変換する。
lock() {
    jq 'map_values({rev: "0123456789abcdef", tag: .})' <<<"$1"
}

update_packages() {
    run --separate-stderr bash "$BATS_TEST_DIRNAME/update-packages.sh" "$@"
}

hashed_packages() {
    sed -n 's/^nix-update --flake --version=skip //p' "$CALLS" | paste -sd' ' -
}

@test "git リポジトリの外では何も実行せずに失敗する" {
    mkdir "$BATS_TEST_TMPDIR/outside"
    cd "$BATS_TEST_TMPDIR/outside"
    update_packages
    [ "$status" -eq 1 ]
    [[ "$stderr" == *"ERROR: git リポジトリ内で実行してください"* ]]
    [ ! -s "$CALLS" ]
}

@test "サブディレクトリから実行してもリポジトリルートで動く" {
    lock '{"secretlint":"2","roots":"1","pict":"1"}' >"$UPSTREAM"
    cd pkgs
    update_packages
    [ "$status" -eq 0 ]
    [ "$(hashed_packages)" = "secretlint" ]
}

@test "sources の pin だけを更新し、変更が無ければ nix-update を呼ばない" {
    update_packages
    [ "$status" -eq 0 ]
    [[ "$output" == *"更新はありません"* ]]
    [ "$(cat "$CALLS")" = "$(printf 'tack update %s\n' pict roots secretlint; echo 'nix fmt')" ]
}

@test "pin が動いた hash 持ちパッケージだけ nix-update にかける" {
    lock '{"secretlint":"2","roots":"1","pict":"2"}' >"$UPSTREAM"
    update_packages
    [ "$status" -eq 0 ]
    [ "$(hashed_packages)" = "secretlint" ]
    [ "$(jq -r .pict.tag .tack/pins.lock.json)" = 2 ]
}

@test "タグの無い pin は rev の変化で更新を判定する" {
    jq '.roots = {rev: "aaaaaaaaaa"}' "$UPSTREAM" >"$UPSTREAM.tmp"
    mv "$UPSTREAM.tmp" "$UPSTREAM"
    update_packages
    [ "$status" -eq 0 ]
    [ "$(hashed_packages)" = "roots" ]
}

@test "lock に無い新しい pin も対象にする" {
    lock '{"nixpkgs":"1","secretlint":"1","pict":"1"}' >.tack/pins.lock.json
    update_packages
    [ "$status" -eq 0 ]
    [ "$(hashed_packages)" = "roots" ]
}

@test "一部が失敗しても残りを続け、失敗したパッケージを示して失敗する" {
    lock '{"secretlint":"2","roots":"2","pict":"2"}' >"$UPSTREAM"
    FAIL_TACK=pict FAIL_HASH=roots update_packages
    [ "$status" -eq 1 ]
    [ "$(hashed_packages)" = "roots secretlint" ]
    [[ "$output" == *"FAILED: pict (tack update)"* ]]
    [[ "$output" == *"FAILED: roots (nix-update)"* ]]
    [[ "$stderr" == *"  - pict"*"  - roots"* ]]
    [[ "$stderr" != *"- secretlint"* ]]
    grep -qx 'nix fmt' "$CALLS"
}

@test "nix fmt が失敗したら失敗する" {
    stub nix <<'EOF'
exit 1
EOF
    update_packages
    [ "$status" -ne 0 ]
}

@test "devShell 由来の PYTHONPATH を nix-update に引き継がない" {
    lock '{"secretlint":"2","roots":"1","pict":"1"}' >"$UPSTREAM"
    PYTHONPATH=/devshell update_packages
    [ "$status" -eq 0 ]
    grep -qx 'PYTHONPATH=unset' "$CALLS"
}

@test "オプション無しではコミットもビルドもしない" {
    lock '{"secretlint":"2","roots":"1","pict":"1"}' >"$UPSTREAM"
    update_packages
    [ "$status" -eq 0 ]
    [ "$(git log --format=%s)" = "init" ]
    ! grep -q '^nix build' "$CALLS"
}

@test "未知のオプションは何も実行せずに失敗する" {
    update_packages --unknown
    [ "$status" -eq 2 ]
    [ ! -s "$CALLS" ]
}

@test "--commit は pin と hash をまとめ、パッケージごとにコミットする" {
    lock '{"secretlint":"2","roots":"1","pict":"3"}' >"$UPSTREAM"
    update_packages --commit
    [ "$status" -eq 0 ]
    [ "$(git log --reverse --format=%s)" = "$(printf '%s\n' init 'update(pict): 1 -> 3' 'update(secretlint): 1 -> 2')" ]
    [ "$(git show --format= --name-only HEAD)" = "$(printf '%s\n' .tack/pins.lock.json pkgs/secretlint/default.nix)" ]
    [ "$(git show --format= --name-only HEAD~)" = ".tack/pins.lock.json" ]
    [ -z "$(git status --porcelain)" ]
}

@test "--commit は変更が無ければコミットしない" {
    update_packages --commit
    [ "$status" -eq 0 ]
    [ "$(git log --format=%s)" = "init" ]
}

@test "--commit は失敗したパッケージの変更を破棄し、残りをコミットする" {
    lock '{"secretlint":"2","roots":"2","pict":"2"}' >"$UPSTREAM"
    FAIL_HASH=roots FAIL_BUILD=pict update_packages --commit
    [ "$status" -eq 1 ]
    [[ "$output" == *"FAILED: pict (nix build)"* ]]
    [[ "$output" == *"FAILED: roots (nix-update)"* ]]
    [ "$(git log --reverse --format=%s)" = "$(printf '%s\n' init 'update(secretlint): 1 -> 2')" ]
    [ "$(jq -r '[.pict.tag, .roots.tag, .secretlint.tag] | join(" ")' .tack/pins.lock.json)" = "1 1 2" ]
    [ -z "$(git status --porcelain)" ]
}

@test "--commit は作業ツリーに変更があれば何も実行せずに失敗する" {
    echo dirty >pkgs/pict/default.nix
    update_packages --commit
    [ "$status" -eq 1 ]
    [[ "$stderr" == *"変更の無い作業ツリー"* ]]
    [ ! -s "$CALLS" ]
    [ "$(cat pkgs/pict/default.nix)" = dirty ]
}

#!/usr/bin/env bats
# nvfetcher・nix-update・nix をスタブに差し替え、一時的な git リポジトリで
# update-packages.sh の振る舞いを確かめる。

bats_require_minimum_version 1.5.0
load ../test_helper

setup() {
    setup_stubs
    export HOME="$BATS_TEST_TMPDIR"
    # 一時ディレクトリより上にある git リポジトリを拾わせない。
    export GIT_CEILING_DIRECTORIES="$BATS_TEST_TMPDIR"

    REPO="$BATS_TEST_TMPDIR/repo"
    git init -q "$REPO"
    mkdir "$REPO/_sources"
    cd "$REPO" || return

    # nvfetcher が書き出す更新後の generated.json。
    export FETCHED="$BATS_TEST_TMPDIR/fetched.json"
    sources '{"secretlint":"1","roots":"1","pict":"1"}' >_sources/generated.json
    cp _sources/generated.json "$FETCHED"

    stub nvfetcher <<'EOF'
cp "$FETCHED" _sources/generated.json
EOF
    # $FAIL_PKG の更新だけ失敗させる。
    export FAIL_PKG=""
    stub nix-update <<'EOF'
echo "PYTHONPATH=${PYTHONPATH-unset}" >>"$CALLS"
[ "${*: -1}" != "$FAIL_PKG" ]
EOF
    stub nix </dev/null
}

# sources <{"ソース名":"version"} の JSON>   generated.json の形に変換する。
sources() {
    jq 'map_values({version: .})' <<<"$1"
}

update_packages() {
    run --separate-stderr bash "$BATS_TEST_DIRNAME/update-packages.sh"
}

updated_packages() {
    sed -n 's/^nix-update --flake --version=skip //p' "$CALLS" | sort | paste -sd' ' -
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
    sources '{"secretlint":"2","roots":"1","pict":"1"}' >"$FETCHED"
    mkdir sub
    cd sub
    update_packages
    [ "$status" -eq 0 ]
    [ "$(updated_packages)" = "secretlint" ]
}

@test "更新が無ければ nix-update を呼ばず、nix fmt は実行する" {
    update_packages
    [ "$status" -eq 0 ]
    [[ "$output" == *"hash 再計算が必要な更新はありません"* ]]
    [ "$(cat "$CALLS")" = "$(printf 'nvfetcher \nnix fmt')" ]
}

@test "version が変わった hash 持ちパッケージだけ nix-update にかける" {
    sources '{"secretlint":"2","roots":"1","pict":"2"}' >"$FETCHED"
    update_packages
    [ "$status" -eq 0 ]
    [ "$(updated_packages)" = "secretlint" ]
}

@test "hash を持たないソースだけの更新は、名前を示して nix-update を省く" {
    sources '{"secretlint":"1","roots":"1","pict":"2"}' >"$FETCHED"
    update_packages
    [ "$status" -eq 0 ]
    [ -z "$(updated_packages)" ]
    [[ "$output" == *"更新はあったが hash を持たないソース:"*"  - pict"* ]]
}

@test "追加されたソースは対象になり、削除されたソースは対象外になる" {
    sources '{"secretlint":"1","laminate":"1","pict":"1"}' >"$FETCHED"
    update_packages
    [ "$status" -eq 0 ]
    [ "$(updated_packages)" = "laminate" ]
}

@test "generated.json が無い初回は hash 持ちパッケージを全て対象にする" {
    rm _sources/generated.json
    update_packages
    [ "$status" -eq 0 ]
    [ "$(updated_packages)" = "roots secretlint" ]
}

@test "nix-update が一部失敗しても残りを続け、失敗したパッケージを警告する" {
    sources '{"secretlint":"2","roots":"2","pict":"1"}' >"$FETCHED"
    # 対象は名前順に処理されるので、先頭の roots を失敗させる。
    FAIL_PKG=roots
    update_packages
    [ "$status" -eq 0 ]
    [ "$(updated_packages)" = "roots secretlint" ]
    [[ "$stderr" == *"nix-update が失敗しました"*"  - roots"* ]]
    [[ "$stderr" != *"- secretlint"* ]]
    grep -qx 'nix fmt' "$CALLS"
}

@test "nvfetcher が失敗したら後続を実行せずに失敗する" {
    stub nvfetcher <<'EOF'
exit 1
EOF
    update_packages
    [ "$status" -ne 0 ]
    [ "$(cat "$CALLS")" = "nvfetcher " ]
}

@test "nix fmt が失敗したら失敗する" {
    stub nix <<'EOF'
exit 1
EOF
    update_packages
    [ "$status" -ne 0 ]
}

@test "devShell 由来の PYTHONPATH を nix-update に引き継がない" {
    sources '{"secretlint":"2","roots":"1","pict":"1"}' >"$FETCHED"
    PYTHONPATH=/devshell update_packages
    [ "$status" -eq 0 ]
    grep -qx 'PYTHONPATH=unset' "$CALLS"
}

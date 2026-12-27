# shellcheck shell=bash
# bats 共通ヘルパー。外部コマンドをスタブに差し替え、呼び出しを記録する。

setup_stubs() {
    export STUB_BIN="$BATS_TEST_TMPDIR/bin"
    export CALLS="$BATS_TEST_TMPDIR/calls"
    mkdir -p "$STUB_BIN"
    : >"$CALLS"
    PATH="$STUB_BIN:$PATH"
}

# stub <コマンド名>   本体は stdin から読む。
# nix の sandbox には /usr/bin/env が無いため、実行中の bash を shebang に使う。
stub() {
    {
        echo "#!$BASH"
        # スタブの実行時に展開させる。
        # shellcheck disable=SC2016
        printf 'echo "%s $*" >>"$CALLS"\n' "$1"
        cat
    } >"$STUB_BIN/$1"
    chmod +x "$STUB_BIN/$1"
}

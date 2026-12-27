#!/usr/bin/env bats
# curl と nix をスタブに差し替え、ci-matrix.sh の振る舞いを確かめる。
# ビルド対象の判定そのものは lib/ci-matrix_test.nix が担う。

bats_require_minimum_version 1.5.0
load ../test_helper

setup() {
    setup_stubs
    unset CACHIX_CACHE
    export CI_MATRIX_FLAKE="/flake"
    export CI_MATRIX_SYSTEM="x86_64-linux"
    export CI_MATRIX_NARINFO_HASHES='{"a":["h1"],"b":["h2","h3"]}'

    # $PRESENT に含まれるハッシュだけ 200 を返す。
    export PRESENT=""
    stub curl <<'EOF'
url="${*: -1}"
hash="${url##*/}"
case " $PRESENT " in
*" ${hash%.narinfo} "*) printf 200 ;;
*) printf 404 ;;
esac
EOF

    # --apply に渡された式から payload を取り出して記録する。
    export PAYLOAD="$BATS_TEST_TMPDIR/payload.json"
    stub nix <<'EOF'
expr="${*: -1}"
expr="${expr#"f: f ''"}"
printf '%s' "${expr%"''"}" >"$PAYLOAD"
echo '[{"package":"b"}]'
EOF
}

ci_matrix() {
    run --separate-stderr bash "$BATS_TEST_DIRNAME/ci-matrix.sh" "$@"
}

@test "os を渡さなければ使い方を示して失敗する" {
    ci_matrix
    [ "$status" -ne 0 ]
    [[ "$stderr" == *"usage: ci-matrix <os>"* ]]
    [ ! -s "$CALLS" ]
}

@test "stdout には nix eval の結果だけを出し、未登録ハッシュは stderr に出す" {
    PRESENT="h1 h2"
    ci_matrix ubuntu-latest
    [ "$status" -eq 0 ]
    [ "$output" = '[{"package":"b"}]' ]
    [ "$stderr" = "missing h3" ]
}

@test "登録済みハッシュ・system・os を payload として渡す" {
    PRESENT="h1 h2"
    ci_matrix ubuntu-latest
    [ "$status" -eq 0 ]
    jq -e '. == {
        narinfoHashes: {a: ["h1"], b: ["h2", "h3"]},
        presentHashes: ["h1", "h2"],
        system: "x86_64-linux",
        os: "ubuntu-latest"
    }' "$PAYLOAD"
}

@test "対象 system の computeFragmentFromJSON を評価する" {
    ci_matrix ubuntu-latest
    [ "$status" -eq 0 ]
    grep -qF "nix eval --json /flake#legacyPackages.x86_64-linux.lib.ci-matrix.computeFragmentFromJSON --apply" "$CALLS"
}

@test "登録済みハッシュが無ければ presentHashes は空配列になる" {
    ci_matrix ubuntu-latest
    [ "$status" -eq 0 ]
    jq -e '.presentHashes == []' "$PAYLOAD"
}

@test "対象パッケージが無ければ curl を呼ばない" {
    CI_MATRIX_NARINFO_HASHES='{}'
    ci_matrix ubuntu-latest
    [ "$status" -eq 0 ]
    run ! grep -q '^curl ' "$CALLS"
    jq -e '.narinfoHashes == {} and .presentHashes == []' "$PAYLOAD"
}

@test "複数パッケージが共有するハッシュは 1 回だけ問い合わせる" {
    CI_MATRIX_NARINFO_HASHES='{"a":["h1"],"b":["h1"]}'
    ci_matrix ubuntu-latest
    [ "$status" -eq 0 ]
    [ "$(grep -c '^curl ' "$CALLS")" -eq 1 ]
}

@test "問い合わせ先は既定で yasunori0418 の cachix" {
    ci_matrix ubuntu-latest
    [ "$status" -eq 0 ]
    grep -qF "https://yasunori0418.cachix.org/h1.narinfo" "$CALLS"
}

@test "CACHIX_CACHE で問い合わせ先を変えられる" {
    CACHIX_CACHE=other ci_matrix ubuntu-latest
    [ "$status" -eq 0 ]
    grep -qF "https://other.cachix.org/h1.narinfo" "$CALLS"
    run ! grep -qF "yasunori0418.cachix.org" "$CALLS"
}

@test "curl 自体が失敗したら未登録とみなさず中断する" {
    stub curl <<'EOF'
printf 000
exit 6
EOF
    ci_matrix ubuntu-latest
    [ "$status" -ne 0 ]
    [ -z "$output" ]
    run ! grep -q '^nix ' "$CALLS"
}

@test "nix eval が失敗したら失敗する" {
    stub nix <<'EOF'
exit 1
EOF
    ci_matrix ubuntu-latest
    [ "$status" -ne 0 ]
}

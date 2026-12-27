# shellcheck shell=bash
# キャッシュ未登録のパッケージだけを含む matrix フラグメントを stdout に出力する。
# ログは stderr に出すため stdout は JSON のみ。
#
# 使い方: ci-matrix <os>   （system は app がビルドされた環境に固定）
#
# default.nix の runtimeEnv が次の環境変数を渡す:
#   CI_MATRIX_FLAKE          computeFragmentFromJSON を参照する flake
#   CI_MATRIX_SYSTEM         対象の system
#   CI_MATRIX_NARINFO_HASHES パッケージ名 -> narinfo ハッシュ一覧の JSON
set -euo pipefail

os="${1:?usage: ci-matrix <os>}"
system="$CI_MATRIX_SYSTEM"
hashes="$CI_MATRIX_NARINFO_HASHES"
cache="${CACHIX_CACHE:-yasunori0418}"

# 不純なネットワーク I/O のみ shell が担当：
# 全ユニークハッシュについて narinfo の有無を確認する。
present=()
while read -r hash; do
    code="$(curl -s -o /dev/null -w '%{http_code}' \
        "https://${cache}.cachix.org/${hash}.narinfo")"
    if [ "$code" = "200" ]; then
        present+=("$hash")
    else
        echo "missing $hash" >&2
    fi
done < <(jq -r '[.[][]] | unique | .[]' <<<"$hashes")
present_json="$(printf '%s\n' "${present[@]:-}" |
    jq -R -s 'split("\n") | map(select(length > 0))')"

# 判定・matrix 生成は lib の純粋関数に委譲。curl 結果を含む入力を
# JSON 文字列にし、JSON 文字列を受け取る computeFragmentFromJSON へ渡す。
# jq フィルタの $ は jq の変数で、シェルに展開させない意図。
# shellcheck disable=SC2016
payload="$(jq -c -n \
    --argjson narinfoHashes "$hashes" \
    --argjson presentHashes "$present_json" \
    --arg system "$system" \
    --arg os "$os" \
    '{ narinfoHashes: $narinfoHashes, presentHashes: $presentHashes, system: $system, os: $os }')"

# 判定は flake の lib 属性を参照して評価する。flake 属性アクセスは
# pure 評価で許可されるため --impure 不要で、pkgs も flake 側が供給する。
# payload は nix の複数行文字列（2連シングルクォート）として渡す。
nix eval --json \
    "${CI_MATRIX_FLAKE}#legacyPackages.${system}.lib.ci-matrix.computeFragmentFromJSON" \
    --apply "f: f ''$payload''"

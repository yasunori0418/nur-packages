# narinfo が未登録のパッケージだけを含む matrix フラグメント
# （[{package,system,os}]）を stdout に出力する app。
#
# 役割分担:
#   - 不純なネットワーク I/O（各 narinfo の有無を curl で確認）だけを ci-matrix.sh が担当。
#   - 「どのパッケージをビルド対象にするか」「matrix エントリの生成」という
#     判定ロジックは lib.ci-matrix.computeFragment（純粋関数・nix-unit で
#     テスト可能）に委譲する。curl の結果を引数として渡すことで関数を純粋に保つ。
{ self, ... }:
{
  perSystem =
    {
      config,
      pkgs,
      system,
      ...
    }:
    let
      ciLib = import ../../lib/ci-matrix.nix pkgs;
      # narinfo ハッシュ（= ストアパス basename の先頭 32 文字）を lib 関数で算出。
      # preferLocalBuild のパッケージは cachix へ push しないため対象から外す。
      #
      # 「この app が動く system（= ネイティブ）」の config.packages だけを純粋に
      # 評価して baked する。foreign system を評価しないため他アーキテクチャの
      # IFD（apple-sdk/llvm 等）を誘発せず、エミュレーションによる長時間化が
      # 起きない。各 plan ジョブはネイティブランナーで動くので baked される
      # system はランナーの system と一致する。
      # unsafeDiscardStringContext で string-context を捨て、app のビルドが
      # 全パッケージのビルドを誘発しないようにする。
      narinfoHashes = ciLib.narinfoHashes (ciLib.cacheablePackages config.packages);
      ci-matrix = pkgs.writeShellApplication {
        name = "ci-matrix";
        runtimeInputs = with pkgs; [
          jq
          curl
        ];
        runtimeEnv = {
          CI_MATRIX_FLAKE = "${self}";
          CI_MATRIX_SYSTEM = system;
          CI_MATRIX_NARINFO_HASHES = builtins.toJSON narinfoHashes;
        };
        # runtimeEnv の JSON に含まれる二重引用符への誤検知なので除外する。
        excludeShellChecks = [
          "SC2089"
          "SC2090"
        ];
        text = builtins.readFile ./ci-matrix.sh;
      };
    in
    {
      apps.ci-matrix = {
        type = "app";
        program = "${ci-matrix}/bin/ci-matrix";
        meta.description = "Emit a GitHub Actions build matrix, skipping packages already on the cachix cache";
      };
    };
}

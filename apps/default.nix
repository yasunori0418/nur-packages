{
  imports = [
    ./ci-matrix
    ./update-packages
  ];

  perSystem =
    { pkgs, ... }:
    {
      # 各 app のシェルスクリプトの振る舞いを、外部コマンドをスタブにして確かめる。
      checks.bats =
        pkgs.runCommand "bats-check"
          {
            nativeBuildInputs = with pkgs; [
              bats
              git
              jq
            ];
          }
          ''
            bats --recursive ${./.}
            touch $out
          '';
    };
}

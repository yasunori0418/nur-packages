# AGENTS.md

個人用NUR（Nix User Repository）。カスタムNixパッケージとライブラリ関数を flake で提供する。

## ディレクトリ構造

- `default.nix` - 公開するパッケージの一覧。`pkgs/` に置くだけでは公開されない（`pkgs/vim` と `pkgs/neovim` は登録をコメントアウト中）
- `pkgs/` - パッケージ定義
- `apps/` - flakeのapp定義（シェルスクリプトとbatsテスト付き）
- `lib/` - カスタムNixライブラリ関数（テストファイル付き）。`legacyPackages.<system>.lib` から参照する
- `modules/`・`overlays/` - 雛形のみで中身は空
- `scripts/` - CIから呼ぶスクリプト
- `.tack/` - flake の依存の定義（`pins.toml`）と固定したリビジョン（`pins.lock.json`）
- `_sources/` - nvfetcherによる自動生成ソース情報。手で編集せず、`nvfetcher.toml` を変更して再生成する

## 主要コマンド

- `nix flake check` - nix-unit・bats・treefmt のチェックを実行。treefmt は CI で実行していないため、push 前に手元で通す
- `nix build .#<package-name>` - パッケージビルド
- `nix fmt` - コードフォーマットとリント
- `nix run .#update-packages` - 上流ソースと、変更があったパッケージの hash を更新

## 依存の管理（tack）

flake の依存は [tack](https://github.com/manic-systems/tack) で固定する。`flake.nix` に `inputs` は無く、`flake.lock` も置かない。`tack` は `nix develop` で使える。

- 追加: `.tack/pins.toml` に書き、`tack update <name>` を実行する
- 更新: `tack update <name>`。全体は `tack update` で、毎週月曜に `update-tack-pins.yml` が実行して PR を作る
- tack 本体の更新: CLI は nixpkgs のものを使うため、`nixpkgs` の更新で版が上がる。`update-tack-pins.yml` は、更新後の CLI で `.tack/default.nix` も作り直す。手元で更新して `tack` が `resolver ... is out of date` と警告したら、開発シェルに入り直して `tack init --resolver` を実行し、`.tack/default.nix` を CLI と同じ版に揃える。`.tack/default.nix` は生成物なので手で編集しない
- 上流の開発依存は `[omit_inputs]` で除外する。上流が `imports` で評価するものは除外すると壊れる
- nix-unit の check は sandbox 内で pin を取得するため、`nix-unit.allowNetwork` でネットワークを許可している
- 利用側から依存を差し替えられるのは、利用側も tack を使う場合だけ。flake の `inputs.nur-packages.inputs.<name>.follows` は警告が出て無視される
- 利用側から 2 段以上深い `follows`（`nur-packages.inputs.vim-overlay.inputs.nixpkgs` など）は指定できない

## パッケージの追加

1. `pkgs/<name>/default.nix` を作り、`default.nix` に登録する。flake は git 管理下のファイルしか見ないため、新規ファイルは `git add` してから評価する
2. 上流を nvfetcher で追う場合は `nvfetcher.toml` に追加し、`sources.<name>` から `version` と `src` を受け取る
3. `vendorHash`・`npmDepsHash`・`pnpmDeps.hash` を持つ場合は、`apps/update-packages/update-packages.sh` の `HASH_PKGS` にも追加する
4. 配布バイナリを展開するだけの場合は `preferLocalBuild = true` を付け、cachix への push から外す

`kotlin-lsp` は nvfetcher ではなく Renovate が version を更新し、hash は `kotlin-lsp Hash` ワークフローが更新する。

## テスト

- `lib/` の関数は `lib/<name>_test.nix` に nix-unit のテストを書き、`lib/default_test.nix` に登録する
- `apps/` のスクリプトは同じディレクトリの `.bats` に、外部コマンドをスタブにしたテストを書く

## GitHub Actions

- action の依存は `.github/workflows/actions.lock` で管理する。`uses:` を変更したら `gh actions-lock` で再生成し、`gh actions-lock --verify` を通す
- リポジトリ内の composite action は `$/.github/actions/<name>` で参照する（`./` では lock の対象にならない）
- cachix への push は `cachix-push.yml` が行う。`main` への push では linux と macos を matrix で並列に、手動実行では選んだ OS だけを実行する。ランナーの確保を減らすため、キャッシュ未登録のパッケージは OS ごとに 1 つのジョブでまとめてビルドする

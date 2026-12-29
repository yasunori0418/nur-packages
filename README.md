# nur-packages

[![Test](https://github.com/yasunori0418/nur-packages/actions/workflows/test.yml/badge.svg?branch=main)](https://github.com/yasunori0418/nur-packages/actions/workflows/test.yml)
[![Cachix Push](https://github.com/yasunori0418/nur-packages/actions/workflows/cachix-push.yml/badge.svg?branch=main)](https://github.com/yasunori0418/nur-packages/actions/workflows/cachix-push.yml)
[![Cachix Cache](https://img.shields.io/badge/cachix-yasunori0418-blue.svg)](https://yasunori0418.cachix.org)

[NUR](https://github.com/nix-community/NUR) のテンプレートを元にした、個人用の Nix パッケージリポジトリです。flake から利用します。

## パッケージ

| 名前                                                         | 説明                                                                                                      |
| ------------------------------------------------------------ | --------------------------------------------------------------------------------------------------------- |
| [`deno`](https://deno.land/)                                 | JavaScript / TypeScript ランタイム（[deno-overlay](https://github.com/haruki7049/deno-overlay) の最新版） |
| [`k1Low-deck`](https://github.com/k1LoW/deck)                | Markdown から Google スライドを作るツール（コマンド名は `deck`）                                          |
| [`kotlin-lsp`](https://github.com/Kotlin/kotlin-lsp)         | JetBrains 製の Kotlin Language Server                                                                     |
| [`laminate`](https://github.com/Songmu/laminate)             | 外部の画像生成コマンドを呼び出し、テキストやコードを画像に変換するツール                                  |
| [`pict`](https://github.com/microsoft/pict)                  | ペアワイズ法によるテストケース生成ツール（日本語の処理を直すパッチを適用）                                |
| [`roots`](https://github.com/k1LoW/roots)                    | モノレポなどにある複数のルートディレクトリを探すツール                                                    |
| [`safe-chain`](https://github.com/AikidoSec/safe-chain)      | パッケージマネージャーをラップし、インストール前にマルウェアを検出するツール                              |
| [`sara`](https://github.com/cledouarec/sara)                 | アーキテクチャ文書と要件をナレッジグラフとして管理するツール                                              |
| [`secretlint`](https://github.com/secretlint/secretlint)     | 認証情報のコミットを防ぐリンター                                                                          |
| [`vim-overlay`](https://github.com/kawarimidoll/vim-overlay) | cscope / Lua / Python 3 / Ruby / sodium を有効にした最新の Vim                                            |
| [`worktrunk`](https://github.com/max-sixty/worktrunk)        | git worktree 管理 CLI（コマンド名は `wt`）                                                                |
| [`xremap-wlroots`](https://github.com/xremap/nix-flake)      | wlroots 向けの xremap（Linux のみ）                                                                       |

対応 system は `x86_64-linux`・`aarch64-linux`・`aarch64-darwin` です。

## 使い方

インストールせずに実行する場合は、次のコマンドを使います。

```console
nix run github:yasunori0418/nur-packages#roots -- --help
```

flake の input には次のように追加します。

```nix
{
  inputs.nur-packages.url = "github:yasunori0418/nur-packages";
}
```

NixOS や home-manager のモジュールからは、次のように参照します。`inputs` は `specialArgs` / `extraSpecialArgs` で渡しておきます。

```nix
{ inputs, pkgs, ... }:
{
  environment.systemPackages = [
    inputs.nur-packages.packages.${pkgs.stdenv.hostPlatform.system}.roots
  ];
}
```

home-manager では `environment.systemPackages` を `home.packages` に読み替えてください。

## バイナリキャッシュ

`x86_64-linux` と `aarch64-darwin` のビルド結果を [Cachix](https://yasunori0418.cachix.org) で配布しています。`aarch64-linux` と、配布バイナリを展開するだけの `kotlin-lsp` は対象外です。

```nix
{
  nix.settings = {
    extra-substituters = [ "https://yasunori0418.cachix.org" ];
    extra-trusted-public-keys = [
      "yasunori0418.cachix.org-1:mC1j+M5A6063OHaOB5bH2nS0BiCW/BJsSRiOWjLeV9o="
    ];
  };
}
```

依存を `follows` で差し替えられるのは、利用側も [tack](https://github.com/manic-systems/tack) で依存を管理している場合だけです。flake の `inputs.nur-packages.inputs.nixpkgs.follows` は、警告が出て無視されます。

tack で `nixpkgs` を差し替えると、ストアパスが変わってキャッシュを利用できなくなることがあります。差し替えられるのは直下の依存だけで、`inputs.nur-packages.inputs.vim-overlay.inputs.nixpkgs` のような 2 段以上深い指定はできません。

## 開発

`nix develop` で開発シェルに入ります。direnv を使う場合は `example.envrc` を `.envrc` にコピーしてください。

| コマンド                     | 内容                                                         |
| ---------------------------- | ------------------------------------------------------------ |
| `nix build .#<package-name>` | パッケージをビルドする                                       |
| `nix flake check`            | nix-unit・bats・treefmt のチェックを実行する                 |
| `nix fmt`                    | フォーマットとリントを実行する                               |
| `nix run .#update-packages`  | 上流ソースと各パッケージの hash を更新する（コミットは手動） |
| `tack update`                | flake の依存を更新する（開発シェル内で実行）                 |

flake の依存とパッケージのソースは、`flake.lock` ではなく [tack](https://github.com/manic-systems/tack) で固定しています。定義は `.tack/pins.toml`、リビジョンは `.tack/pins.lock.json` にあります。

## ライセンス

このリポジトリは [MIT License](./LICENSE) です。各パッケージのライセンスはそれぞれの上流に従います。

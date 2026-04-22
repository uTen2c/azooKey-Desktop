# Nix でインストールする

macOS の IME は `~/Library/Input Methods/` にコピーで配置する必要があり、
symlink では登録できません。このため flake は「CI で署名 & notarize された
`.app` を GitHub Release から fetch → home-manager activation で実コピー」
という形式をとっています。

## 前提

- Nix (flakes 有効)
- home-manager もしくは nix-darwin

## リリースが存在する場合のインストール手順

`flake.nix` の例:

```nix
{
  inputs.azookey-desktop.url = "github:uTen2c/azooKey-Desktop";
  inputs.home-manager.url   = "github:nix-community/home-manager";
  inputs.nixpkgs.url        = "github:NixOS/nixpkgs/nixpkgs-unstable";

  outputs = { self, nixpkgs, home-manager, azookey-desktop, ... }: {
    homeConfigurations."you@mac" = home-manager.lib.homeManagerConfiguration {
      pkgs = nixpkgs.legacyPackages.aarch64-darwin;
      modules = [
        azookey-desktop.homeManagerModules.default
        {
          programs.azookey-desktop.enable = true;
        }
      ];
    };
  };
}
```

`home-manager switch` すると:
1. Release 済みの `azooKeyMac-<version>.zip` を fetch
2. `~/Library/Input Methods/azooKeyMac.app` に実コピー
3. `pkill azooKeyMac` で再起動 (IME 再ロード)

初回は macOS の **システム設定 → キーボード → 入力ソース → +** で
`azooKey (日本語)` / `azooKey (English)` を追加してください (これは自動化できません)。

## リリース側 (メンテナ用)

### 事前セットアップ (一度だけ)

Apple Developer Program に加入していることが前提。

1. **Developer ID Application 証明書**を Keychain Access でエクスポート
   - ファイル形式: `.p12`
   - 強めのパスワードを設定
2. **App 専用パスワード**を https://appleid.apple.com で発行 (notarize 用)
3. GitHub Repository Settings → Secrets and variables → Actions に以下を登録:
   - `MACOS_DEVELOPER_ID_APPLICATION_CERT` — `.p12` を `base64 -i cert.p12` した文字列
   - `MACOS_DEVELOPER_ID_APPLICATION_CERT_PWD` — `.p12` のパスワード
   - `KEYCHAIN_PASSWORD` — CI 内で作る一時キーチェーンのパスワード (任意)
   - `APPLE_ID` — Apple ID のメールアドレス
   - `APPLE_APP_SPECIFIC_PASSWORD` — 上で発行した App 専用パスワード
   - `APPLE_TEAM_ID` — Apple Developer のチーム ID (10 文字、例: `XYH4QKEH73`)

### リリースの作り方

```
git tag v0.0.1
git push origin v0.0.1
```

タグ push をトリガーに `.github/workflows/release.yml` が:
1. 署名付きで archive & export
2. notarize + staple
3. `azooKeyMac-<version>.zip` を Release に添付

### flake.nix の更新

新しいリリースが出たら `flake.nix` の末尾付近:

```nix
releaseVersion = "0.0.1";
releaseHash = "sha256-...";
```

の 2 つを更新します。`hash` は:

```
nix-prefetch-url --unpack \
  https://github.com/uTen2c/azooKey-Desktop/releases/download/v0.0.1/azooKeyMac-0.0.1.zip
```

で取得できるので、`sha256-` プレフィックスを付けて `nix hash to-sri --type sha256 <hash>` で SRI 形式に変換して埋めます。

## なぜ「fetch して配置」方式?

- Nix の純粋ビルドで Xcode は扱えない (nixpkgs に Xcode は無い)
- IME の署名は Apple Developer Team に紐づき、キーチェーン操作が必要で純粋化不能
- 結果: CI で一度だけ署名 → リリース → Nix 側は不変なバイナリを配置するだけ、という分担に

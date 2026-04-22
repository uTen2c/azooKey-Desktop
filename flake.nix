{
  description = "azooKey-Desktop (uTen2c fork) — Japanese input method for macOS";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixpkgs-unstable";
  };

  outputs = { self, nixpkgs, ... }:
    let
      supportedSystems = [ "aarch64-darwin" "x86_64-darwin" ];
      forAllSystems = nixpkgs.lib.genAttrs supportedSystems;

      # TODO: CI でリリースを作成したら ここを更新する
      # 新しいタグを push したら:
      #   1. リリース assets の azooKeyMac-<version>.zip を置き換え
      #   2. 下の version を更新
      #   3. nix-prefetch-url --unpack <url> でハッシュ取得して hash を更新
      releaseVersion = "0.0.1";
      releaseHash = "sha256-AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=";
    in
    {
      packages = forAllSystems (system:
        let pkgs = nixpkgs.legacyPackages.${system}; in
        rec {
          default = azookey-desktop;

          # GitHub Release に上がった署名 & notarize 済みの .app を取得して
          # $out/Applications/azooKeyMac.app に配置するだけの不変パッケージ
          azookey-desktop = pkgs.stdenvNoCC.mkDerivation {
            pname = "azookey-desktop";
            version = releaseVersion;

            src = pkgs.fetchzip {
              url = "https://github.com/uTen2c/azooKey-Desktop/releases/download/v${releaseVersion}/azooKeyMac-${releaseVersion}.zip";
              hash = releaseHash;
            };

            dontConfigure = true;
            dontBuild = true;
            dontFixup = true;

            installPhase = ''
              runHook preInstall
              mkdir -p $out/Applications
              cp -R azooKeyMac.app $out/Applications/
              runHook postInstall
            '';

            meta = with pkgs.lib; {
              description = "azooKey Japanese input method for macOS (uTen2c fork)";
              homepage = "https://github.com/uTen2c/azooKey-Desktop";
              license = licenses.mit;
              platforms = supportedSystems;
            };
          };
        });

      # home-manager モジュール
      # macOS の IME は symlink では登録できないので activation で実コピーする
      homeManagerModules.default = { config, lib, pkgs, ... }:
        let
          cfg = config.programs.azookey-desktop;
          pkg = cfg.package;
        in
        {
          options.programs.azookey-desktop = {
            enable = lib.mkEnableOption "azooKey input method";
            package = lib.mkOption {
              type = lib.types.package;
              default = self.packages.${pkgs.system}.azookey-desktop;
              description = "azooKey package to install.";
            };
            restartOnSwitch = lib.mkOption {
              type = lib.types.bool;
              default = true;
              description = "home-manager switch 後に azooKeyMac を再起動する";
            };
          };

          config = lib.mkIf cfg.enable {
            home.activation.azookeyDesktop = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
              src=${pkg}/Applications/azooKeyMac.app
              dest="$HOME/Library/Input Methods/azooKeyMac.app"

              mkdir -p "$HOME/Library/Input Methods"

              if [ ! -e "$dest" ] || ! /usr/bin/diff -rq "$src" "$dest" > /dev/null 2>&1; then
                $DRY_RUN_CMD /bin/rm -rf "$dest"
                $DRY_RUN_CMD /bin/cp -R "$src" "$dest"
                ${lib.optionalString cfg.restartOnSwitch ''
                  $DRY_RUN_CMD /usr/bin/pkill azooKeyMac || true
                ''}
              fi
            '';
          };
        };
    };
}

{
  description = "Space Battles, test flight one: an audio space combat game";

  # Same nixpkgs as Chase's desktop (2026-12-08), so Godot comes ready-built.
  inputs.nixpkgs.url = "github:NixOS/nixpkgs/4d32be5ef474bfdd57d7074c70e61e1f029b62af";

  outputs = { self, nixpkgs }:
    let
      system = "x86_64-linux";
      pkgs = nixpkgs.legacyPackages.${system};

      # godot-steam-audio 0.3.1 (MIT) with Valve's Steam Audio library
      # (Apache 2.0). Same file and checksum as tools/get-steam-audio.sh.
      steamAudioZip = pkgs.fetchurl {
        url = "https://github.com/stechyo/godot-steam-audio/releases/download/0.3.1/godot-steam-audio-v0.3.1.zip";
        hash = "sha256-usWzeOOpUIWVUjBfWcypjCsKd4jlEA7BeZR7Yt9dRM4=";
      };

      game = pkgs.stdenv.mkDerivation {
        pname = "space-battles";
        version = "0.1-test-flight-one";
        src = ./.;
        nativeBuildInputs = [ pkgs.godot pkgs.unzip pkgs.makeWrapper pkgs.autoPatchelfHook ];
        buildInputs = [ pkgs.stdenv.cc.cc.lib ];
        dontStrip = true;
        buildPhase = ''
          runHook preBuild
          export HOME=$TMPDIR/home XDG_CONFIG_HOME=$TMPDIR/home/.config XDG_DATA_HOME=$TMPDIR/home/.local/share XDG_CACHE_HOME=$TMPDIR/home/.cache
          mkdir -p $HOME
          bash tools/get-steam-audio.sh ${steamAudioZip}
          # The first import of a project with the Steam Audio extension ends
          # in a crash of the editor after the import is done; the second is clean.
          godot --headless --path game --import > import1.log 2>&1 || true
          godot --headless --path game --import > import2.log 2>&1 || { cat import2.log; exit 1; }
          test -f game/.godot/extension_list.cfg
          runHook postBuild
        '';
        installPhase = ''
          runHook preInstall
          mkdir -p $out/share/space-battles $out/bin
          cp -r game/. $out/share/space-battles/
          makeWrapper ${pkgs.godot}/bin/godot $out/bin/space-battles \
            --add-flags "--path $out/share/space-battles"
          runHook postInstall
        '';
        meta.mainProgram = "space-battles";
      };
    in {
      packages.${system}.default = game;
      apps.${system}.default = {
        type = "app";
        program = "${game}/bin/space-battles";
      };
    };
}

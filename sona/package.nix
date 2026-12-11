# Space Battles: an audio space combat game, for Sona and any NixOS.
# Built with Sona's own Godot. The 3D sound is godot-steam-audio 0.3.1
# (MIT) with Valve's Steam Audio library (Apache 2.0), fetched here with
# its checksum. Sona builds it with:
#     pkgs.callPackage "${space-battles}/sona/package.nix" { }
{ lib, stdenv, godot, fetchurl, unzip, makeWrapper, autoPatchelfHook }:

let
  steamAudioZip = fetchurl {
    url = "https://github.com/stechyo/godot-steam-audio/releases/download/0.3.1/godot-steam-audio-v0.3.1.zip";
    hash = "sha256-usWzeOOpUIWVUjBfWcypjCsKd4jlEA7BeZR7Yt9dRM4=";
  };
in
stdenv.mkDerivation {
  pname = "space-battles";
  version = "0.3";
  src = ./..;

  nativeBuildInputs = [ godot unzip makeWrapper autoPatchelfHook ];
  buildInputs = [ stdenv.cc.cc.lib ];
  dontStrip = true;

  buildPhase = ''
    runHook preBuild
    export HOME=$TMPDIR/home XDG_CONFIG_HOME=$TMPDIR/home/.config XDG_DATA_HOME=$TMPDIR/home/.local/share XDG_CACHE_HOME=$TMPDIR/home/.cache
    mkdir -p $HOME
    bash tools/get-steam-audio.sh ${steamAudioZip}
    # The first import of a project with the Steam Audio extension ends in
    # a crash of the editor after the import is done; the second is clean.
    godot --headless --path game --import > import1.log 2>&1 || true
    godot --headless --path game --import > import2.log 2>&1 || { cat import2.log; exit 1; }
    test -f game/.godot/extension_list.cfg
    runHook postBuild
  '';

  installPhase = ''
    runHook preInstall
    mkdir -p $out/share/space-battles $out/bin
    cp -r game/. $out/share/space-battles/
    makeWrapper ${godot}/bin/godot $out/bin/space-battles \
      --add-flags "--path $out/share/space-battles"
    install -Dm644 sona/space-battles.desktop $out/share/applications/space-battles.desktop
    install -Dm644 CREDITS.txt $out/share/doc/space-battles/CREDITS.txt
    install -Dm644 README.txt $out/share/doc/space-battles/README.txt
    runHook postInstall
  '';

  meta = {
    description = "Audio space combat game: fly a fighter in 3D sound, with a controller or the keyboard";
    homepage = "https://github.com/chasecichorz/space-battles";
    license = lib.licenses.gpl3Plus;
    mainProgram = "space-battles";
    platforms = [ "x86_64-linux" ];
  };
}

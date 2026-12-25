# Words with Cristy & Marshall for Sona and other Linux systems,
# packaged with Nix. Uses the ready-built Linux version
# (WordsWithCristyAndMarshall-Linux.tar.gz, made with "nvgt -c -plinux word_fun.nvgt"), and
# gives it the libraries it needs. Speech goes to the running screen reader:
# Linda answers the Orca speak service the program uses, and so does Orca.
# With no screen reader running, it speaks through speech-dispatcher.
# Cristy and Marshall talk with Piper, natural neural voices that run on this
# computer (tools/voice_helper.py, from rhasspy/piper-voices). Cristy: the
# Kristin voice (LibriVox recordings, public domain). Marshall: the Joe voice
# (CC0, free for any use).
# For the Robot sound, or if Piper cannot start, eSpeak NG (espeak-ng).
{ lib, stdenv, fetchurl, makeWrapper, bundle ? null
, dbus, libarchive, libx11, libxext, libxcursor, libxi, libxrandr, libxfixes
, libxscrnsaver, libxrender, libxinerama, libxkbcommon, wayland, libGL
, libpulseaudio, alsa-lib, pipewire, speechd-minimal, udev, libdecor, espeak-ng
, piper-tts }:

let
  version = "2.3.0";
  voices = "https://huggingface.co/rhasspy/piper-voices/resolve/main/en/en_US";
  cristyModel = fetchurl { url = "${voices}/kristin/medium/en_US-kristin-medium.onnx"; hash = "sha256-WEmVf5Kcv3IMJY+EWGktYQP/8vDj07GcgllHS7BqGNQ="; };
  cristyConfig = fetchurl { url = "${voices}/kristin/medium/en_US-kristin-medium.onnx.json"; hash = "sha256-VoFCbUrq0iGV3nBTHu7t20ZJPPr/xXZLLqPbc0KLZRw="; };
  marshallModel = fetchurl { url = "${voices}/joe/medium/en_US-joe-medium.onnx"; hash = "sha256-q/S5mONARcvQDq8FDeLeYg+B3tbri4WiSwIqHCs/CNI="; };
  marshallConfig = fetchurl { url = "${voices}/joe/medium/en_US-joe-medium.onnx.json"; hash = "sha256-m5GmUgkP+opJ42Vpr6msyOrSs6IqlQ6ObKEZFPPoXVY="; };
  libs = [ dbus.lib libarchive.lib libx11 libxext libxcursor libxi libxrandr
    libxfixes libxscrnsaver libxrender libxinerama libxkbcommon wayland libGL
    libpulseaudio alsa-lib pipewire speechd-minimal udev.out libdecor ];
in stdenv.mkDerivation {
  pname = "word-fun";
  inherit version;
  src = if bundle != null then bundle else fetchurl {
    url = "https://github.com/sona-groop/words-with-cristy-and-marshall/releases/download/v${version}/WordsWithCristyAndMarshall-Linux.tar.gz";
    hash = "sha256-8aEHHHTdpecLSeGdgbWo3ZQavW+O53JFMQP0o9F68Mw=";
  };
  sourceRoot = ".";
  nativeBuildInputs = [ makeWrapper ];
  # The program keeps its script at the end of the program file: leave it whole.
  dontStrip = true;
  dontPatchELF = true;
  installPhase = ''
    runHook preInstall
    mkdir -p $out/share/word-fun $out/bin $out/share/applications
    cp -r WordsWithCristyAndMarshall sounds fonts README.txt $out/share/word-fun/
    chmod +x $out/share/word-fun/WordsWithCristyAndMarshall
    makeWrapper $out/share/word-fun/WordsWithCristyAndMarshall $out/bin/word-fun \
      --chdir $out/share/word-fun \
      --prefix LD_LIBRARY_PATH : ${lib.makeLibraryPath libs} \
      --suffix PATH : ${lib.makeBinPath [ espeak-ng ]}
    install -m644 ${./word-fun.desktop} $out/share/applications/word-fun.desktop
    # Natural voices: the helper runs with Piper's own Python and libraries
    # (the first three lines of Piper's program set them up).
    v=$out/share/word-fun/voices
    mkdir -p $out/libexec $v
    head -n 3 ${piper-tts}/bin/.piper-wrapped > $out/libexec/word-fun-voices
    grep -q site.addsitedir $out/libexec/word-fun-voices || { echo "Piper's program changed: update sona/package.nix"; exit 1; }
    cat ${../tools/voice_helper.py} >> $out/libexec/word-fun-voices
    chmod +x $out/libexec/word-fun-voices
    ln -s ${cristyModel} $v/cristy.onnx; ln -s ${cristyConfig} $v/cristy.onnx.json
    ln -s ${marshallModel} $v/marshall.onnx; ln -s ${marshallConfig} $v/marshall.onnx.json
    printf 'helper=%s\ncristy=%s\nmarshall=%s\n' $out/libexec/word-fun-voices $v/cristy.onnx $v/marshall.onnx > $out/share/word-fun/natural_voices.cfg
    runHook postInstall
  '';
  # Both voices really speak.
  doInstallCheck = true;
  installCheckPhase = ''
    $out/libexec/word-fun-voices --check $out/share/word-fun/voices/cristy.onnx $out/share/word-fun/voices/marshall.onnx
  '';
  meta = {
    description = "105 talking word games and puzzles from Pre-K to College, with Cristy and Marshall the robots";
    homepage = "https://github.com/jhdrummer3/words-with-cristy-and-marshall";
    license = lib.licenses.agpl3Plus;
    platforms = [ "x86_64-linux" ];
    mainProgram = "word-fun";
  };
}

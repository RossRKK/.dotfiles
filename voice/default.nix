# agent-voice: the voice mode of agentic chats, offline. whisper.cpp's server
# transcribes with large-v3-turbo and Piper speaks; recording and playback are
# PipeWire's on Linux, sox's CoreAudio ones on macOS. Pass a GPU build of whisper-cpp where the host has one.
{
  lib,
  stdenv,
  python3Packages,
  fetchurl,
  linkFarm,
  piper-tts,
  whisper-cpp,
  pipewire,
  sox,
  # A PipeWire source with the speakers' sound taken out (its echo-cancel module), to record
  # from so talking over the voice hushes it; null records the default source, muted while it speaks.
  echoCancelledSource ? null,
}:

let
  # A British voice.
  voice = linkFarm "piper-en_GB-cori-high" {
    "en_GB-cori-high.onnx" = fetchurl {
      url = "https://huggingface.co/rhasspy/piper-voices/resolve/main/en/en_GB/cori/high/en_GB-cori-high.onnx";
      hash = "sha256-RwtN1jTJj4pIUNdib/w9/JB3Riju72YFpt2PiPMKWQM=";
    };
    "en_GB-cori-high.onnx.json" = fetchurl {
      url = "https://huggingface.co/rhasspy/piper-voices/resolve/main/en/en_GB/cori/high/en_GB-cori-high.onnx.json";
      hash = "sha256-nn+1tWcWEsIvPIHL5Gwa6HsDGkYyvLUJ5Jna1vHirew=";
    };
  };
  model = fetchurl {
    url = "https://huggingface.co/ggerganov/whisper.cpp/resolve/main/ggml-large-v3-turbo.bin";
    hash = "sha256-H8cPd0046xaZk6w5Huo1fvR8iHV+9y7llDh5t+jivGk=";
  };
  record =
    if stdenv.hostPlatform.isLinux then
      "${pipewire}/bin/pw-record ${
        lib.optionalString (echoCancelledSource != null) "--target ${echoCancelledSource} "
      }--rate 16000 --channels 1 --format s16 -"
    else
      "${sox}/bin/sox -q -d -t raw -r 16000 -c 1 -b 16 -e signed-integer -";
  play =
    if stdenv.hostPlatform.isLinux then
      "${pipewire}/bin/pw-play --raw --rate {rate} --channels 1 --format s16 -"
    else
      "${sox}/bin/play -q -t raw -r {rate} -c 1 -b 16 -e signed-integer -";
in
python3Packages.buildPythonApplication {
  pname = "agent-voice";
  version = "0.1.0";
  pyproject = true;
  src = lib.cleanSource ./.;

  build-system = [ python3Packages.setuptools ];
  dependencies = [
    python3Packages.pysilero-vad
    (python3Packages.toPythonModule piper-tts)
  ];
  nativeCheckInputs = [ python3Packages.pytestCheckHook ];

  # The recorder is a command line; makeWrapperArgs would split it on its spaces.
  postFixup = ''
    wrapProgram $out/bin/agent-voice --add-flags ${
      lib.escapeShellArg (
        lib.escapeShellArgs [
          "--whisper-server"
          "${whisper-cpp}/bin/whisper-server"
          "--model"
          "${model}"
          "--record"
          record
          "--voice"
          "${voice}/en_GB-cori-high.onnx"
          "--play"
          play
          "--echo"
          (if echoCancelledSource != null then "cancelled" else "muted")
        ]
      )
    }
  '';

  meta.mainProgram = "agent-voice";
}

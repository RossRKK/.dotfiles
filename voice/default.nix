# agent-voice: the voice mode of agentic chats, offline. whisper.cpp's server
# transcribes with large-v3-turbo and Piper speaks; recording and playback are
# the sound server's (soundServer). Pass a GPU build of whisper-cpp where the host has one.
{
  lib,
  stdenv,
  python3Packages,
  fetchurl,
  linkFarm,
  piper-tts,
  whisper-cpp,
  pipewire,
  pulseaudio,
  sox,
  # What records and plays: "pipewire", "pulseaudio" (e.g. WSLg's, which has no PipeWire) or
  # "coreaudio" (macOS, through sox).
  soundServer ? if stdenv.hostPlatform.isDarwin then "coreaudio" else "pipewire",
  # A source with the speakers' sound taken out (the sound server's echo-cancel module), to record
  # from so talking over the voice hushes it; null records the default source, muted while it speaks.
  echoCancelledSource ? null,
}:

let
  # A northern English voice.
  voice = linkFarm "piper-en_GB-northern_english_male-medium" {
    "en_GB-northern_english_male-medium.onnx" = fetchurl {
      url = "https://huggingface.co/rhasspy/piper-voices/resolve/main/en/en_GB/northern_english_male/medium/en_GB-northern_english_male-medium.onnx";
      hash = "sha256-QRmdVXdsFCwVHgGM93vqgMpfAbe4NPgc14HfW3Ub8vs=";
    };
    "en_GB-northern_english_male-medium.onnx.json" = fetchurl {
      url = "https://huggingface.co/rhasspy/piper-voices/resolve/main/en/en_GB/northern_english_male/medium/en_GB-northern_english_male-medium.onnx.json";
      hash = "sha256-AVnUgWCSOOR+MRFEltAEuG17SdH5WoGt+25f91jZkBM=";
    };
  };
  model = fetchurl {
    url = "https://huggingface.co/ggerganov/whisper.cpp/resolve/main/ggml-large-v3-turbo.bin";
    hash = "sha256-H8cPd0046xaZk6w5Huo1fvR8iHV+9y7llDh5t+jivGk=";
  };
  ifEchoCancelled = lib.optionalString (echoCancelledSource != null);
  # Raw 16-bit mono PCM: the recorder writes it at 16 kHz to stdout, the player reads it at {rate} from stdin.
  sound = {
    pipewire = {
      record = "${pipewire}/bin/pw-record ${ifEchoCancelled "--target ${echoCancelledSource} "}--rate 16000 --channels 1 --format s16 -";
      play = "${pipewire}/bin/pw-play --raw --rate {rate} --channels 1 --format s16 -";
    };
    pulseaudio = {
      record = "${pulseaudio}/bin/parecord --raw ${ifEchoCancelled "--device ${echoCancelledSource} "}--rate 16000 --channels 1 --format s16le";
      play = "${pulseaudio}/bin/pacat --playback --raw --rate {rate} --channels 1 --format s16le";
    };
    coreaudio = {
      record = "${sox}/bin/sox -q -d -t raw -r 16000 -c 1 -b 16 -e signed-integer -";
      play = "${sox}/bin/play -q -t raw -r {rate} -c 1 -b 16 -e signed-integer -";
    };
  };
  inherit (sound.${soundServer} or (throw "agent-voice: soundServer is one of ${toString (lib.attrNames sound)}, not ${soundServer}")) record play;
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
          "${voice}/en_GB-northern_english_male-medium.onnx"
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

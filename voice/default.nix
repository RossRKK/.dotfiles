# agent-voice: the voice mode of agentic chats, offline. whisper.cpp's server
# transcribes with large-v3-turbo and Pocket TTS speaks on the CPU, recording and
# playing through PipeWire. Pass a GPU build of whisper-cpp where the host has one.
{
  lib,
  python3Packages,
  fetchurl,
  runCommand,
  writeText,
  whisper-cpp,
  pipewire,
}:

let
  # Pocket TTS's English model, the release without voice cloning, which needs no Hugging Face login.
  pocketTts = "https://huggingface.co/kyutai/pocket-tts-without-voice-cloning/resolve";
  ttsWeights = fetchurl {
    url = "${pocketTts}/d29db7978e464fb90cb3359ee0c69a273b9142cc/languages/english/model.safetensors";
    hash = "sha256-vpxrSHbT8wdAqCJd/KouQ9xK63U8FScnNb7ha7tKuwo=";
  };
  ttsTokenizer = fetchurl {
    url = "${pocketTts}/d29db7978e464fb90cb3359ee0c69a273b9142cc/languages/english/tokenizer.model";
    hash = "sha256-1GF2WuF5VmZ4yTCRxfpvKYTDG76ZC/GqYtksZNkbw/Y=";
  };
  # The package's config for that model, pointed at these files rather than downloading them.
  ttsConfig = runCommand "pocket-tts-english.yaml" { } ''
    sed -e 's|^weights_path: .*|weights_path: ${ttsWeights}|' \
      -e '/^weights_path_without_voice_cloning:/d' \
      -e 's|tokenizer_path: .*|tokenizer_path: ${ttsTokenizer}|' \
      ${python3Packages.pocket-tts}/${python3Packages.python.sitePackages}/pocket_tts/config/english.yaml > $out
    grep -q '^weights_path: ${ttsWeights}$' $out && grep -q 'tokenizer_path: ${ttsTokenizer}$' $out
  '';
  # Pocket TTS's Charles: VCTK's speaker p254.
  voice = fetchurl {
    url = "${pocketTts}/e041936c75475d350b405bc870bcf7c22da4e9e6/languages/english/embeddings/charles.safetensors";
    hash = "sha256-KZ7cIBgu7M+/lOMIYm8lnaT78znaqNWQUhjysXdGObg=";
  };
  model = fetchurl {
    url = "https://huggingface.co/ggerganov/whisper.cpp/resolve/main/ggml-large-v3-turbo.bin";
    hash = "sha256-H8cPd0046xaZk6w5Huo1fvR8iHV+9y7llDh5t+jivGk=";
  };
  # The default mic with whatever the default speakers play taken back out of it (WebRTC's AEC), in a
  # PipeWire instance of its own that the daemon runs only while listening, so other programs
  # (Discord, say) list the source only then.
  echoCancelledSource = "agent-voice-echo-cancel-source";
  echoCancel = writeText "agent-voice-echo-cancel.conf" ''
    context.properties = { log.level = 0 }
    context.spa-libs = {
      audio.convert.* = audioconvert/libspa-audioconvert
      support.* = support/libspa-support
    }
    context.modules = [
      { name = libpipewire-module-rt flags = [ ifexists nofail ] }
      { name = libpipewire-module-protocol-native }
      { name = libpipewire-module-client-node }
      { name = libpipewire-module-adapter }
      { name = libpipewire-module-echo-cancel
        args = {
          library.name = aec/libspa-aec-webrtc
          monitor.mode = true
          capture.props = { node.name = "agent-voice-echo-cancel-capture" node.passive = true }
          source.props = { node.name = "${echoCancelledSource}" node.description = "Echo-cancelled microphone (voice mode)" }
        }
      }
    ]
  '';
  # Raw 16-bit mono PCM: the recorder writes it at 16 kHz to stdout, the player reads it at {rate} from stdin.
  # No fallback to the raw mic, which would hear the voice.
  record = "${pipewire}/bin/pw-record --target ${echoCancelledSource} -P {node.dont-fallback=true} --rate 16000 --channels 1 --format s16 -";
  play = "${pipewire}/bin/pw-play --raw --rate {rate} --channels 1 --format s16 -";
in
python3Packages.buildPythonApplication {
  pname = "agent-voice";
  version = "0.1.0";
  pyproject = true;
  src = lib.cleanSource ./.;

  build-system = [ python3Packages.setuptools ];
  dependencies = [
    python3Packages.pysilero-vad
    python3Packages.pocket-tts
    python3Packages.numpy
  ];
  nativeCheckInputs = [ python3Packages.pytestCheckHook ];

  # The recorder is a command line; makeWrapperArgs would split it on its spaces.
  postFixup = ''
    # The voice detector's OpenMP threads otherwise spin between frames, starving Pocket TTS of the CPU.
    wrapProgram $out/bin/agent-voice --set OMP_WAIT_POLICY passive --add-flags ${
      lib.escapeShellArg (
        lib.escapeShellArgs [
          "--whisper-server"
          "${whisper-cpp}/bin/whisper-server"
          "--model"
          "${model}"
          "--record"
          record
          "--tts-config"
          "${ttsConfig}"
          "--voice"
          "${voice}"
          "--play"
          play
          "--echo-canceller"
          "${pipewire}/bin/pipewire -c ${echoCancel}"
          "--echo-cancelled-source"
          echoCancelledSource
          "--list-ports"
          "${pipewire}/bin/pw-link --output"
        ]
      )
    }
  '';

  meta.mainProgram = "agent-voice";
}

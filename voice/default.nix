# agent-voice: the voice mode of agentic chats, offline. whisper.cpp's server
# transcribes with large-v3-turbo; the recorder is PipeWire's on Linux, sox's
# CoreAudio one on macOS. Pass a GPU build of whisper-cpp where the host has one.
{
  lib,
  stdenv,
  python3Packages,
  fetchurl,
  whisper-cpp,
  pipewire,
  sox,
}:

let
  model = fetchurl {
    url = "https://huggingface.co/ggerganov/whisper.cpp/resolve/main/ggml-large-v3-turbo.bin";
    hash = "sha256-H8cPd0046xaZk6w5Huo1fvR8iHV+9y7llDh5t+jivGk=";
  };
  record =
    if stdenv.hostPlatform.isLinux then
      "${pipewire}/bin/pw-record --rate 16000 --channels 1 --format s16 -"
    else
      "${sox}/bin/sox -q -d -t raw -r 16000 -c 1 -b 16 -e signed-integer -";
in
python3Packages.buildPythonApplication {
  pname = "agent-voice";
  version = "0.1.0";
  pyproject = true;
  src = lib.cleanSource ./.;

  build-system = [ python3Packages.setuptools ];
  dependencies = [ python3Packages.pysilero-vad ];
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
        ]
      )
    }
  '';

  meta.mainProgram = "agent-voice";
}

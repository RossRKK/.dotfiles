# opencode, an ACP agent agentic.nvim can switch to (plugins/agentic.lua), run
# against the llama.cpp server in hephaestus, the k8s cluster on prometheus. Its
# address is a ClusterIP, so only prometheus reaches it.
{ ... }:

let
  # llama-server's router (namespace inference) loads each model on first use,
  # each with a 32k context (its --ctx-size), so opencode compacts before that.
  model = name: {
    inherit name;
    limit = {
      context = 32768;
      output = 8192;
    };
  };
in
{
  programs.opencode = {
    enable = true;
    settings = {
      model = "hephaestus/qwen3.8-27b";
      # The nix store pins the version; sessions stay local.
      autoupdate = false;
      share = "disabled";
      provider.hephaestus = {
        name = "hephaestus";
        npm = "@ai-sdk/openai-compatible";
        options.baseURL = "http://10.43.80.80:8080/v1";
        models = {
          "qwen3.8-27b" = model "Qwen3.8 27B";
          "gemma-4-31b" = model "Gemma 4 31B";
          "qwen3-8b" = model "Qwen3 8B";
        };
      };
    };
  };
}

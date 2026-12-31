{ pkgs, acceleration ? "cpu", mlxMacOSMajor ? 15, ... }:
let
  inherit (pkgs) lib;
  apple = pkgs.stdenv.hostPlatform.system == "aarch64-darwin";
  cuda = acceleration == "cuda";
  mlx = import ./studio/mlx.nix { inherit pkgs acceleration mlxMacOSMajor; };
in {
  description = "Run local language models and transcribe or align speech on demand.";
  workflow = "Use llama-cli -m model.gguf with a local model, or start ollama serve explicitly for an Ollama client. Transcribe a WAV with whisper-cli -m model.bin -f sample.wav and use WhisperX for word alignment. Check the selected weights and caches before running offline. "
    + (if apple then "Use mlx-python for MLX scripts and mlx_lm.generate --model ./model --prompt 'Hello' for local generation."
       else "Use hf download only for a model and revision you have chosen.");
  packages = with pkgs; [
    (llama-cpp.override { cudaSupport = cuda; })
    (whisper-cpp.override { cudaSupport = cuda; })
    (if apple then import ../../desktop/macos/managed-apps/ollama.nix { inherit pkgs; }
     else if cuda then ollama-cuda else ollama)
    whisperx
    (python3Packages.toPythonApplication python3Packages.huggingface-hub)
  ] ++ lib.optional apple mlx;
  external = [
    "Supply model weights and alignment data separately. WhisperX may fetch missing assets on first use."
    "WhisperX speaker diarization requires access to the selected gated model and a Hugging Face token"
  ] ++ lib.optional (apple && acceleration == "metal") "macOS ${toString mlx.minimumMacOS} or newer for the MLX ${mlx.mlxVersion} Metal wheels"
    ++ lib.optional cuda "WhisperX uses the standard Nixpkgs Python stack. Use CPU mode unless its CUDA dependencies are enabled separately.";
}

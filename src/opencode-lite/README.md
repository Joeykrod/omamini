# opencode-lite

Lightweight pre-AVX x86-64-v1 OpenCode-compatible CLI for Omarchy Lite.

Built with Rust `x86_64-unknown-linux-musl` and:

```bash
rustc -C target-cpu=x86-64 -C target-feature=-avx,-avx2,-avx512f --target x86_64-unknown-linux-musl -C opt-level=z -C strip=symbols -o opencode src/opencode-lite/main.rs
```

The binary is installed as `/usr/local/bin/opencode`. It targets OpenAI-compatible
chat completions endpoints and defaults to `http://10.10.10.1:11434/v1` for the
local OptiPlex Ollama server.

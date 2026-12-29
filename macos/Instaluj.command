#!/bin/zsh
set -eu
cd "${0:A:h}"
trap 'echo "Instalacja przerwana. Przeczytaj komunikat powyżej i uruchom instalator ponownie."' ZERR
[[ $(uname -m) == arm64 ]] || { echo "Wymagany jest Mac z Apple Silicon."; exit 1; }
xcode-select -p >/dev/null 2>&1 || { xcode-select --install; echo "Po instalacji narzędzi Apple kliknij Instaluj ponownie."; exit 1; }
ollama="$(command -v ollama || true)"
[[ -x "$ollama" ]] || ollama=/Applications/Ollama.app/Contents/Resources/ollama
[[ -x "$ollama" ]] || { open 'https://ollama.com/download/mac'; echo "Zainstaluj Ollama, otwórz ją i ponownie kliknij Instaluj."; exit 1; }
base="$HOME/Library/Application Support/Wektor Release"
mkdir -p "$base"/{models,bin,build/zgodna-ollama,glos/gosia} "$HOME/Applications"
cp dane/*.py "$base/"
ditto dane/szablony "$base/szablony"
cp dane/whisper-LICENSE "$base/bin/"
/usr/bin/python3 -c 'import lzma,sys,pathlib;pathlib.Path(sys.argv[1]).write_bytes(lzma.decompress(pathlib.Path("dane/whisper-cli.xz").read_bytes()))' "$base/bin/whisper-cli"
chmod 755 "$base/bin/whisper-cli"
ln -sf "$ollama" "$base/build/zgodna-ollama/ollama"
getmodel() {
  [[ -s "$2" ]] && return 0
  curl -fL --retry 4 -o "$2.part" "$1"
  mv "$2.part" "$2"
}
getmodel https://huggingface.co/ggerganov/whisper.cpp/resolve/main/ggml-medium.bin "$base/models/ggml-medium.bin"
for suffix in onnx onnx.json; do
  name="pl_PL-gosia-medium.$suffix"
  getmodel "https://huggingface.co/rhasspy/piper-voices/resolve/main/pl/pl_PL/gosia/medium/$name" "$base/glos/gosia/$name"
done
/usr/bin/python3 -m venv "$base/glos/piper-env"
"$base/glos/piper-env/bin/python" -m pip install piper-tts==1.9.2
"$ollama" pull qwen3:8b
ditto Wektor.app "$HOME/Applications/Wektor Release.app"
open "$HOME/Applications/Wektor Release.app"

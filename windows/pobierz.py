from pathlib import Path
from urllib.request import urlretrieve
from huggingface_hub import snapshot_download

folder = Path("modele")
folder.mkdir(exist_ok=True)
snapshot_download("Systran/faster-whisper-medium", local_dir=str(folder/"medium"),
                  allow_patterns=["model.bin","config.json","tokenizer.json","vocabulary.*","preprocessor_config.json"])
for name in ["pl_PL-gosia-medium.onnx","pl_PL-gosia-medium.onnx.json","MODEL_CARD"]:
    output = folder/name
    if not output.exists():
        temp = output.with_suffix(".part")
        urlretrieve("https://huggingface.co/rhasspy/piper-voices/resolve/main/pl/pl_PL/gosia/medium/"+name,temp)
        temp.replace(output)

import os
os.environ["GRADIO_ANALYTICS_ENABLED"] = "False"
import json
import re
import tempfile
import wave
from functools import lru_cache
from urllib.request import Request, urlopen

import gradio as gr
from faster_whisper import WhisperModel
from piper import PiperVoice

@lru_cache(maxsize=1)
def whisper():
    return WhisperModel("modele/medium", device="cpu", compute_type="int8", local_files_only=True)

@lru_cache(maxsize=1)
def voice():
    return PiperVoice.load("modele/pl_PL-gosia-medium.onnx")

def respond(text, recording, history):
    try:
        if recording:
            parts, _ = whisper().transcribe(recording, language="pl")
            text = " ".join(p.text for p in parts).strip()
        if not text.strip():
            raise ValueError("Nagraj pytanie albo wpisz wiadomość.")
        history = list(history or []) + [dict(role="user",content=text)]
        system = dict(role="system",content="Jesteś Wektor, polski asystent offline. Odpowiadaj krótko, naturalnie, bez emoji. Kod umieszczaj w blokach Markdown.")
        payload = dict(model="qwen3:8b",think=False,stream=False,messages=[system]+history[-8:])
        req = Request("http://127.0.0.1:11434/api/chat",json.dumps(payload).encode(),{"Content-Type":"application/json"})
        with urlopen(req, timeout=300) as r:
            answer=json.load(r)["message"]["content"]
        spoken=re.sub(r"[U0001F000-U0001FAFF\u2600-\u27bf\ufe0f\u200d]", "",answer)
        if "`" in spoken:
            spoken="Kod znajdziesz w rozmowie."
        with tempfile.NamedTemporaryFile(suffix=".wav",delete=False) as f:
            path=f.name
        with wave.open(path,"wb") as w:
            voice().synthesize_wav(spoken.strip() or "Gotowe.",w)
        return history+[dict(role="assistant",content=answer)],path,"",None
    except Exception as e:
        raise gr.Error("Wektor: "+str(e)) from e

with gr.Blocks(title="Wektor",delete_cache=(3600,3600)) as app:
    gr.Markdown("# Wektor")
    chat=gr.Chatbot(type="messages",label="Rozmowa")
    mic=gr.Audio(sources=["microphone"],type="filepath",label="Nagraj pytanie")
    text=gr.Textbox(label="Wiadomość")
    send=gr.Button("Wyślij",variant="primary")
    audio=gr.Audio(label="Głos Wektora",autoplay=True,interactive=False)
    for event in [send.click,text.submit]:
        event(respond,[text,mic,chat],[chat,audio,text,mic])
app.launch(server_name="127.0.0.1",inbrowser=True,share=False,show_api=False)

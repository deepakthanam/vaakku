"""Independent ear: transcribe recorded agent audio with the Flash model, which never saw the Live session."""
import asyncio, sys
sys.path.insert(0, "services/gateway")
from google.genai import types as t
from vaakku_gateway.config import cfg, genai_client
async def main(paths):
    c = genai_client(cfg.text_location)
    for p in paths:
        r = await c.aio.models.generate_content(model=cfg.text_model, contents=[t.Part.from_bytes(data=open(p, "rb").read(), mime_type="audio/wav"),
            "Transcribe every utterance verbatim in order, one per line, prefixed with its language code. Keep numbers exactly as spoken. Do not translate, summarise or correct."])
        print("==", p); print(r.text)
asyncio.run(main(sys.argv[1:]))

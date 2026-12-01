"""Which location serves each model, and how long does connect take from here?"""
import asyncio, time
from google import genai
from google.genai import types as t
P="vaakku-f52264"
async def live(loc, model, cfg):
    c=genai.Client(enterprise=True, project=P, location=loc); t0=time.time()
    try:
        async with asyncio.timeout(20):
            async with c.aio.live.connect(model=model, config=cfg): print(loc, model, "OK %.2fs"%(time.time()-t0))
    except Exception as e: print(loc, model, type(e).__name__, str(e)[:160])
async def text(loc, model):
    c=genai.Client(enterprise=True, project=P, location=loc); t0=time.time()
    try:
        r=await c.aio.models.generate_content(model=model, contents="Say ok"); print(loc, model, "OK %.2fs"%(time.time()-t0), r.text[:10])
    except Exception as e: print(loc, model, type(e).__name__, str(e)[:160])
async def main():
    a=t.LiveConnectConfig(response_modalities=["AUDIO"], input_audio_transcription=t.AudioTranscriptionConfig())
    tr=t.LiveConnectConfig(response_modalities=["AUDIO"], translation_config=t.TranslationConfig(target_language_code="hi", echo_target_language=True))
    for loc in ("asia-south1","us-central1","us","eu","global"):
        await live(loc,"gemini-3.8-live",a); await live(loc,"gemini-3.5-live-translate-preview",tr)
    for loc in ("asia-south1","global","us-central1"):
        for m in ("gemini-3.8-flash","gemini-3.5-flash","gemini-3.8-flash-tts"): await text(loc,m)
asyncio.run(main())

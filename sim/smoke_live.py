"""Phase 0 check: TTS a fixture, send it to gemini-3.8-live, save the audio reply."""
import asyncio, sys, time, wave
from google import genai
from google.genai import types as t
P="vaakku-f52264"
def wav(path, pcm, rate):
    with wave.open(path,"wb") as w: w.setnchannels(1); w.setsampwidth(2); w.setframerate(rate); w.writeframes(pcm)
async def main():
    g=genai.Client(enterprise=True, project=P, location="global")
    r=await g.aio.models.generate_content(model="gemini-3.8-flash-tts", contents="Say in natural market Malayalam mixed with English: Vaakku, onion-nte vila ethra aanu?",
        config=t.GenerateContentConfig(response_modalities=["AUDIO"], speech_config=t.SpeechConfig(voice_config=t.VoiceConfig(prebuilt_voice_config=t.PrebuiltVoiceConfig(voice_name="Kore")))))
    part=r.candidates[0].content.parts[0].inline_data; print("tts", part.mime_type, len(part.data))
    import numpy as np
    raw=part.data[44:] if part.data[:4]==b"RIFF" else part.data
    x=np.frombuffer(raw,dtype="<i2").astype(float); n=int(len(x)*16/24)
    pcm=np.interp(np.linspace(0,len(x)-1,n),np.arange(len(x)),x).astype("<i2").tobytes()
    wav("sim/fixtures/smoke.wav",pcm,16000)
    c=genai.Client(enterprise=True, project=P, location="asia-south1"); t0=time.time()
    cfg=t.LiveConnectConfig(response_modalities=["AUDIO"],input_audio_transcription=t.AudioTranscriptionConfig(),output_audio_transcription=t.AudioTranscriptionConfig(),
        system_instruction="You are Vaakku, a market voice agent. Answer briefly in the language you hear.")
    async with c.aio.live.connect(model="gemini-3.8-live",config=cfg) as s:
        print("connect %.2f"%(time.time()-t0)); out=b""; last=None; first=None
        async def send():
            nonlocal last
            data=pcm+b"\0"*32000*2
            for i in range(0,len(data),3200):
                await s.send_realtime_input(audio=t.Blob(data=data[i:i+3200],mime_type="audio/pcm;rate=16000"))
                if i<=len(pcm): last=time.time()
                await asyncio.sleep(.1)
        task=asyncio.create_task(send())
        async with asyncio.timeout(40):
            async for m in s.receive():
                if m.data:
                    if first is None: first=time.time()
                    out+=m.data
                sc=m.server_content
                if sc and sc.input_transcription: print("IN ",ascii(sc.input_transcription.text))
                if sc and sc.output_transcription: print("OUT",ascii(sc.output_transcription.text))
                if m.usage_metadata: print("usage",m.usage_metadata.model_dump(exclude_none=True,mode="json"))
                if sc and sc.turn_complete: break
        task.cancel(); wav("sim/fixtures/smoke_reply.wav",out,24000)
        print("reply bytes",len(out),"latency after last speech frame %.2fs"%((first or 0)-last))
asyncio.run(main())

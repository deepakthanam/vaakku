"""All settings come from the environment, including prices."""
import os
from pathlib import Path
from types import SimpleNamespace

if not os.environ.get("K_SERVICE"):
    try:
        from dotenv import load_dotenv
        root = next((p for p in Path(__file__).resolve().parents if (p / ".env").exists()), None)
        if root:
            load_dotenv(root / ".env")
    except ImportError:
        pass


def _e(name, default="", cast=str):
    v = os.environ.get(name, "")
    return cast(v) if v != "" else default


cfg = SimpleNamespace(
    project=_e("GCP_PROJECT_ID"), region=_e("GCP_REGION", "asia-south1"),
    backend=_e("GENAI_BACKEND", "agent_platform"), api_key=_e("GEMINI_API_KEY"),
    live_location=_e("GENAI_LOCATION", "asia-south1"), translate_location=_e("TRANSLATE_LOCATION", "global"),
    text_location=_e("TEXT_LOCATION", "global"), live_model=_e("LIVE_MODEL", "gemini-3.8-live"),
    translate_model=_e("TRANSLATE_MODEL", "gemini-3.5-live-translate-preview"),
    text_model=_e("TEXT_MODEL", "gemini-3.8-flash"), voice=_e("LIVE_VOICE", "Kore"),
    database_url=_e("DATABASE_URL"), sql_instance=_e("SQL_INSTANCE"), db_user=_e("DB_USER", "vaakku_app"),
    db_password=_e("DB_PASSWORD"), clips_bucket=_e("CLIPS_BUCKET"), topic=_e("EVENTS_TOPIC", "deal-events"),
    hosting_url=_e("HOSTING_URL"), verifier_agent=_e("VERIFIER_AGENT"), approver_agent=_e("APPROVER_AGENT"),
    ledger_agent=_e("LEDGER_AGENT"), dev=_e("DEV_MODE", "0") == "1", app_check=_e("APP_CHECK_ENFORCE", "0") == "1",
    noisy_rms=_e("NOISY_RMS", 500.0, float), vad_start=_e("VAD_START", "LOW"), vad_end=_e("VAD_END", "LOW"), vad_prefix_ms=_e("VAD_PREFIX_MS", 100, int),
    vad_silence_ms=_e("VAD_SILENCE_MS", 600, int), approval_timeout_s=_e("APPROVAL_TIMEOUT_S", 120.0, float),
    post_commit_silence_s=_e("POST_COMMIT_SILENCE_S", 20.0, float), idle_s=_e("IDLE_S", 45.0, float),
    max_session_s=_e("MAX_SESSION_S", 1500.0, float),
    price=dict(text_in=_e("PRICE_TEXT_IN_M", 0.75, float), text_out=_e("PRICE_TEXT_OUT_M", 4.5, float),
               audio_in=_e("PRICE_AUDIO_IN_M", 3.0, float), audio_out=_e("PRICE_AUDIO_OUT_M", 12.0, float),
               tr_in_min=_e("PRICE_TRANSLATE_IN_MIN", 0.0053, float), tr_out_min=_e("PRICE_TRANSLATE_OUT_MIN", 0.0315, float)))

# Development shortcuts (token bypass, text injection) must never exist on a deployed service.
if cfg.dev and os.environ.get("K_SERVICE"):
    raise RuntimeError("DEV_MODE is not allowed on Cloud Run")


_creds = None


def genai_client(location: str):
    global _creds
    from google import genai
    if cfg.backend == "aistudio":
        return genai.Client(api_key=cfg.api_key)
    if _creds is None:
        # Loaded once and passed in. Otherwise the SDK calls google.auth.default() on every connect, which with user
        # credentials runs the gcloud CLI and blocks the event loop for seconds.
        import google.auth
        _creds, _ = google.auth.default(scopes=["https://www.googleapis.com/auth/cloud-platform"])
    return genai.Client(enterprise=True, project=cfg.project, location=location, credentials=_creds)

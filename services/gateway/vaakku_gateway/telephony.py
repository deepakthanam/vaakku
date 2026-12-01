"""Reach mode seam (R8). Prototype: the guest link, where the other party joins from a browser as a Call mode channel.
A SIP partner would implement TelephonyAdapter; nothing in the deal engine would change."""
from abc import ABC, abstractmethod
from collections.abc import AsyncIterator


class TelephonyAdapter(ABC):
    @abstractmethod
    async def dial(self, phone: str, session_id: str) -> str:
        """Place the call and return the partner's call id."""

    @abstractmethod
    def audio_in(self) -> AsyncIterator[bytes]:
        """100 ms frames of PCM16 mono 16 kHz. A PSTN leg is G.711 mu-law 8 kHz: decode with the 256-entry mu-law table, then
        upsample 2x with a low-pass interpolation filter. The band stays 300 to 3400 Hz, so number confusion rises and
        NOISY_RMS should be lower on this path."""

    @abstractmethod
    async def audio_out(self, pcm24k: bytes) -> None:
        """PCM16 24 kHz from the agent or interpreter. Low-pass at 3.4 kHz, downsample 3x to 8 kHz, encode to mu-law, 20 ms packets."""

    @abstractmethod
    async def flush(self) -> None:
        """Barge-in: drop audio queued at the partner. Without this the caller hears the agent talk over them."""

    @abstractmethod
    async def hang_up(self) -> None: ...


class SipPartnerAdapter(TelephonyAdapter):
    """Not implemented. Needs a licensed Indian SIP/PSTN partner with media streaming over WebSocket, and their consent rules."""

    async def dial(self, phone, session_id):
        raise NotImplementedError("design only; see docs/ARCHITECTURE.md")

    def audio_in(self):
        raise NotImplementedError

    async def audio_out(self, pcm24k):
        raise NotImplementedError

    async def flush(self):
        raise NotImplementedError

    async def hang_up(self):
        raise NotImplementedError

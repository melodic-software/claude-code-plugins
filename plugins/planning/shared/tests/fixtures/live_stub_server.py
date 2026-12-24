import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[2]))

import server


class StubLiveStarter:
    FAILS = "Broken build"

    def start(self, entry):
        if entry["label"] == self.FAILS:
            raise RuntimeError("the stand-in starter fails this entry")
        return f"https://fake-live-{entry['id'].lower()}.trycloudflare.com"

    def stop(self, entry):
        pass


server.LIVE_STARTER = StubLiveStarter()
sys.exit(server.main())

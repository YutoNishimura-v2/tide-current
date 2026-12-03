"""Run a screenshots step with time to publish diagnostics after a timeout."""

import os
import signal
import subprocess
import sys
import time
from pathlib import Path


def signal_group(process: subprocess.Popen, sig: signal.Signals) -> None:
    try:
        os.killpg(process.pid, sig)
    except ProcessLookupError:
        pass


def main() -> int:
    seconds = int(os.environ["CI_STEP_TIMEOUT_SECONDS"])
    name = os.environ["CI_STEP_NAME"]
    process = subprocess.Popen(
        ["bash", "--noprofile", "--norc", "-eo", "pipefail", sys.argv[1]],
        stdin=subprocess.DEVNULL,
        start_new_session=True,
    )
    try:
        return process.wait(timeout=seconds)
    except subprocess.TimeoutExpired:
        reason = f"FAIL {name} — {seconds}秒でタイムアウト"
        print(reason, file=sys.stderr, flush=True)
        logs = Path("tmp/ci-logs")
        logs.mkdir(parents=True, exist_ok=True)
        with (logs / "00-timeouts.log").open("a", encoding="utf-8") as log:
            print(reason, file=log)
        return 124
    finally:
        # Reap the whole shell pipeline, including children left behind by a hung command.
        if process.returncode is None:
            signal_group(process, signal.SIGTERM)
            time.sleep(2)
            signal_group(process, signal.SIGKILL)
            process.wait()


if __name__ == "__main__":
    sys.exit(main())

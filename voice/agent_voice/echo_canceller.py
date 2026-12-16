"""The sound server's echo cancelling, run only while listening, so its source is there only then."""

import subprocess
import time
from collections.abc import Callable
from dataclasses import dataclass

# A PipeWire instance with the module loads in well under a second.
READY_TIMEOUT_SECONDS = 5


class EchoCancellerFailed(Exception):
    pass


@dataclass(frozen=True)
class EchoCanceller:
    _process: subprocess.Popen[bytes]

    @classmethod
    def start(
        cls, command: list[str], source_exists: Callable[[], bool], timeout: float = READY_TIMEOUT_SECONDS
    ) -> "EchoCanceller":
        """Run `command`, returning once `source_exists`, so a recorder started then finds it."""
        process = subprocess.Popen(command, stdout=subprocess.DEVNULL, stderr=subprocess.PIPE)
        deadline = time.monotonic() + timeout
        while not source_exists():
            if process.poll() is not None:
                assert process.stderr is not None
                why = process.stderr.read().decode(errors="replace").strip()
                raise EchoCancellerFailed(f"the echo canceller exited {process.returncode}: {why}")
            if time.monotonic() >= deadline:
                process.kill()
                process.wait()
                raise EchoCancellerFailed(f"the echo canceller's source wasn't there after {timeout}s")
            time.sleep(0.02)
        return cls(process)

    def stop(self) -> None:
        """Stop it, taking its source away; again once stopped does nothing."""
        self._process.kill()
        self._process.wait()


def source_exists(list_ports: list[str], source: str) -> Callable[[], bool]:
    """Whether `source` has ports, from `list_ports`'s output of one `node:port` per line (pw-link --output)."""

    def exists() -> bool:
        ports = subprocess.run(list_ports, capture_output=True, text=True, check=False).stdout
        return any(line.startswith(f"{source}:") for line in ports.splitlines())

    return exists

from __future__ import annotations

import os
import signal
import subprocess
import sys
import time
from collections.abc import Callable, Sequence
from pathlib import Path
from typing import Any

DEFAULT_WATCH_DIRS = (
    Path("/app/apps/ingestor/src"),
    Path("/app/packages/schemas/src"),
)
DEFAULT_COMMAND = (sys.executable, "-m", "src.main")
IGNORED_DIR_NAMES = frozenset({"__pycache__", ".venv", ".git", ".pytest_cache"})


def capture_snapshot(watch_dirs: Sequence[Path]) -> dict[Path, int]:
    snapshot: dict[Path, int] = {}
    for root in watch_dirs:
        if not root.exists():
            continue
        for current_root, dir_names, file_names in os.walk(root):
            dir_names[:] = sorted(
                name for name in dir_names if name not in IGNORED_DIR_NAMES
            )
            for file_name in sorted(file_names):
                if not file_name.endswith(".py"):
                    continue
                file_path = Path(current_root) / file_name
                try:
                    snapshot[file_path] = file_path.stat().st_mtime_ns
                except OSError:
                    continue
    return snapshot


def _stop_process(process: Any, timeout: float = 5.0) -> None:
    if process is None or process.poll() is not None:
        return
    process.terminate()
    try:
        process.wait(timeout=timeout)
    except subprocess.TimeoutExpired:
        process.kill()
        process.wait(timeout=timeout)


def watch_and_run(
    *,
    command: Sequence[str] = DEFAULT_COMMAND,
    watch_dirs: Sequence[Path] = DEFAULT_WATCH_DIRS,
    poll_interval: float = 1.0,
    popen_fn: Callable[[list[str]], Any] = subprocess.Popen,
    sleep_fn: Callable[[float], None] = time.sleep,
) -> int:
    cmd_list = list(command)
    last_snapshot = capture_snapshot(watch_dirs)
    process = popen_fn(cmd_list)

    try:
        while True:
            sleep_fn(poll_interval)
            current_snapshot = capture_snapshot(watch_dirs)
            if current_snapshot != last_snapshot:
                last_snapshot = current_snapshot
                _stop_process(process)
                process = popen_fn(cmd_list)
            elif process.poll() is not None:
                # Mantém o watcher vivo após erro de sintaxe/runtime até a próxima edição.
                while True:
                    sleep_fn(poll_interval)
                    next_snapshot = capture_snapshot(watch_dirs)
                    if next_snapshot != last_snapshot:
                        last_snapshot = next_snapshot
                        process = popen_fn(cmd_list)
                        break
    except KeyboardInterrupt:
        return 0
    finally:
        _stop_process(process)


def _register_signal_handlers() -> None:
    def _handle_sigterm(signum: int, frame: Any) -> None:
        raise KeyboardInterrupt

    signal.signal(signal.SIGTERM, _handle_sigterm)


def main() -> int:
    _register_signal_handlers()
    return watch_and_run()


if __name__ == "__main__":
    raise SystemExit(main())

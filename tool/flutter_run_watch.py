#!/usr/bin/env python3
"""Hot reload a new or already running Flutter debug session on file saves."""

from __future__ import annotations

import os
import pty
import select
import signal
import sys
import termios
import time
import tty
from pathlib import Path


PROJECT_ROOT = Path(__file__).resolve().parent.parent
WATCH_DIRS = ("lib", "assets", "shaders", "web")
DEBOUNCE_SECONDS = 0.8


def snapshot() -> dict[Path, tuple[int, int]]:
    files: dict[Path, tuple[int, int]] = {}
    for directory in WATCH_DIRS:
        root = PROJECT_ROOT / directory
        if not root.is_dir():
            continue
        for path in root.rglob("*"):
            if path.is_file() and not any(
                part.startswith(".") or part in {"build", "mediapipe"}
                for part in path.relative_to(PROJECT_ROOT).parts
            ):
                try:
                    stat = path.stat()
                except FileNotFoundError:
                    continue
                files[path] = (stat.st_mtime_ns, stat.st_size)
    return files


class SourceWatcher:
    def __init__(self) -> None:
        self.last_snapshot = snapshot()
        self.pending_change: float | None = None

    def changed(self) -> bool:
        current_snapshot = snapshot()
        if current_snapshot != self.last_snapshot:
            self.last_snapshot = current_snapshot
            self.pending_change = time.monotonic()
        if (self.pending_change is not None
                and time.monotonic() - self.pending_change >= DEBOUNCE_SECONDS):
            self.pending_change = None
            return True
        return False


def hot_reload_ready(process: Path) -> bool:
    for line in (process / "status").read_text().splitlines():
        if line.startswith("SigCgt:"):
            signal_mask = int(line.split()[1], 16)
            return bool(signal_mask & (1 << (signal.SIGUSR1 - 1)))
    return False


def watch_running_flutter(pid: int) -> int:
    # A pidfd keeps signals bound to this process even if Linux reuses its PID.
    process_fd = os.pidfd_open(pid)
    try:
        process = Path("/proc") / str(pid)
        args = (process / "cmdline").read_bytes().split(b"\0")
        is_flutter_run = any(
            Path(os.fsdecode(arg)).name == "flutter_tools.snapshot" and action == b"run"
            for arg, action in zip(args, args[1:])
        )
        if not is_flutter_run or (process / "cwd").resolve() != PROJECT_ROOT:
            raise ValueError("PID phải là phiên flutter run của dự án này.")
        if any(arg in (b"--release", b"--profile", b"--no-hot") for arg in args):
            raise ValueError("Phiên Flutter cần chạy ở chế độ Debug có Hot Reload.")

        watcher = SourceWatcher()
        print(f"[hot reload watcher] Đang theo dõi phiên Flutter PID {pid}.", flush=True)
        ready = False
        while not select.select([process_fd], [], [], 0.2)[0]:
            if not hot_reload_ready(process):
                ready = False
                continue
            if not ready:
                ready = True
                print("[hot reload watcher] App đang chạy; lưu file để tự reload.", flush=True)
            if watcher.changed():
                signal.pidfd_send_signal(process_fd, signal.SIGUSR1)
                print("[hot reload watcher] Đã gửi hot reload.", flush=True)
    finally:
        os.close(process_fd)
    return 0


def run_flutter(args: list[str]) -> int:
    os.chdir(PROJECT_ROOT)
    command = ["flutter", "run", *args]
    child_pid, terminal_fd = pty.fork()
    if child_pid == 0:
        os.execvp(command[0], command)

    watcher = SourceWatcher()
    stdin_fd = sys.stdin.fileno() if sys.stdin.isatty() else None
    terminal_mode = None
    flutter_ready = False
    interrupted = False
    output_tail = b""

    def stop_child(_signum: int, _frame: object) -> None:
        nonlocal interrupted
        interrupted = True
        try:
            os.killpg(child_pid, signal.SIGINT)
        except ProcessLookupError:
            pass

    signal.signal(signal.SIGINT, stop_child)
    signal.signal(signal.SIGTERM, stop_child)

    try:
        if stdin_fd is not None:
            terminal_mode = termios.tcgetattr(stdin_fd)
            tty.setcbreak(stdin_fd)
        while True:
            if interrupted:
                break

            input_sources = [terminal_fd]
            if stdin_fd is not None:
                input_sources.append(stdin_fd)
            readable, _, _ = select.select(input_sources, [], [], 0.2)
            if terminal_fd in readable:
                try:
                    output = os.read(terminal_fd, 8192)
                except OSError:
                    break
                if not output:
                    break
                os.write(sys.stdout.fileno(), output)
                output_tail = (output_tail + output)[-4096:]
                if (
                    b"Flutter run key commands" in output_tail
                    or b"To hot reload" in output_tail
                ) and not flutter_ready:
                    flutter_ready = True
                    print(
                        "\n[hot reload watcher] App đang chạy; lưu file để tự reload.",
                        flush=True,
                    )

            if stdin_fd in readable:
                user_input = os.read(stdin_fd, 1024)
                if user_input:
                    os.write(terminal_fd, user_input)

            if flutter_ready and watcher.changed():
                os.write(terminal_fd, b"r")
                print("\n[hot reload watcher] Đã gửi hot reload.", flush=True)
    finally:
        if stdin_fd is not None and terminal_mode is not None:
            termios.tcsetattr(stdin_fd, termios.TCSADRAIN, terminal_mode)
        try:
            os.close(terminal_fd)
        except OSError:
            pass
        try:
            _, status = os.waitpid(child_pid, 0)
        except ChildProcessError:
            return 0
    return os.waitstatus_to_exitcode(status)


def follow_sessions() -> int:
    """Follow successive terminal debug sessions for this project on Linux."""
    while True:
        for process in Path("/proc").glob("[0-9]*"):
            try:
                if (process / "cwd").readlink() != PROJECT_ROOT:
                    continue
                args = (process / "cmdline").read_bytes().split(b"\0")
                if b"run" not in args or b"--machine" in args:
                    continue
                if not any(a.endswith(b"/flutter_tools.snapshot") for a in args):
                    continue
                parent = (process / "stat").read_text().rsplit(")", 1)[1].split()[1]
                if b"flutter_run_watch.py" in (Path("/proc") / parent / "cmdline").read_bytes():
                    continue
                watch_running_flutter(int(process.name))
            except (OSError, ValueError, IndexError):
                # Processes can exit during discovery or may not support reload.
                continue
        time.sleep(2)


def main() -> int:
    args = sys.argv[1:]
    if args == ["--follow"]:
        return follow_sessions()
    if args[:1] != ["--watch-pid"]:
        return run_flutter(args)
    try:
        if len(args) != 2 or int(args[1]) < 1:
            raise ValueError("Cách dùng: flutter_run_watch.py --watch-pid <PID>")
        return watch_running_flutter(int(args[1]))
    except KeyboardInterrupt:
        return 0
    except (OSError, ValueError) as error:
        print(f"[hot reload watcher] {error}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    raise SystemExit(main())

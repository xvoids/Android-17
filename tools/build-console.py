"""Render the plain build transcript on an interactive terminal."""
import os
import re
import sys

colors = not os.environ.get("NO_COLOR")
error = re.compile(r"\b(error|fatal|failed|failure|panic|exception)\b|\w+Error:|Traceback \(most recent", re.I)
stage = re.compile(r"^\[\d+/6\] ")
progress_visible = False
for raw in sys.stdin.buffer:
    line = raw.rstrip(b"\n").decode("utf-8", "replace")
    progress = line.startswith("Загрузка [")
    if progress:
        # Keep the counter on one row even if the asset name is very long.
        width = os.get_terminal_size(sys.stdout.fileno()).columns or 80
        line = line[:max(1, width - 1)]
    if progress_visible:
        sys.stdout.write("\r\033[2K" if progress else "\n")
    if stage.match(line):
        color = "95"
    elif line.startswith(("Остановка на этапе", "Требуется ", "Не удалось ")) or error.search(line):
        color = "91"
    elif line.startswith(("Этап ", "Готово за ")) or line.endswith(": OK"):
        color = "92"
    else:
        color = "37"
    if colors and line:
        line = f"\033[{color}m{line}\033[0m"
    sys.stdout.write(line)
    if not progress:
        sys.stdout.write("\n")
    sys.stdout.flush()
    progress_visible = progress
if progress_visible:
    print()

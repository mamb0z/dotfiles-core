import fcntl
import json
import os
import re
import shlex
import shutil
import subprocess
import tempfile
from collections import defaultdict
from contextlib import contextmanager
from dataclasses import dataclass
from pathlib import Path
from uuid import uuid4

SESSION_SUFFIXES = (".kitty-session", ".kitty_session", ".session")
TMUX_GROUP = "workspace-tmux-"
FIELD_SEPARATOR = "\x1f"


class WorkspaceError(ValueError):
    pass


@dataclass(frozen=True)
class Tab:
    id: int
    window_ids: tuple[int, ...]
    title: str
    session: str
    cwd: str
    current: bool
    focused_at: float


@dataclass(frozen=True)
class Workspace:
    kind: str
    id: str
    name: str
    tabs: tuple[Tab, ...] = ()
    path: Path | None = None
    windows: int = 0
    clients: int = 0
    tty: str = ""
    generation: str = ""

    @property
    def key(self):
        return self.kind, self.id

    @property
    def current(self):
        return any(tab.current for tab in self.tabs)

    @property
    def status(self):
        if self.current:
            return "Current"
        if self.tabs:
            return "Open"
        if self.kind == "Kitty":
            return "Saved"
        return "Attached elsewhere" if self.clients else "Detached"


def grouped_tabs(tabs):
    # Focus the most recently used tab on entry, including when the workspace lives in another window.
    return tuple(
        sorted(tabs, key=lambda tab: (tab.current, tab.focused_at), reverse=True)
    )


class WorkspaceBackend:
    def __init__(self):
        data = Path(os.environ.get("XDG_DATA_HOME") or Path.home() / ".local/share")
        # Share the built-in picker's directory so existing Kitty session files appear automatically.
        self.sessions = data / "kitty/sessions"
        self.labels = self.sessions / ".workspace-labels"
        self.origin = int(os.environ.get("KITTY_WINDOW_ID", "0"))
        self.kitten = os.environ.get("WORKSPACE_KITTEN") or shutil.which("kitten")
        self.tmux = shutil.which("tmux")
        self.tmux_env = {**os.environ}
        for name in (
            "TMUX",
            "TMUX_PANE",
            "KITTY_LISTEN_ON",
            "KITTY_RC_PASSWORD",
            "WORKSPACE_KITTEN",
        ):
            self.tmux_env.pop(name, None)
        self.origin_tab = None
        self.os_tabs = {}

    def run(self, args, *, env=None, pass_fds=(), missing_server=False):
        try:
            result = subprocess.run(
                args,
                check=False,
                stdin=subprocess.DEVNULL,
                capture_output=True,
                text=True,
                errors="replace",
                env=env,
                pass_fds=pass_fds,
                timeout=5,
            )
        except (OSError, subprocess.TimeoutExpired) as error:
            raise WorkspaceError(str(error)) from error
        if result.returncode:
            message = result.stderr.strip()
            if missing_server and (
                "no server running" in message or "No such file or directory" in message
            ):
                return ""
            raise WorkspaceError(
                message or f"{Path(args[0]).name} exited with {result.returncode}."
            )
        return result.stdout

    def kitty(self, *args):
        # The custom kitten gives us a private fd. Passing it only to the CLI avoids competing with Textual for tty input.
        address = os.environ.get("KITTY_LISTEN_ON", "")
        if not self.kitten or not address.startswith("fd:"):
            raise WorkspaceError("Open the workspace picker using the Kitty shortcut.")
        return self.run([self.kitten, "@", *args], pass_fds=(int(address[3:]),))

    def tmux_command(self, *args, missing_server=False):
        if not self.tmux:
            raise WorkspaceError("tmux is unavailable in Kitty's PATH.")
        return self.run(
            [self.tmux, *args], env=self.tmux_env, missing_server=missing_server
        )

    def tmux_rows(self, command, *fields, target=None):
        if not self.tmux:
            return []
        args = [
            command,
            "-F",
            FIELD_SEPARATOR.join(f"#{{{field}}}" for field in fields),
        ]
        if target:
            args.extend(("-t", target))
        output = self.tmux_command(*args, missing_server=target is None)
        return [
            line.split(FIELD_SEPARATOR, len(fields) - 1)
            for line in output.split("\n")
            if line
        ]

    def saved_sessions(self):
        if not self.sessions.is_dir():
            return {}
        files = {}
        for path in sorted(self.sessions.iterdir()):
            if path.is_file() and path.suffix in SESSION_SUFFIXES:
                files.setdefault(path.stem, path)
        return files

    def label_path(self, session_id):
        # The live session keeps its original filename and identity when its display name changes.
        return self.labels / f"{session_id}.txt"

    def label(self, session_id):
        path = self.label_path(session_id)
        return path.read_text().strip() if path.is_file() else session_id

    def snapshot(self):
        os_windows = json.loads(self.kitty("ls"))
        tmux_sessions = self.tmux_rows(
            "list-sessions",
            "session_id",
            "pid",
            "session_created",
            "session_windows",
            "session_attached",
            "session_name",
        )
        attached = {
            int(pid): (session_id, tty)
            for pid, session_id, tty in self.tmux_rows(
                "list-clients", "client_pid", "session_id", "client_tty"
            )
        }
        self.os_tabs = {}
        kitty_tabs, tmux_tabs, ungrouped = (
            defaultdict(list),
            defaultdict(list),
            defaultdict(list),
        )
        self.origin_tab = None
        for os_window in os_windows:
            for tab in os_window["tabs"]:
                windows = [
                    window for window in tab["windows"] if window["id"] != self.origin
                ]
                if not windows:
                    continue
                primary = max(
                    windows, key=lambda window: window.get("last_focused_at", 0)
                )
                current = len(windows) != len(tab["windows"])
                session = next(
                    (
                        window["session_name"]
                        for window in windows
                        if window.get("session_name")
                    ),
                    "",
                )
                title = (
                    primary["title"]
                    if current and not tab.get("title_overridden")
                    else tab["title"]
                )
                item = Tab(
                    tab["id"],
                    tuple(window["id"] for window in windows),
                    title,
                    session,
                    primary.get("cwd", ""),
                    current,
                    primary.get("last_focused_at", 0),
                )
                self.os_tabs[item.id] = os_window["id"]
                if current:
                    self.origin_tab = item
                # Match actual local clients by PID so existing tmux views and manual client switches are recognized.
                terminal = None
                for window in windows:
                    pids = [
                        window.get("pid"),
                        *(p["pid"] for p in window.get("foreground_processes", [])),
                    ]
                    terminal = next(
                        (attached[pid] for pid in pids if pid in attached), None
                    )
                    if terminal:
                        break
                if terminal:
                    session_id, tty = terminal
                    tmux_tabs[session_id].append((item, tty))
                if session and not session.startswith(TMUX_GROUP):
                    kitty_tabs[session].append(item)
                elif not session and not terminal:
                    ungrouped[os_window["id"]].append(item)
        paths = self.saved_sessions()
        workspaces = [
            Workspace(
                "Kitty",
                session,
                self.label(session),
                grouped_tabs(kitty_tabs.get(session, ())),
                paths.get(session),
            )
            for session in paths.keys() | kitty_tabs.keys()
        ]
        for session_id, server, created, windows, clients, name in tmux_sessions:
            tabs = grouped_tabs(tab for tab, _ in tmux_tabs[session_id])
            tty = next(
                (tty for tab, tty in tmux_tabs[session_id] if tabs and tab == tabs[0]),
                "",
            )
            workspaces.append(
                Workspace(
                    "tmux",
                    session_id,
                    name,
                    tabs,
                    windows=int(windows),
                    clients=int(clients),
                    tty=tty,
                    generation=f"{server}:{created}",
                )
            )
        workspaces.extend(
            Workspace("Kitty", f"window:{window}", "Ungrouped tabs", grouped_tabs(tabs))
            for window, tabs in ungrouped.items()
        )
        return sorted(
            workspaces,
            key=lambda item: (
                not item.current,
                not item.tabs,
                item.name.casefold(),
                item.key,
            ),
        )

    def tmux_windows(self, workspace):
        return self.tmux_rows(
            "list-windows",
            "window_index",
            "window_active",
            "window_panes",
            "window_name",
            target=workspace.id,
        )

    @contextmanager
    def mutation(self):
        # Two Kitty windows can open the picker at once. Recheck state after locking before changing it.
        self.sessions.mkdir(parents=True, exist_ok=True)
        with (self.sessions / ".workspace-lock").open("a") as lock:
            try:
                fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
            except BlockingIOError as error:
                raise WorkspaceError(
                    "Another workspace picker is making a change. Try again."
                ) from error
            yield

    def latest(self, workspace, rows=None):
        for item in self.snapshot() if rows is None else rows:
            if item.key == workspace.key and item.generation == workspace.generation:
                return item
        raise WorkspaceError("This workspace has already changed. Refresh the list.")

    def origin_cwd(self):
        if self.origin_tab:
            cwd = self.origin_tab.cwd
            if cwd and "\n" not in cwd and "\r" not in cwd and Path(cwd).is_dir():
                return cwd
        return str(Path.home())

    def path_for(self, session):
        if not session or Path(session).name != session or session in (".", ".."):
            raise WorkspaceError("The Kitty session name cannot be used as a filename.")
        return self.sessions / f"{session}.kitty-session"

    def focus(self, tab):
        self.kitty("focus-tab", "--match", f"id:{tab.id}")

    def open_file(self, path):
        self.focus(self.origin_tab)
        self.kitty(
            "action",
            "--match",
            f"id:{self.origin}",
            f"goto_session {shlex.quote(str(path))}",
        )

    def attach(self, session_id):
        # A tmux workspace owns exactly one Kitty tab; its child exits on detach and Kitty's normal tmux mappings take over.
        self.kitty(
            "launch",
            "--match",
            f"id:{self.origin_tab.id}",
            "--type=tab",
            "--var",
            "in_tmux=1",
            "--add-to-session",
            f"{TMUX_GROUP}{session_id.removeprefix('$')}",
            "--env",
            "TMUX=",
            "--env",
            "TMUX_PANE=",
            "--",
            self.tmux,
            "attach-session",
            "-t",
            session_id,
        )

    def open(self, workspace):
        with self.mutation():
            item = self.latest(workspace)
            if item.tabs:
                self.focus(item.tabs[0])
            elif item.kind == "tmux":
                self.attach(item.id)
            elif item.path:
                self.open_file(item.path)

    def validate_name(self, name, kind, workspaces, current=None):
        name = name.strip()
        if not re.fullmatch(r"[\w][\w .-]{0,63}", name) or name.startswith(TMUX_GROUP):
            raise WorkspaceError(
                "Use 1–64 letters, numbers, spaces, underscores, dots, or hyphens."
            )
        if kind == "tmux" and "." in name:
            raise WorkspaceError("Use a hyphen in place of a dot in tmux names.")
        if any(
            item.kind == kind
            and item.key != current
            and item.name.casefold() == name.casefold()
            for item in workspaces
        ):
            raise WorkspaceError(f"A {kind} workspace already uses that name.")
        return name

    def create(self, kind, name):
        with self.mutation():
            rows = self.snapshot()
            name = self.validate_name(name, kind, rows)
            cwd = self.origin_cwd()
            if kind == "tmux":
                session_id = self.tmux_command(
                    "new-session",
                    "-d",
                    "-P",
                    "-F",
                    "#{session_id}",
                    "-s",
                    name,
                    "-c",
                    cwd,
                ).strip()
                self.attach(session_id)
            else:
                if any(item.key == ("Kitty", name) for item in rows):
                    raise WorkspaceError(
                        "That name is already a saved Kitty session filename."
                    )
                path = self.path_for(name)
                # Without new_os_window, Kitty loads these tabs in the invoking OS window.
                with path.open("x") as file:
                    file.write(
                        f"# Open this workspace in the current Kitty window.\nlaunch --cwd {shlex.quote(cwd)}\n"
                    )
                self.open_file(path)

    def rename(self, workspace, name):
        with self.mutation():
            rows = self.snapshot()
            item = self.latest(workspace, rows)
            name = self.validate_name(name, item.kind, rows, item.key)
            if item.kind == "tmux":
                self.tmux_command("rename-session", "-t", item.id, name)
            else:
                self.labels.mkdir(exist_ok=True)
                with tempfile.NamedTemporaryFile(
                    mode="w", dir=self.labels, delete=False
                ) as file:
                    file.write(f"{name}\n")
                os.replace(file.name, self.label_path(item.id))

    def save(self, workspace):
        with self.mutation():
            item = self.latest(workspace)
            if not item.tabs:
                raise WorkspaceError(
                    "Open this Kitty workspace before saving its layout."
                )
            path = item.path or self.path_for(item.id)
            # Match every pane by ID so spaces in names work and the picker itself stays out of the layout.
            match = " or ".join(
                f"id:{window}" for tab in item.tabs for window in tab.window_ids
            )
            args = shlex.join(
                ["save_as_session", "--save-only", "--match", match, str(path)]
            )
            before = path.stat().st_mtime_ns if path.exists() else None
            self.kitty("action", "--match", f"id:{self.origin}", args)
            if not path.exists() or path.stat().st_mtime_ns == before:
                raise WorkspaceError("Kitty could not save the layout.")

    def keep_window_open(self, closing_tabs):
        closing_ids = {tab.id for tab in closing_tabs}
        for os_window in {self.os_tabs[tab.id] for tab in closing_tabs}:
            if all(
                tab_id in closing_ids
                for tab_id, window in self.os_tabs.items()
                if window == os_window
            ):
                tab = next(
                    tab for tab in closing_tabs if self.os_tabs[tab.id] == os_window
                )
                self.kitty(
                    "launch",
                    "--match",
                    f"id:{tab.id}",
                    "--type=tab",
                    "--add-to-session=!",
                    "--cwd",
                    str(Path.home()),
                )

    def close_tabs(self, tabs):
        if tabs:
            self.keep_window_open(tabs)
            self.kitty(
                "close-tab", "--match", " or ".join(f"id:{tab.id}" for tab in tabs)
            )

    def close(self, workspace):
        with self.mutation():
            item = self.latest(workspace)
            if item.kind == "tmux":
                if not item.tty:
                    raise WorkspaceError("This workspace has no tmux client in Kitty.")
                self.keep_window_open(
                    tuple(
                        tab
                        for tab in item.tabs[:1]
                        if tab.session.startswith(TMUX_GROUP)
                    )
                )
                self.tmux_command("detach-client", "-t", item.tty)
            else:
                self.close_tabs(item.tabs)

    def delete(self, workspace):
        with self.mutation():
            item = self.latest(workspace)
            if item.kind == "tmux":
                self.keep_window_open(
                    tuple(
                        tab for tab in item.tabs if tab.session.startswith(TMUX_GROUP)
                    )
                )
                self.tmux_command("kill-session", "-t", item.id)
            else:
                label = self.label_path(item.id)
                if item.path or label.exists():
                    # Archive the layout and its display name together so either can be recovered.
                    trash = self.sessions / ".trash" / uuid4().hex
                    trash.mkdir(parents=True)
                    if item.path:
                        item.path.rename(trash / item.path.name)
                    if label.exists():
                        label.rename(trash / label.name)
                self.close_tabs(item.tabs)

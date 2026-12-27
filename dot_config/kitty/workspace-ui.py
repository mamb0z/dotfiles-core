# /// script
# requires-python = ">=3.11"
# dependencies = ["textual==8.2.8"]
# ///

import asyncio
from functools import partial
from typing import ClassVar

from rich.text import Text
from textual import on, work
from textual.app import App, ComposeResult
from textual.binding import Binding
from textual.containers import Horizontal, Vertical, VerticalScroll
from textual.screen import ModalScreen
from textual.widgets import Button, DataTable, Footer, Input, Label, Select, Static
from workspace_backend import Workspace, WorkspaceBackend, WorkspaceError


# Textual owns layout, focus, and the dialogs; subprocess calls stay off its event loop.
class NameDialog(ModalScreen[tuple[str, str] | None]):
    BINDINGS: ClassVar = [Binding("escape", "dismiss", show=False)]

    def __init__(self, workspace: Workspace | None = None):
        super().__init__()
        self.workspace = workspace

    def compose(self) -> ComposeResult:
        with Vertical(classes="dialog"):
            yield Label(
                "Rename workspace" if self.workspace else "New workspace",
                classes="dialog-heading",
            )
            if not self.workspace:
                yield Select(
                    [("Kitty tabs", "Kitty"), ("tmux session", "tmux")],
                    value="Kitty",
                    allow_blank=False,
                )
            yield Input(
                self.workspace.name if self.workspace else "",
                placeholder="Workspace name",
                id="name",
            )
            with Horizontal(classes="dialog-buttons"):
                yield Button("Cancel", id="cancel")
                yield Button(
                    "Rename" if self.workspace else "Create",
                    id="confirm",
                    variant="primary",
                )

    def on_mount(self) -> None:
        self.query_one(Input).focus()

    @on(Input.Submitted)
    def accept_name(self) -> None:
        kind = (
            self.workspace.kind if self.workspace else str(self.query_one(Select).value)
        )
        self.dismiss((kind, self.query_one(Input).value))

    @on(Button.Pressed)
    def choose_button(self, event: Button.Pressed) -> None:
        if event.button.id == "confirm":
            self.accept_name()
        else:
            self.dismiss(None)


class ConfirmDialog(ModalScreen[bool]):
    BINDINGS: ClassVar = [Binding("escape", "dismiss", show=False)]

    def __init__(self, heading, description, confirm):
        super().__init__()
        self.heading, self.description, self.confirm = heading, description, confirm

    def compose(self) -> ComposeResult:
        with Vertical(classes="dialog"):
            yield Label(self.heading, classes="dialog-heading", markup=False)
            yield Static(self.description, markup=False)
            with Horizontal(classes="dialog-buttons"):
                yield Button("Cancel", id="cancel")
                yield Button(self.confirm, id="confirm", variant="error")

    @on(Button.Pressed)
    def choose_button(self, event: Button.Pressed) -> None:
        self.dismiss(event.button.id == "confirm")


class WorkspacePicker(App[None]):
    # Kitty reserves Ctrl+P for its own shortcut sequences.
    ENABLE_COMMAND_PALETTE = False
    CSS = """
    Screen { background: $background; }
    #body { padding: 1 2 0 2; height: 1fr; }
    #heading { text-style: bold; color: $accent; height: 1; }
    #summary { color: $text-muted; height: 1; margin-bottom: 1; }
    /* Give the workspace list the full height until search is requested. */
    #search { display: none; margin-bottom: 1; border: round $surface-lighten-2; }
    #search:focus { border: round $accent; }
    #main { height: 1fr; }
    #sessions { width: 55%; height: 1fr; border: round $surface-lighten-2; }
    #sessions:focus { border: round $accent; }
    #preview { width: 45%; height: 1fr; margin-left: 1; padding: 0 2; border: round $surface-lighten-2; }
    #status { height: 1; color: $text-muted; }
    #status.error { color: $error; }
    .compact #sessions { width: 1fr; }
    .compact #preview { display: none; }
    ModalScreen { align: center middle; background: $background 65%; }
    .dialog { width: 62; max-width: 96%; height: auto; background: $panel; padding: 1 2;
              border: round $accent; }
    .dialog-heading { text-style: bold; margin-bottom: 1; }
    .dialog Select { margin-bottom: 1; }
    .dialog-buttons { height: auto; margin-top: 1; align-horizontal: right; }
    .dialog-buttons Button { margin-left: 1; }
    """
    BINDINGS: ClassVar = [
        Binding("enter", "open_workspace", "Open", priority=True),
        Binding("escape", "back", "Back"),
        Binding("slash", "search", "Find", key_display="/"),
        Binding("ctrl+f", "search", show=False),
        Binding("ctrl+n", "new", "New", priority=True),
        Binding("ctrl+r", "rename", "Rename", priority=True),
        Binding("ctrl+s", "save", "Save layout", priority=True),
        Binding("ctrl+d", "close_view", "Close view", priority=True),
        Binding("ctrl+x", "delete_workspace", "Delete", priority=True),
        Binding("ctrl+l", "reload", "Refresh", show=False, priority=True),
        Binding("down", "focus_list", show=False),
    ]

    def __init__(self, backend: WorkspaceBackend):
        super().__init__()
        self.backend = backend
        self.workspaces: list[Workspace] = []
        self.filtered: list[Workspace] = []
        self.busy = False

    def compose(self) -> ComposeResult:
        with Vertical(id="body"):
            yield Label("Workspaces", id="heading")
            yield Static("", id="summary")
            yield Input(placeholder="Find a Kitty or tmux workspace", id="search")
            with Horizontal(id="main"):
                yield DataTable(
                    cursor_type="row",
                    zebra_stripes=True,
                    show_row_labels=False,
                    id="sessions",
                )
                with VerticalScroll(id="preview"):
                    yield Static("", id="details")
            yield Static("", id="status", markup=False)
        yield Footer()

    def on_mount(self) -> None:
        table = self.query_one(DataTable)
        table.add_columns("Workspace", "Type", "State")
        # The picker opens ready for arrow keys and Enter.
        table.focus()
        self.action_reload()

    def on_resize(self, event) -> None:
        self.screen.set_class(event.size.width < 86, "compact")

    def check_action(self, action, parameters):
        # Modal controls keep their normal focus navigation; workspace shortcuts act on the underlying list.
        if isinstance(self.screen, ModalScreen) and action in {
            "back",
            "open_workspace",
            "search",
            "new",
            "rename",
            "save",
            "close_view",
            "delete_workspace",
            "reload",
            "focus_list",
        }:
            return False
        return super().check_action(action, parameters)

    def status(self, message="", *, error=False) -> None:
        status = self.query_one("#status", Static)
        status.set_class(error, "error")
        status.update(message)

    def refresh_rows(self) -> None:
        previous = self.selected()
        table = self.query_one(DataTable)
        query = self.query_one(Input).value.casefold().split()
        self.filtered = [
            item
            for item in self.workspaces
            if all(
                word in f"{item.name} {item.kind} {item.status}".casefold()
                for word in query
            )
        ]
        table.clear()
        for item in self.filtered:
            label = Text(item.name, style="bold" if item.current else "")
            label.truncate(30, overflow="ellipsis")
            kind = Text(item.kind, style="cyan" if item.kind == "Kitty" else "magenta")
            state = Text(item.status, style="bold green" if item.current else "dim")
            table.add_row(label, kind, state)
        index = next(
            (
                i
                for i, item in enumerate(self.filtered)
                if previous and item.key == previous.key
            ),
            0,
        )
        if self.filtered:
            table.move_cursor(row=index)
        self.query_one("#summary", Static).update(
            f"{len(self.filtered)} of {len(self.workspaces)} workspaces"
        )
        self.show_details(self.filtered[index] if self.filtered else None)

    def selected(self):
        cursor = self.query_one(DataTable).cursor_row
        return self.filtered[cursor] if 0 <= cursor < len(self.filtered) else None

    @on(Input.Changed, "#search")
    def filter_changed(self) -> None:
        self.refresh_rows()

    @on(DataTable.RowHighlighted)
    def row_highlighted(self) -> None:
        self.show_details(self.selected())

    @on(DataTable.RowSelected)
    def open_selected(self) -> None:
        self.action_open_workspace()

    def action_open_workspace(self) -> None:
        if item := self.selected():
            self.submit(partial(self.backend.open, item), leave=True)

    @work(exclusive=True, group="details")
    async def show_details(self, item: Workspace | None) -> None:
        panel = self.query_one("#details", Static)
        if item is None:
            panel.update(
                "No matches."
                if self.workspaces
                else "Press Ctrl+N to create a workspace."
            )
            return
        details = Text(item.name, style="bold")
        details.append(f"\n{item.kind}  /  {item.status}\n", style="dim")
        if item.kind == "tmux":
            details.append(
                f"\n{item.windows} windows · {item.clients} clients\n", style="dim"
            )
            panel.update(details.copy())
            try:
                windows = await asyncio.to_thread(self.backend.tmux_windows, item)
            except WorkspaceError:
                return
            for index, active, panes, title in windows:
                details.append(
                    f"\n{'●' if active == '1' else ' '} {index}  {title}",
                    style="bold" if active == "1" else "",
                )
                details.append(
                    f"  {panes} {'pane' if panes == '1' else 'panes'}", style="dim"
                )
        elif item.tabs:
            details.append(f"\n{len(item.tabs)} Kitty tabs\n", style="dim")
            for tab in item.tabs:
                details.append(f"\n{'●' if tab.current else ' '} {tab.title}")
        if item.path:
            details.append(f"\n\n{item.path.name}", style="dim")
        panel.update(details)

    def submit(self, operation, message="", *, leave=False) -> None:
        if self.busy:
            return
        self.busy = True
        self.status("Working…")
        self.run_worker(self.perform(operation, message, leave))

    async def perform(self, operation, message, leave) -> None:
        try:
            await asyncio.to_thread(operation)
            if leave:
                self.exit()
                return
            self.workspaces = await asyncio.to_thread(self.backend.snapshot)
            self.refresh_rows()
            self.status(message)
        except (WorkspaceError, OSError) as error:
            self.status(str(error), error=True)
        finally:
            self.busy = False

    def action_search(self) -> None:
        search = self.query_one("#search", Input)
        search.display = True
        search.focus()

    def action_back(self) -> None:
        search = self.query_one("#search", Input)
        # Esc first restores the full list so the workspace picker stays open.
        if search.display:
            search.value = ""
            search.display = False
            self.action_focus_list()
        else:
            self.exit()

    def action_focus_list(self) -> None:
        self.query_one(DataTable).focus()

    def action_reload(self) -> None:
        self.submit(lambda: None)

    def action_new(self) -> None:
        if not self.busy:
            self.push_screen(
                NameDialog(),
                lambda result: (
                    result
                    and self.submit(partial(self.backend.create, *result), leave=True)
                ),
            )

    def managed_selection(self):
        item = self.selected()
        if item is None or item.id.startswith("window:") or self.busy:
            return None
        return item

    def action_rename(self) -> None:
        if item := self.managed_selection():
            self.push_screen(
                NameDialog(item),
                lambda result: (
                    result
                    and self.submit(
                        partial(self.backend.rename, item, result[1]),
                        "Workspace renamed.",
                    )
                ),
            )

    def action_save(self) -> None:
        if (item := self.managed_selection()) and item.kind == "Kitty":
            self.submit(partial(self.backend.save, item), "Kitty layout saved.")

    def confirm(self, item, title, description, button, action, message) -> None:
        self.push_screen(
            ConfirmDialog(f"{title} {item.name}?", description, button),
            lambda yes: (
                yes and self.submit(partial(action, item), message, leave=item.current)
            ),
        )

    def action_close_view(self) -> None:
        if (item := self.managed_selection()) and item.tabs:
            if item.kind == "tmux":
                # Kitty can keep the overlay alive after its tmux parent exits. Dismiss it with that view.
                self.submit(
                    partial(self.backend.close, item),
                    "tmux client detached.",
                    leave=item.current,
                )
            else:
                self.confirm(
                    item,
                    "Close",
                    "Closes the Kitty tabs and their processes. The saved layout stays available.",
                    "Close tabs",
                    self.backend.close,
                    "Kitty workspace closed.",
                )

    def action_delete_workspace(self) -> None:
        if item := self.managed_selection():
            if item.kind == "tmux":
                self.confirm(
                    item,
                    "End",
                    "Ends the tmux session and every process in its windows, including other clients.",
                    "End session",
                    self.backend.delete,
                    "tmux session ended.",
                )
            else:
                self.confirm(
                    item,
                    "Remove",
                    "Closes the Kitty tabs and moves the saved layout to the session trash.",
                    "Remove workspace",
                    self.backend.delete,
                    "Kitty workspace removed.",
                )


if __name__ == "__main__":
    WorkspacePicker(WorkspaceBackend()).run()

import os
import shutil
import subprocess
from pathlib import Path

from kittens.tui.handler import kitten_ui
from kitty.constants import config_dir, kitten_exe


# Give the overlay its own Kitty connection so it can query windows while Textual owns the terminal.
@kitten_ui(
    allow_remote_control=True,
    remote_control_password="ls action focus-tab launch close-tab",
)
def main(args):
    uv = shutil.which("uv") or Path.home() / ".local/bin/uv"
    picker = Path(config_dir) / "workspace-ui.py"
    env = {
        **os.environ,
        "KITTY_RC_PASSWORD": main.password,
        "WORKSPACE_KITTEN": kitten_exe(),
    }
    # Mark only this overlay so Kitty passes the picker keys through to Textual.
    print("\033]1337;SetUserVar=workspace_picker=MQ==\a", end="", flush=True)
    try:
        result = subprocess.run(
            [uv, "run", "--script", str(picker)],
            check=False,
            env=env,
            pass_fds=(main.rc_fd,),
        )
        if result.returncode == 0:
            return
    except OSError as error:
        print(f"Could not start the workspace picker with uv: {error}")
    input("Press Enter to close the workspace picker.")

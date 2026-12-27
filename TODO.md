# TODO

<!-- Completed work is removed so this file stays focused on open follow-ups. -->

<!-- Verify that FFF's experimental preview toggle and resizing remain comfortable in daily use. -->

- [ ] Try the experimental FFF preview toggle and adaptive width; if it does not work well, simplify to preview disabled by default.

<!-- Evaluate the new highlighting integration during regular blame review. -->

- [ ] Try out diffs.nvim.

<!-- Revisit scrolling behavior when the option becomes available in the stable release. -->

- [ ] Try the `scrolloffpad` option in Neovim 0.13.

<!-- Custom snippet files and their editor were removed together. -->

- [ ] Revisit custom Neovim snippets and decide how to store, edit, and complete them.

<!-- Yazi supports only parent/current/preview in its built-in manager layout. -->

- [ ] Prototype a custom Yazi manager renderer with grandparent, parent, current, and preview columns.

<!-- These remain candidates only when their repeated workflows justify a persistent mode. -->

- [ ] Add a debugging Hydra for continue, stepping, breakpoints, restart, and termination.
- [ ] Add a diagnostics Hydra for navigation, severity filtering, and diagnostic details.

<!-- One tab per agent and project seems enough while agents mostly explain code and make very small edits. -->

- [ ] Keep testing Sidekick agent tabs in daily use (restore, titles, scrolling). Decide whether one Claude tab and one Codex tab per project is enough, or whether to support several chats.

<!-- tmux keeps chats running after Neovim closes, but it adds another terminal layer between Neovim and the agent. -->

- [ ] Decide whether tmux should stay as Sidekick's backend. Compare it with Rex, Zellij, zmx, and running without a multiplexer.

<!-- Long tasks on a server die with the ssh connection when only the local side runs tmux. Plain ssh from a local tmux pane currently skips the server-side tmux that kitty's ssh helper attaches (always named `main`). -->

- [ ] Run tmux on the server too when Ctrl+M connects from a local tmux pane.
  - Attach to or create a server session with a unique, stable name for that local pane or tab, so each one gets its own. Fall back to a normal shell if the server has no tmux.
  - Remember the host and server session name with the local session, so restoring the local session can ssh back in and reattach to the same server session.
  - Decide how nested tmux should behave: which side gets the prefix and the Ctrl shortcuts, whether to hide the server's status bar, and when to clean up old server sessions.

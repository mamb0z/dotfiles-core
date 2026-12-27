# TODO

<!-- Completed work is removed so this file stays focused on open follow-ups. -->

<!-- Verify that FFF's experimental preview toggle and resizing remain comfortable in daily use. -->

- [ ] Try the experimental FFF preview toggle and adaptive width; if it does not work well, simplify to preview disabled by default.

<!-- Evaluate the new highlighting integration during regular blame review. -->

- [ ] Try out diffs.nvim.

<!-- Revisit scrolling behavior when the option becomes available in the stable release. -->

- [ ] Try the `scrolloffpad` option in Neovim 0.13.

<!-- Yazi supports only parent/current/preview in its built-in manager layout. -->

- [ ] Prototype a custom Yazi manager renderer with grandparent, parent, current, and preview columns.

<!-- These remain candidates only when their repeated workflows justify a persistent mode. -->

- [ ] Add a debugging Hydra for continue, stepping, breakpoints, restart, and termination.
- [ ] Add a diagnostics Hydra for navigation, severity filtering, and diagnostic details.

<!-- One tab per agent and project seems enough while agents mostly explain code and make very small edits. -->

- [ ] Keep testing Sidekick agent tabs in daily use (restore, titles, scrolling). Decide whether one Claude tab and one Codex tab per project is enough, or whether to support several chats.

<!-- tmux keeps chats running after Neovim closes, but it adds another terminal layer between Neovim and the agent. -->

- [ ] Decide whether tmux should stay as Sidekick's backend. Compare it with Rex, Zellij, zmx, and running without a multiplexer.

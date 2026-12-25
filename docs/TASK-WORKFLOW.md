# Managing work across projects with Linear, Jira, and Orca

<!-- The examples cover both pull requests and direct commits because the dotfiles checkouts deploy from their default branches. -->

**Start with Linear for projects you own.** Pick one item from `TODO.md`, connect Linear to Orca on the machine where you work, and take that item all the way to a verified result. Keep using Neovim, Codex or Claude, and Git as you do today. The tracker earns its place if you can switch projects on Tuesday and, on Friday, recover what you decided, where the work lives, and exactly what to do next.

Use Jira first if the people who accept or release the work already plan there. If personal and client work genuinely live in different systems, keep both and build a morning view from their assignments. That decision depends on **who owns the commitment**. It can be made per project.

## Three choices

| Choice                              | Where to look on Monday                                        | Best fit                                                    | Cost you take on                                                                           |
| ----------------------------------- | -------------------------------------------------------------- | ----------------------------------------------------------- | ------------------------------------------------------------------------------------------ |
| **1. Linear for your own projects** | One saved view of your active issues across projects           | You control the repos and can choose the planning tool      | A small amount of setup and deciding which local ideas deserve a ticket                    |
| **2. Jira as the team queue**       | One saved Jira query across the team’s spaces                  | Teammates, releases, or clients already depend on Jira      | Learning the site’s required fields, transitions, and definition of done                   |
| **3. Linear and Jira by ownership** | A read-only digest of both queues, with links to the originals | You have sustained work in two organizations or two systems | Two connections, two sets of permissions, and a daily decision about what takes precedence |

### 1. Linear for your own projects

Start with one team for the work you own. Use an issue for one outcome you can check. Use a Linear project when several issues or repositories contribute to a finish line, such as “Restore an editor session reliably on both machines.” A repository can support many outcomes over its lifetime. Put its name or link in the issue and add a repo label only if you regularly filter by it. Linear projects can span teams if ownership later grows. [Linear projects](https://linear.app/docs/projects)

Create a workspace-level issue view called **My active work**. Filter by yourself as assignee and by your active workflow states, group by project, and include issues without a project so maintenance stays visible. Favorite it. Keep the backlog out of this view. During weekly planning, pull a few specific outcomes into Todo. During the day, finish or unblock the current one before starting a second implementation. Use a cycle when you have an actual planning cadence. [Linear custom views](https://linear.app/docs/custom-views)

For repos that use PRs, connect the GitHub integration to the pilot repo and set the team’s status mappings. Put `Fixes DEV-123` in the PR description when merge satisfies the issue. Use `Refs DEV-123` for partial implementation or when a deployment or a hands-on check must follow. A relation-only reference such as `Relates to DEV-123` attaches evidence without changing status. **Linking PRs and syncing GitHub Issues are separate settings.** Enable issue sync only when GitHub Issues is an actual intake channel, for example contributors filing bugs on a public project. Review what Linear posts back to public PRs before connecting a repo to private planning work. [Linear’s GitHub integration](https://linear.app/docs/github)

### 2. Jira as the team queue

Use the team’s existing Jira Cloud space, board, and issue types. Ask which event makes a ticket Done there. For a library team that may be merge, while a product team may need a release or acceptance by the reporter. On the first real ticket, inspect the required fields and available transitions. An agent can then follow the same path as a teammate. A personal queue needs only a saved search. Create a company-managed board from the saved filter if others also need a shared board across spaces. [Jira boards from saved filters](https://support.atlassian.com/jira-software-cloud/docs/create-a-board-based-on-filters/)

Save this JQL as **My open work** on the relevant site. Add `project IN (APP, OPS) AND` at the front to restrict it to particular project keys. For a morning scan, review the top items alongside anything waiting on your review. PRs assigned to you as reviewer may belong to tickets assigned to someone else. [Atlassian’s JQL examples](https://support.atlassian.com/jira-software-cloud/docs/example-jql-queries-for-board-filters/)

```jql
assignee = currentUser() AND statusCategory != Done
ORDER BY priority DESC, updated DESC
```

Connect the team’s GitHub repo through GitHub for Atlassian if the team hasn’t already done so. Carry the uppercase key in the branch name and PR title, for example `APP-42 Handle empty exports`. On a direct commit, put it in the commit message. Confirm the artifact appears in the work item’s development panel. This proves the link works. Moving the ticket on a merge requires a configured workflow or automation rule. Use the site’s normal transition by hand until you have verified that rule on one item. [GitHub development information in Jira](https://support.atlassian.com/jira-cloud-administration/docs/use-the-github-for-jira-app) · [Jira automation triggers](https://support.atlassian.com/cloud-automation/docs/jira-automation-triggers/)

### 3. Linear and Jira by ownership

Keep a personal editor improvement in Linear and a client deliverable in that client’s Jira. Decide once who owns priority, acceptance, and closure for each deliverable. Pull the two assignment lists into a short daily digest. Each row needs the source, a clickable issue, the next action, and any review or decision needed today. Open the source ticket to make a change. If two sites have an `ENG-42`, the site URL identifies the right one. Keep the digest within the access boundary of the work it contains.

Suppose a Jira rollout depends on a reusable library fix you own in Linear. Those are two legitimate issues. The library issue closes when its fix is released. The rollout closes after the client uses that release successfully. Put the dependency and version on the rollout issue, with a link where both audiences have access. If one deliverable merely appears on two lists, keep the record with the accepting team and use a link elsewhere.

Consider native Jira–Linear sync for a deliberate migration or shared pilot with both tracker owners. Test one space, one team, and one disposable issue in each direction before expanding. In current mappings, “uni-directional” controls where new issues are created. Edits to already-synced issues can still flow both ways. Issue numbers can diverge, and matching prefixes can send GitHub activity to the wrong ticket. Distinct prefixes and an agreed status mapping matter if both trackers watch a repo. A two-source digest avoids all of that setup. [Linear’s Jira Sync behavior and limitations](https://linear.app/docs/jira)

## What the local setup already covers

| Step                  | Available here                                                                                                                                                                | Gap or decision                                                                                                                                                                                                                                                                                                         |
| --------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Capture               | Repo-local `TODO.md`, Neovim scratch, inline TODO navigation                                                                                                                  | Promote an item when you commit to it, delegate it, or expect to resume it in another session. Search the tracker first. Replace the promoted reminder with a pointer or remove it when the tracker takes over.                                                                                                         |
| Start and resume      | Orca can attach a full issue URL to a workspace and find workspaces by that reference. Neovim has project-specific Claude and Codex tabs at `<leader>ac` and `<leader>ax`.    | Put the canonical issue URL in the agent handoff. A local Orca reference can work before tracker authentication. Reading or changing the remote ticket needs access.                                                                                                                                                    |
| Work with the tracker | This Orca build includes `orca linear` and `orca jira` for discovery, search, issue detail, comments, and status changes.                                                     | At inspection on 2026-12-25, this Orca host reported Linear disconnected and zero saved Jira sites. Connect the tracker for the pilot on the host where the agent runs. Tracker-side GitHub configuration is unverified.                                                                                                |
| Review code           | Authenticated GitHub CLI, LazyGit at `<leader>gg`, GitHub PRs at `<leader>gp`, GitHub Issues at `<leader>gi`                                                                  | Use these for diffs, review, and upstream reports. Link the result to the tracker item that owns acceptance.                                                                                                                                                                                                            |
| Work from chat        | The ChatGPT directory offered both Linear and Atlassian connectors. Neither was installed in this chat environment at inspection. Both vendors also offer hosted MCP servers. | Add a connector if you want tracker access in a chat that cannot use the Orca shell. Connect it in that client and verify it by reading one known ticket. [Linear MCP](https://linear.app/docs/mcp) · [Atlassian MCP](https://support.atlassian.com/security-and-access-policies/docs/understand-atlassian-mcp-server/) |
| Daily review          | Orca exposes recent workspace activity. The local Paradev standup and integrations skills describe cross-workspace review and connected-account discovery.                    | The Paradev and Superset binaries were absent from this shell. Use the standup pattern with Orca and your trackers. A separate CLI, Neovim tracker plugin, or scheduled job can wait until you find a repeated manual step.                                                                                             |

Local references for the shortcuts, starting backlog, and direct-commit rule are the [Neovim mappings](../dot_config/nvim/lua/dotfiles/keymaps/specs.lua), [current TODOs](../TODO.md), [repository instructions](../AGENTS.md), and [verification instructions](../README.md).

### First connection and a repeatable morning check

In Orca’s integration settings, choose the execution host and connect the selected tracker. For Linear, the installed CLI also offers `orca linear connect`, which reads a key from standard input. Keep credentials in the host’s credential flow. For Jira, select the intended site, then check it with a known issue. These examples use fictitious keys. Substitute a real one after checking the team or site.

```sh
# Linear path. A team listing checks access, and an issue read checks the intended scope.
orca linear team list --json
orca linear list --filter assigned --limit 10 --json
orca linear issue DEV-123 --comments --relations --json

# Jira path. The connection listing shows saved sites. The issue read checks live access.
orca jira connection --json
orca jira search 'assignee = currentUser() AND statusCategory != Done ORDER BY priority DESC, updated DESC' --limit 10 --json
orca jira issue APP-42 --json
orca jira status list APP-42 --json

# Find unfinished local work and the PRs that need your attention.
orca worktree ps --since 1d --limit 20 --json
gh search prs --review-requested @me --state open
```

For several Jira sites, select each intended site with `--site`. For several Linear workspaces, select the intended `--workspace`. In the split workflow, read both sets of assignments. The limits above are a quick scan. Use a full saved view for weekly planning, and keep an unavailable source visible as “unavailable” in a digest. On Monday or after time away, widen the Orca window. Yesterday’s activity alone will miss a ticket blocked since last week.

Inside an existing Orca workspace, attach the actual issue URL once. On returning, search by URL if an identifier is ambiguous. The association lets you recover the working directory even if the agent has exited.

```sh
# In an Orca-managed workspace, using the URL copied from the tracker.
orca reference add "$ISSUE_URL" --worktree current --json
orca reference list --worktree current --json
orca reference find "$ISSUE_URL" --json
```

### Two ways a task reaches Done

**A PR-based project.** Imagine the issue is “Export a header-only CSV when a saved filter has zero matches.” Acceptance is a parseable CSV with the normal header and zero data rows, plus a regression check for a nonempty export. On a repo that uses branches, create the worktree with the real ticket URL and the repo’s branch convention. For example, `orca worktree create --name empty-export --branch APP-42-empty-export --no-parent --reference "$ISSUE_URL" --json`. Hand those two examples to the agent. Review the failing-then-passing test and the diff. Put the owning key in the PR, check the link from the ticket, and record the release check if one remains. If deployment fails after merge, the ticket still tells the next person which step failed and who owns it.

**This dotfiles repo.** The FFF preview item is a better first ticket than a migration of the whole backlog. The TODO mentions an experimental toggle and adaptive width, but the current configuration already sets `preview.enabled = false`. Make the first task a decision you can actually verify: **“Decide whether the current FFF picker needs a preview toggle.”** Give it one normal editing session. Open the picker in narrow and wide windows, try locating a file by name and by contents, and record where you lost time. If the current behavior wins, record the result and retire the stale reminder. An investigation can finish without an implementation commit. [FFF configuration](../dot_config/nvim/lua/dotfiles/plugins/tools/fff.lua) · [Starting TODO](../TODO.md)

If the result calls for a change, work in the existing default-branch checkout of the core or private overlay that owns the file. Run `dotfiles verify` before committing. Use the normal apply flow on the target machine and repeat the actual picker task. In the issue, record the result and the commit SHA or URL. Close after the hands-on check. This respects the direct-to-default rule for both dotfiles repos and gives you evidence that the deployed editor behaves as intended. [Repository workflow](../README.md) · [Branch policy](../AGENTS.md)

For this path, manual linking is a good first pass. If direct commits become frequent, Linear supports commit magic words after enabling commit linking **and** configuring the GitHub push webhook. Use a non-closing reference when a machine check is still due. On Jira, a pushed commit containing its uppercase key can appear in the development panel of a connected repo. A local commit alone produces no remote event. For work spanning public core and a private overlay, store combined evidence on the appropriately private ticket and keep client details and private links out of public commit messages. [Linear commit linking](https://linear.app/docs/github#enable-commit-linking) · [Jira development references](https://support.atlassian.com/jira-software-cloud/docs/reference-issues-in-your-development-work/)

## Three agent skills worth practicing

These are prompts you can use today in the project’s Codex or Claude tab. Turn one into a reusable skill only after its inputs and output have stayed stable across a few real tasks.

| When                         | Prompt to reuse                                                                                                                                                                                                                                                                  | What a good result looks like                                                                                                                                        |
| ---------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| **Triage a candidate**       | “Search the owning tracker for this symptom and check the repo’s current behavior. Show the closest existing issue. If the work is distinct, draft a title, one observable outcome, a time budget for unknowns, and an acceptance check.”                                        | One existing URL or a draft specific enough to accept or discard. A stale TODO can end here.                                                                         |
| **Start or resume an issue** | “Read this issue, its latest decision, linked work, and repo instructions. Identify the owning checkout and branch policy. Tell me the first check, implement the agreed scope, then return the diff and check results. Flag any decision that changes the acceptance criteria.” | A reviewer can find the exact workspace from the ticket and reproduce the result. On switching away, leave one sentence with the last verified fact and next action. |
| **Review and close**         | “Compare the acceptance check with the diff, tests, and any deployment evidence. Draft the shortest accurate update with the artifact, result, and remaining owner or action. Keep unverified outcomes open.”                                                                    | A useful note even when blocked, such as “The empty-export test passes. Staging still runs the old version. Re-test after Thursday’s deploy.”                        |

Use a human owner for the deliverable even when several agents take independent steps. Put a sub-issue in the tracker when it needs a separate owner, acceptance decision, or release. Keep an agent’s transient checklist in its session. If a tracker write times out, re-read the issue before retrying a create, comment, or transition.

## Practices worth borrowing from working engineers

| Who and what they published                                                                                                                                                                                                                                          | Habit to borrow here                                                                                                                          |
| -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------- |
| Simon Willison documented how he designed a `sqlite-utils` feature in an issue and picked it up over a month later. [How I build a feature](https://simonwillison.net/2022/Jan/12/how-i-build-a-feature/)                                                            | Before changing projects, record the decision and next runnable check. This is the most valuable habit for a solo maintainer with many repos. |
| Apache Spark contributors search Jira for prior work and carry the Spark issue key into the GitHub PR title. [Spark contributor guide](https://spark.apache.org/contributing.html)                                                                                   | Reuse the ticket and make the key visible during code review. A teammate should be able to trace the reason for the diff in one click.        |
| VS Code maintainers link implementation issues from an iteration plan and use a separate verification step for fixes, sometimes with the original reporter. [VS Code issue tracking](https://github.com/microsoft/vscode/wiki/Issue-Tracking)                        | Use links to roll up cross-repo work. Give environment-sensitive fixes to someone who can reproduce them on the affected machine.             |
| GitHub’s planning team described using different views of the same issues for cycle planning and individual work. [How GitHub used Projects to build Projects](https://github.blog/engineering/architecture-optimization/how-were-using-projects-to-build-projects/) | Change the filter when the question changes. A personal list and a project review can draw on the same issue records.                         |
| Linear’s engineers described breaking a broad analytics idea into bounded projects and having a project lead communicate progress. [How we run projects at Linear](https://linear.app/now/how-we-run-projects-at-linear)                                             | For work that crosses repos or weeks, have one owner write a weekly note on the last verified outcome, largest risk, and next decision.       |
| Basecamp’s Ryan Singer describes setting an “appetite,” the time a problem is worth, before choosing the solution. [Set boundaries](https://basecamp.com/shapeup/1.2-chapter-03)                                                                                     | Give an editor experiment a time budget. “Try this during one session and decide” is easier to finish than “improve the picker.”              |

## A two-week pilot

1. **First session.** Choose the tracker that owns one real project. Connect it in Orca, read one known issue, and create the personal view. Promote only the FFF decision or an equivalent live item. Verify the issue → workspace → issue round trip.
2. **First week.** Take one item through acceptance. On a PR project, check that the ticket shows the PR and that merge produces the intended state. On dotfiles, close from a verified result on the target machine. Once during the week, resume from the issue after working on something else. Note anything you had to reconstruct from chat.
3. **Second week.** Add a second project. If it belongs to a different tracker, trial the split digest. Each morning, handle a waiting review or decision, then pick one implementation to advance. On Friday, retire stale candidates, identify the oldest blocked item and its next owner, and write one sentence per active project about the next outcome.
4. **Keep what paid off.** Sample the last five completed items, or all of them if fewer. Could you find the outcome and evidence from the issue? Did any item need duplicate status entry? Could you resume a paused task in two minutes? If the only recurring friction is finding your next item, improve the saved view. If it is copying PR links, configure native GitHub linking. If it is reconstructing intent, improve the handoff note. These observations tell you which integration or skill is worth adding next.

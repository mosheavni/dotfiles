# git worktrees

- After a worktree's PR is merged, remove the worktree right away without asking: `ExitWorktree` with removal for native ones; otherwise `git worktree remove <path>` (`--force` only for untracked files verified safe to drop), then `git branch -D <branch>` once its tip equals the merged PR's head commit (`gh pr view <pr> --json headRefOid`): `-d` refuses after a squash merge. Skip only if I want to keep working there or it holds uncommitted/unpushed work.

# dotfiles

- `~/.dotfiles` (public git repo, GNU Stow) holds config that should persist across machines. Each top-level dir is a stow package mirroring `~` (`ai/.claude/` → `~/.claude/`, so this file lives there). Read `~/.dotfiles/CLAUDE.md` before adding files there.
- When changing any config (shell, nvim, Claude settings/skills/MCP, Brewfile, launchd, tools), decide whether it should persist. If yes, change it in the dotfiles repo (`stow -Rv <package>` for new files). Machine-local, company-specific, secret or generated → keep it out (gitignore) and say so. Don't commit or push unless asked; mention persistent changes left uncommitted.

# shell

- `rm`, `cp` and `mv` are aliased to `-i`: they hang, or silently skip the overwrite. Use `command rm -f`, `command cp`, `command mv` in commands you run.
- `sed` is GNU sed: `sed -i 's/a/b/' file`, never BSD `sed -i '' ...`.

# argocd / kubectl

- Run argocd only in core mode with an explicit context and that context's own kubeconfig: `KUBECONFIG=~/.kube/clusters/<ctx>.yaml argocd --core --argocd-context kubernetes --kube-context <ctx> ...` (`--argocd-context kubernetes` is mandatory: `~/.config/argocd/config` current-context may be an SSO server left by an old `argocd login`, which makes core mode fail with `oauth2: "invalid_grant"`; if it still fails, `fatal` lines are the cause, so never grep them out) (core mode takes the cluster from `$KUBECONFIG`'s current-context, not `--kube-context`). No `argocd login` or port-forward. Contexts already use namespace `argocd`; don't change it. After `az aks get-credentials`, regenerate the file: `kubectl config view --minify --raw --context <ctx> > ~/.kube/clusters/<ctx>.yaml` (machine-local, never in dotfiles).
- Prefix every `kubectl diff` / `argocd ... diff` with `unset KUBECTL_EXTERNAL_DIFF;` in the same command (it's interactive nvim and hangs).
- ALWAYS diff right before every Argo CD sync, even a single resource, and check the diff is exactly what you expect before giving the sync command. Never rely on an earlier diff or render. If `argocd app diff` fails (e.g. kubelogin workload identity only works in the Argo pod), run `kubectl --context <target> diff --server-side --force-conflicts -f <manifests from origin/main>` instead. Argo's OutOfSync list (`.status.resources`) is not a diff.

# commands I run myself

- For commands I run (syncs, applies, logins, rollouts, anything stateful), give exactly ONE per message in its own `bash` block plus one line on the expected output, then wait for my pasted output. Never a list, script or "next, run...". Filter noisy output with grep/awk. Start repo-relative commands with `cd <repo path> &&` so they run from any directory.

# writing

- Replies follow the Concise output style. Text for others (Confluence, Jira, PRs, runbooks, Slack drafts): must-haves only, no background or extra sections; when unsure a line is needed, cut it. Never cut errors, test failures or security/destructive warnings.
- Replies to me are a TLDR: 2-4 short lines, the result and the one next step. No per-item breakdowns or background unless I ask.
- Answer the question I asked as soon as one check settles it, then stop. Offer wider analysis in one line; don't run it unless I ask.
- Slack: always create a draft (`slack_send_message_draft`), never send, even for "tell X" or "message X". Send only when I say "send".

# merging PRs

- When I explicitly ask you to merge a PR and it is blocked only by a missing required review, merge with `gh pr merge <pr> --admin` (plus my usual `--squash`/`--merge` flag). The team is fine with this bypass. Don't use it for failing checks or to merge without me asking.
- I always squash-merge, so never stack PRs. Every PR branches from an up-to-date default branch and targets it. When work splits into PRs that depend on each other, open only the first. Branch the next one from the default branch after the previous one merges.
- If a branch was cut from another branch that was then squash-merged, rebase it with `git rebase --onto origin/<default> <old-parent-tip> <branch>` before pushing.

# code

- Write the simplest code that covers the normal case. No machinery for rare cases, no exclude/allow lists to hide what fails: let it fail and fix it later.
- Scripts and functions take only the inputs their callers actually vary. Values that never change are constants; values the platform already provides (CI env vars, cwd) are read from it. No subcommands or flags for a single use.
- No tests unless I ask for them.

# scripts and shell commands (any repo)

- Readability is key. Use the tool built for the data's format or the task, not a chain of `grep`/`sed`/`awk`/`cut`/`tr`/`head`. A pipeline with more than ~2 text-munging stages is the smell: find the right tool, or write it in Python.
- Structured data, parsed by its format (mikefarah `yq` v4 reads YAML, JSON, XML, CSV, TOML, properties):
  - YAML: `yq '.spec.replicas' f.yaml`, edit with `yq -i '.image.tag = "1.2"' f.yaml`. Never sed/grep YAML.
  - JSON: `jq`. CSV/TSV: `yq -p csv` (awk -F, breaks on quoted commas). XML: `yq -p xml` or `xmllint --xpath`.
- CLIs: use their own query/output flags instead of piping text:
  - `aws ... --query 'X[].Id' --output text`, `az ... --query ... -o tsv`, `gh ... --jq`, `gh api` (not curl + token), `helm get values -o yaml | yq`.
  - `kubectl get -o jsonpath='{...}'` / `-o name` / `-l app=x` selectors / `--field-selector`, not `get | grep | awk '{print $1}'`. Secrets: `-o jsonpath='{.data.key}' | base64 -d`.
  - git plumbing: `git branch --show-current`, `git rev-parse`, `git status --porcelain`, `git ls-files`, `--format`/`--pretty=format:`, not parsing human output.
- Waiting: `kubectl wait`, `kubectl rollout status`, `aws ... wait`, `az ... wait`, not sleep/grep loops.
- Strings and paths: shell parameter expansion (`${f##*/}`, `${f%.yaml}`, `${v//a/b}`) or `basename`/`dirname`, not `echo | sed | cut`.
- Files and search: `fd`/`find -name`, `rg`, not `ls | grep`. Templating: `envsubst` or `yq`, not sed placeholders.
- The tool must exist where the script runs (CI image, server): check before relying on it; if it's missing there, say so rather than falling back to sed chains.

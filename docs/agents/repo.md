---
host: github
remote: origin
default_branch: main
branch_pattern: '{type}/{card}-{slug}'
commit_convention: conventional
commit_example: 'chore: initial scaffold with dedalo skills'
pr_template: none
pr_title_pattern: '[{card}] {title}'
pr_labels: [agent:pr]
draft_first: false
merge_strategy: squash
merge_policy: human
delete_branch_after_merge: true
diff_budget_lines: 300
diff_budget_count_tests: true
diff_budget_exclude:
  - 'Gemfile.lock'
  - 'db/schema.rb'
  - 'db/structure.sql'
protected_paths: []
---

# Repository

GitHub, trunk-based: short PRs into `main`, squash merge by a human.

## Operations

| Operation | Via | How |
| :--- | :--- | :--- |
| `host.pr.create` | cli | `gh pr create --base main --title "{title}" --body-file {body_file} --label {label} [--draft]` |
| `host.pr.snapshot` | cli | `bash <watch-pr skill dir>/scripts/github-pr-snapshot.sh {pr}`; without it: `gh pr view {pr} --json state,isDraft,mergeable,mergeStateStatus,reviewDecision,reviews,mergedAt,headRefOid`, `gh pr checks {pr} --json name,state,bucket,link`, `gh api graphql` (reviewThreads with `isResolved`), `gh api repos/{owner}/{repo}/issues/{pr}/comments` |
| `host.pr.search` | cli | `gh pr list --state open --search "{text}" --json number,title,files` |
| `host.pr.comment` | cli | `gh pr comment {pr} --body-file {body_file}`; edit: `gh api -X PATCH repos/{owner}/{repo}/issues/comments/{comment} -F body=@{body_file}` |
| `host.pr.reply` | cli | `gh api repos/{owner}/{repo}/pulls/{pr}/comments/{comment}/replies -F body=@{body_file}` |
| `host.pr.resolve` | cli | `gh api graphql -f query='mutation($id:ID!){resolveReviewThread(input:{threadId:$id}){thread{isResolved}}}' -f id={thread}` |
| `host.pr.draft` / `host.pr.ready` | cli | `gh pr ready {pr} --undo` / `gh pr ready {pr}` |
| `host.pr.label` (add/remove) | cli | `gh pr edit {pr} --add-label {label}` / `--remove-label {label}` |
| `host.pr.reviewers` | cli | `gh pr edit {pr} --add-reviewer <login>` |
| `host.pr.update_branch` | cli | `gh pr update-branch {pr}` |
| `host.pr.merge` | manual | A human squash-merges on GitHub (`merge_policy: human`) |
| `host.ci.logs` | cli | `gh run view {run} --log-failed` |
| `host.ci.rerun` | cli | `gh run rerun {run} --failed` |
| `host.label.create` | cli | `gh label create "{label}" --color <hex> --description "<text>"` |
| `host.security.private_report` | manual | Repository Security tab, private advisory |

## Notes

No CI yet. The repository is public. Write operations have not been exercised on a real PR.

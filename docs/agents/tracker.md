---
tracker: github-issues
project: lucas-araujo-dev/kitefin-freight
card_id_pattern: '#\d+'
states:
  backlog: 'status:backlog'
  ready: 'status:ready'
  in_progress: 'status:in-progress'
  in_review: 'status:in-review'
  parked: 'status:parked'
  done: closed
state_mechanism: label
epic_mechanism: milestone
---

# Tracker

Cards are GitHub Issues in this repository.

## Operations

| Operation | Via | How |
| :--- | :--- | :--- |
| `tracker.read` (body + comments) | cli | `gh issue view {id} --comments` |
| `tracker.search` (text, open and closed) | cli | `gh issue list --search "{text}" --state all -L 20` |
| `tracker.list_ready` | cli | `gh issue list --label "status:ready"` |
| `tracker.create` | cli | `gh issue create --title "{title}" --body-file {body_file} --label {label}` |
| `tracker.move` (to `{state}`) | cli | `gh issue edit {id} --remove-label <current status:*> --add-label {state}`; `done` = `gh issue close {id}` |
| `tracker.comment` | cli | `gh issue comment {id} --body-file {body_file}` |
| `tracker.label` (add/remove) | cli | `gh issue edit {id} --add-label {label}` / `--remove-label {label}` |
| `tracker.assign` (to the executor) | cli | `gh issue edit {id} --add-assignee @me` |
| `tracker.create_epic` | cli | `gh api -X POST repos/{owner}/{repo}/milestones -f title="{title}"` |

## Notes

State is a label because the repository has no project board. The repository is public:
cards and comments are visible to anyone.

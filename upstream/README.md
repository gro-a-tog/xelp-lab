# Upstream source references

sources.tsv records full commits. Research snapshots come from the upstream HEAD observed at project setup. They are source-reading pins. Identify the actual runtime and translation-layer revisions in each experiment.

To inspect a tree without fetching its full history, initialize a repository below `upstream/checkouts/` and fetch the pinned commit with `git fetch --depth=1 URL COMMIT`. Use `git show FETCH_HEAD:path` to read files. For archaeology, fetch more history only for the relevant repo, then use `git log --follow`, `git blame`, and `git log -S` for the observed symbol or behavior.

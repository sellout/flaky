# Flaky templates & `devShells`

[![Astrolabe](https://img.shields.io/badge/Astrolabe-ready-%2300cc33?labelColor=%230033cc)](https://astrolabe.technomadic.org/)
[![Nix CI](https://nix-ci.com/badge/gh:sellout:flaky)](https://nix-ci.com/gh:sellout:flaky)
[![Project Manager](https://img.shields.io/badge/%20-Project%20Manager-%235277C3?logo=nixos&labelColor=%23cccccc)](https://sellout.github.io/project-manager/)

Sellout’s opinionated personal project configuration.

## GitHub setup for projects using these templates

The generated CI regenerates some files (Project Manager’s output, Haskell license reports) on every PR, and when they’re out of date, `.github/workflows/autocommit.yml` pushes a commit updating them – including to PRs from forks, as long as “Allow edits by maintainers” is enabled. It pushes as a GitHub App, because commits pushed with the default `GITHUB_TOKEN` don’t trigger CI, and it can’t change workflow files.

1. Create a GitHub App (Settings → Developer settings → GitHub Apps → New GitHub App). Clear the “Webhook → Active” checkbox. Give it read and write access to the repository permissions “Contents”, “Pull requests”, and “Workflows”.
2. On the App’s page, note its Client ID, and generate a private key (this downloads a `.pem` file).
3. Install the App on the repositories that use these templates.
4. Add two Actions secrets to each of those repositories (or once for all of them, if they’re owned by an organization):

   | secret                            | value                           |
   | --------------------------------- | ------------------------------- |
   | `PROJECT_MANAGER_APP_CLIENT_ID`   | the App’s Client ID             |
   | `PROJECT_MANAGER_APP_PRIVATE_KEY` | the contents of the `.pem` file |

   For example,

   ```bash
   gh secret set PROJECT_MANAGER_APP_CLIENT_ID --repo ${owner}/${repo} --body ${client_id}
   gh secret set PROJECT_MANAGER_APP_PRIVATE_KEY --repo ${owner}/${repo} < app.private-key.pem
   ```

The commit is made by the repository the PR is opened against, so contributors don’t need any of this for PRs against your repositories. A fork only needs it for PRs within the fork itself. Without the secrets, CI still runs, and fails when a file is out of date, without committing anything.

## development environment

We recommend the following steps to make working in this repository easier.

### `direnv allow`

This command ensures that any work you do within this repository happens within a consistent reproducible environment. That environment provides debugging tools, etc. When you leave this directory, you’ll leave that environment behind, so it doesn’t impact anything else on your system.

### `git config --local include.path ../.config/git/config`

This applies our repository-specific Git configuration to `git` commands run against this repository. It’s lightweight (you should definitely look at it before applying this command) – it does things like telling `git blame` to ignore formatting-only commits.

### GitHub Actions CI shared by all project types.
###
### This generates two workflows:
###
### • build.yml (“CI”), triggered by `pull_request` (and pushes to the default
###   branch). It never holds a secret, so it’s safe to run on PRs from forks.
###   It has three kinds of jobs:
###   • “autocommit” jobs (`services.flaky-ci.autocommit`) regenerate some files
###     (for example, `project-manager kitchen-sink`). If anything changed, they
###     upload the diff as an artifact and report `stale`;
###   • gated jobs (`services.flaky-ci.jobs`), which only run once every
###     autocommit job reports the commit is up to date – there’s no point
###     building a commit that’s about to be replaced; and
###   • `ci-result`, which fails unless everything else succeeded and nothing
###     is stale. This is the only required status check.
### • autocommit.yml, triggered by `workflow_run` when CI completes. It applies
###   the uploaded diffs to the PR branch and pushes, which triggers CI again.
###   This holds a write token, so it must never run anything from the PR.
{
  config,
  lib,
  ...
}: let
  cfg = config.services.flaky-ci;
  runs-on = config.services.github.runners.latest.linux-x64;
  private = config.services.github.settings.repository.private;

  appToken = extraArgs: {
    name = "create a GitHub App token";
    id = "app-token";
    uses = "actions/create-github-app-token@v3";
    "with" =
      {
        client-id = "\${{ secrets.PROJECT_MANAGER_APP_CLIENT_ID }}";
        private-key = "\${{ secrets.PROJECT_MANAGER_APP_PRIVATE_KEY }}";
      }
      // extraArgs;
  };

  ## The autocommit jobs, in the order their commits are applied.
  autocommitNames = lib.attrNames cfg.autocommit;

  staleCondition =
    lib.concatMapStringsSep " && "
    (name: "needs.${name}.outputs.stale == 'false'")
    autocommitNames;

  autocommitJob = name: autocommit:
    autocommit.job
    // {
      permissions.contents = "read";
      outputs.stale = "\${{ steps.changes.outputs.stale }}";
      ## `{}` marks a step this configuration doesn’t use.
      steps = lib.filter (step: step != {}) ([
          ## The diff has to apply to the PR’s head, not the merge commit that
          ## `pull_request` checks out by default.
          {
            uses = "actions/checkout@v7";
            "with".ref = "\${{ github.event.pull_request.head.sha || github.sha }}";
          }
        ]
        ++ autocommit.job.steps or []
        ++ [
          {
            name = "check for changes";
            id = "changes";
            env = {
              DEFAULT_BRANCH = "\${{ github.event.repository.default_branch }}";
              GH_TOKEN = "\${{ github.token }}";
            };
            run = ''
              git add --all
              git diff --cached --binary >"$RUNNER_TEMP/${name}.patch"
              if [[ -s $RUNNER_TEMP/${name}.patch ]]; then
                echo stale=true >>"$GITHUB_OUTPUT"
                {
                  echo '## The ${autocommit.description} are out of date'
                  echo
                  ## autocommit.yml only runs from the default branch, so on the
                  ## PR that adds it, nothing will push the update.
                  if [[ $GITHUB_EVENT_NAME == pull_request ]] \
                    && ! gh api --silent \
                      "repos/$GITHUB_REPOSITORY/contents/.github/workflows/autocommit.yml?ref=$DEFAULT_BRANCH" \
                      2>/dev/null; then
                    echo "\`autocommit.yml\` isn’t on \`$DEFAULT_BRANCH\` yet (this is probably the PR that"
                    echo 'adds it), so nothing will push a commit updating them. Apply the changes'
                    echo 'yourself, then push:'
                    echo
                    echo '```'
                    echo "gh run download $GITHUB_RUN_ID \\"
                    echo "  --repo $GITHUB_REPOSITORY \\"
                    echo "  --name autocommit-${name} \\"
                    echo '  --dir /tmp/autocommit-${name}'
                    echo 'git apply /tmp/autocommit-${name}/${name}.patch'
                    echo '```'
                  else
                    echo 'On a pull request, a commit updating them will be pushed shortly, and CI will'
                    echo 'run again on it.'
                  fi
                  echo
                  echo '```'
                  git diff --cached --stat
                  echo '```'
                } >>"$GITHUB_STEP_SUMMARY"
              else
                echo stale=false >>"$GITHUB_OUTPUT"
              fi
            '';
          }
          {
            "if" = "steps.changes.outputs.stale == 'true'";
            uses = "actions/upload-artifact@v7";
            "with" = {
              name = "autocommit-${name}";
              path = "\${{ runner.temp }}/${name}.patch";
              if-no-files-found = "error";
            };
          }
        ]);
    };

  gatedJob = job:
    job
    // {
      needs = autocommitNames ++ job.needs or [];
      "if" =
        if job ? "if"
        then "\${{ (${job."if"}) && ${staleCondition} }}"
        else "\${{ ${staleCondition} }}";
    };

  ciJobs =
    lib.mapAttrs autocommitJob cfg.autocommit
    // lib.mapAttrs (_: gatedJob) cfg.jobs;

  commitIdentity = ''
    slug="''${APP_SLUG}[bot]"
    git config user.name "$slug"
    git config user.email "$(gh api "users/''${APP_SLUG}%5Bbot%5D" --jq .id)+$slug@users.noreply.github.com"
  '';
in {
  options.services.flaky-ci = {
    enable =
      lib.mkEnableOption "CI on GitHub Actions"
      // {default = config.services.github.enable;};

    autocommit = lib.mkOption {
      type = lib.types.attrsOf (lib.types.submodule {
        options = {
          description = lib.mkOption {
            type = lib.types.str;
            description = ''
              What the job regenerates, as a plural noun phrase (“generated
              files”), for messages.
            '';
          };

          message = lib.mkOption {
            type = lib.types.str;
            description = "The message for the commit that applies the diff.";
          };

          job = lib.mkOption {
            type = lib.types.attrsOf lib.types.anything;
            description = ''
              The GitHub Actions job that regenerates the files. Its `steps` run
              after the PR head is checked out, and are followed by steps that
              diff the worktree and upload the result.
            '';
          };
        };
      });
      default = {};
      description = ''
        Jobs that regenerate files in the repository. When one changes
        something, the gated `jobs` are skipped, the commit fails CI, and (on a
        pull request) autocommit.yml pushes a commit with the changes.
      '';
    };

    jobs = lib.mkOption {
      type = lib.types.attrsOf (lib.types.attrsOf lib.types.anything);
      default = {};
      description = ''
        GitHub Actions jobs to run once every `autocommit` job is up to date. A
        job’s `if`, if any, must be a bare expression (without `''${{ }}`).
      '';
    };
  };

  config = lib.mkIf cfg.enable {
    services.flaky-ci.autocommit.project-manager = {
      description = "Project Manager-generated files";
      message = "Switch Project Manager generation";
      job = {
        inherit runs-on;
        steps = [
          (lib.optionalAttrs private (appToken {
            owner = "\${{ github.repository_owner }}";
            permission-contents = "read";
          }))
          ({uses = "cachix/install-nix-action@v31";}
            ## This allows us to read private repos (which may be used as flake
            ## inputs). Since we shouldn’t have private inputs on public repos,
            ## only add this to private repos.
            // lib.optionalAttrs private {
              "with".extra_nix_config = ''
                access-tokens = github.com=''${{ steps.app-token.outputs.token }}
              '';
            })
          {
            run = ''
              nix develop .#project-manager \
                --accept-flake-config \
                --command project-manager kitchen-sink
            '';
          }
        ];
      };
    };

    services.github.workflow = {
      "build.yml".text = lib.pm.generators.toYAML {} {
        name = "CI";
        on = {
          push.branches = [config.services.github.settings.repository.default_branch];
          pull_request.types = ["opened" "synchronize" "reopened"];
        };
        concurrency = {
          group = "\${{ github.workflow }}-\${{ github.ref || github.run_id }}";
          cancel-in-progress = true;
        };
        permissions.contents = "read";
        jobs =
          ciJobs
          // {
            ci-result = {
              inherit runs-on;
              "if" = "\${{ always() }}";
              needs = lib.attrNames ciJobs;
              steps = [
                {
                  env.NEEDS = "\${{ toJSON(needs) }}";
                  run = ''
                    stale="$(jq -r 'to_entries[] | select(.value.outputs.stale == "true") | .key' <<<"$NEEDS")"
                    failed="$(jq -r 'to_entries[] | select(.value.result != "success") | "\(.key) (\(.value.result))"' <<<"$NEEDS")"
                    if [[ -n $stale ]]; then
                      echo "::error::Out of date: $(tr '\n' ' ' <<<"$stale")– see those jobs’ summaries. The remaining jobs were skipped."
                    elif [[ -n $failed ]]; then
                      echo "::error::Didn’t succeed: $(tr '\n' ' ' <<<"$failed")"
                    fi
                    [[ -z $stale && -z $failed ]]
                  '';
                }
              ];
            };
          };
      };

      ## IMPORTANT: This runs with a write token on behalf of PRs from forks. It
      ##            must never run anything from the checkout (no Nix, no
      ##            scripts, no caches), and must pass every event value to the
      ##            shell via `env`, never by interpolating `''${{ }}` into
      ##            `run`. Branch names, for example, are chosen by the PR
      ##            author.
      "autocommit.yml".text = lib.pm.generators.toYAML {} {
        name = "autocommit";
        on.workflow_run = {
          workflows = ["CI"];
          types = ["completed"];
        };
        permissions = {};
        jobs.autocommit = {
          inherit runs-on;
          "if" = "\${{ github.event.workflow_run.event == 'pull_request' }}";
          permissions.actions = "read";
          env = {
            GH_REPO = "\${{ github.repository }}";
            HEAD_BRANCH = "\${{ github.event.workflow_run.head_branch }}";
            HEAD_SHA = "\${{ github.event.workflow_run.head_sha }}";
            RUN_ID = "\${{ github.event.workflow_run.id }}";
          };
          steps = [
            {
              name = "find the diffs to apply";
              id = "diffs";
              env = {
                GH_TOKEN = "\${{ github.token }}";
                ## Forks don’t have the App, so this does nothing for PRs
                ## within a fork (PRs from a fork run this in the upstream
                ## repo).
                HAS_APP = "\${{ secrets.PROJECT_MANAGER_APP_CLIENT_ID != '' }}";
              };
              run = ''
                if [[ $HAS_APP == true ]]; then
                  count="$(gh api "repos/$GH_REPO/actions/runs/$RUN_ID/artifacts" \
                    --jq '[.artifacts[].name | select(startswith("autocommit-"))] | length')"
                else
                  echo "::notice::PROJECT_MANAGER_APP_CLIENT_ID isn’t set, so not committing anything."
                  count=0
                fi
                echo "count=$count" >>"$GITHUB_OUTPUT"
              '';
            }
            (appToken {
                permission-contents = "write";
                permission-pull-requests = "write";
                permission-workflows = "write";
              }
              // {"if" = "steps.diffs.outputs.count != '0'";})
            ## NOTE: `workflow_run.pull_requests` is empty for PRs from forks,
            ##       so we use the head repository and branch instead.
            {
              "if" = "steps.diffs.outputs.count != '0'";
              uses = "actions/checkout@v7";
              "with" = {
                repository = "\${{ github.event.workflow_run.head_repository.full_name }}";
                ref = "\${{ github.event.workflow_run.head_sha }}";
                token = "\${{ steps.app-token.outputs.token }}";
              };
            }
            {
              "if" = "steps.diffs.outputs.count != '0'";
              uses = "actions/download-artifact@v8";
              "with" = {
                pattern = "autocommit-*";
                ## Without this, each artifact gets its own directory, but only
                ## when there’s more than one. The patches have distinct names,
                ## so they can share a directory regardless.
                merge-multiple = true;
                path = "\${{ runner.temp }}/autocommit";
                run-id = "\${{ github.event.workflow_run.id }}";
                github-token = "\${{ github.token }}";
              };
            }
            {
              name = "commit the changes";
              "if" = "steps.diffs.outputs.count != '0'";
              env = {
                APP_SLUG = "\${{ steps.app-token.outputs.app-slug }}";
                GH_TOKEN = "\${{ steps.app-token.outputs.token }}";
              };
              ## The messages come from here, never from the artifacts.
              run =
                commitIdentity
                + "committed=0\n"
                + lib.concatMapStrings (name: ''
                  patch="$RUNNER_TEMP/autocommit/${name}.patch"
                  if [[ -f $patch ]]; then
                    git apply --index "$patch"
                    git commit --no-verify --message ${lib.escapeShellArg cfg.autocommit.${name}.message}
                    committed=$((committed + 1))
                  fi
                '')
                autocommitNames
                ## There were artifacts, so something should have been applied.
                + ''
                  if [[ $committed -eq 0 ]]; then
                    echo "::error::None of the downloaded artifacts held a patch: $(ls -R "$RUNNER_TEMP/autocommit")"
                    exit 1
                  fi
                '';
            }
            ## If the branch moved since CI ran, a newer CI run will take care
            ## of it, so this only pushes onto the commit CI checked.
            {
              name = "push the changes";
              "if" = "steps.diffs.outputs.count != '0'";
              env.GH_TOKEN = "\${{ steps.app-token.outputs.token }}";
              run = ''
                current="$(git ls-remote origin "refs/heads/$HEAD_BRANCH" | cut -f1)"
                if [[ $current != "$HEAD_SHA" ]]; then
                  echo "::notice::$HEAD_BRANCH has moved on from $HEAD_SHA, so not pushing."
                elif ! git push origin "HEAD:refs/heads/$HEAD_BRANCH"; then
                  pr="$(gh api "repos/$GH_REPO/commits/$HEAD_SHA/pulls" --jq '.[0].number')"
                  gh pr comment "$pr" --body-file - <<'EOF'
                Some generated files in this PR are out of date, and pushing a commit to update them failed. Is “Allow edits by maintainers” enabled? If you can’t enable it, the failing CI jobs’ summaries list the changes needed (or run `project-manager kitchen-sink` if you use Nix).
                EOF
                  exit 1
                fi
              '';
            }
          ];
        };
      };
    };
  };
}

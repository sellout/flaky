{
  config,
  flaky,
  lib,
  supportedSystems,
  ...
}: let
  ## Private repositories on the “free” plan don’t have access to various GitHub
  ## features. See `services.github.settings`.
  ##
  ## NOTE: Any `repository` setting gated on this has to be a _declared_ option
  ##       in Project Manager, not a freeform one – see the note on
  ##       `settings.repository.private` for why.
  publicOrPaidFeatures =
    !config.services.github.settings.repository.private
    || config.services.github.plan != "free";
in {
  services.github = {
    settings = {
      ## These settings are synced to GitHub by
      ## https://probot.github.io/apps/settings/

      ## See https://docs.github.com/en/rest/reference/repos#update-a-repository
      ## for all available settings.
      repository = {
        name = config.project.name;
        description = config.project.summary;
        # homepage = "https://example.github.io/";
        has_issues = true;
        has_projects = true;
        has_wiki = publicOrPaidFeatures;
        has_downloads = false;
        default_branch = "main";
        allow_squash_merge = false;
        allow_merge_commit = true;
        allow_rebase_merge = false;
        delete_branch_on_merge = true;
        merge_commit_title = "PR_TITLE";
        merge_commit_message = "PR_BODY";
        enable_automated_security_fixes = true;
        enable_vulnerability_alerts = true;
      };

      labels = {
        automated = {
          color = "#666666";
          description = "Created automatically by some service or process";
        };
        bug = {
          color = "#d73a4a";
          description = "Something isn’t working";
        };
        dependencies = {
          color = "#333333";
          description = "Updates or other changes to dependencies";
        };
        documentation = {
          color = "#0075ca";
          description = "Improvements or additions to documentation";
        };
        enhancement = {
          color = "#a2eeef";
          description = "New feature or request";
        };
        "good first issue" = {
          color = "#7057ff";
          description = "Good for newcomers";
        };
        "help wanted" = {
          color = "#008672";
          description = "Extra attention is needed";
        };
        question = {
          color = "#d876e3";
          description = "Further information is requested";
        };
        sponsored = {
          color = "#d4af37"; # gold
          description = "Work prioritized by a sponsor";
        };
      };

      ## https://docs.github.com/en/rest/branches/branch-protection?apiVersion=2022-11-28#update-branch-protection
      branches = lib.optionalAttrs publicOrPaidFeatures {
        ${config.services.github.settings.repository.default_branch}.protection = {
          required_pull_request_reviews = null;
          required_status_checks = {
            checks =
              ## NOTE: Explicit `== true` because this value can be `null`.
              lib.optional config.services.flaky-ci.enable {context = "ci-result";}
              ++ lib.optional (config.services.nix-ci.enable == true) {context = "NixCI";}
              ++ lib.optional config.services.garnix.enable {context = "All Garnix checks";};
            strict = false;
          };
          ## There’s still an extra step required to bypass protection settings,
          ## so we don’t need to completely block merging something that isn’t
          ## passing.
          enforce_admins = false;
          required_linear_history = false;
          allow_force_pushes = false;
          restrictions = null;
        };
      };

      ## TODO: This doesn’t work yet, and breaks the entire config if enabled.
      ##       See repository-settings/app#318.
      # actions.permissions.workflow.can_approve_pull_request_reviews = true;
    };
  };
}

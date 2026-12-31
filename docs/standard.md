# Repository standard

For every repository that deploys. A new repository starts from the files here.

## Branches

| Branch | Use |
|---|---|
| `development` | Default branch. Deploys to the development site. |
| `production` | Deploys to the live site. Changes arrive by pull request only. |

A repository that already has a working `staging` branch and site keeps it in place of `development`.

## Workflows

Add them under Actions > New workflow, or copy them from [`workflow-templates`](../workflow-templates).

| File | Does |
|---|---|
| `ci.yml` | Lint, audit, build and smoke test, on every pull request and on pushes to the deploy branches. Start from `ci-bedrock`, `ci-laravel` or `ci-worker`. |
| `deploy.yml` | The deploy itself: environment, wait for CI, deploy, cache purge, and a health check of the key pages on the server. For a site with release folders, start from `deploy-release`. For a Cloudflare Worker, start from `deploy-worker` and pass only the inputs and the secrets it takes. |
| `deploy-development.yml`, `deploy-production.yml` | Call `deploy.yml` when their branch changes. |
| `rollback.yml` | Puts an earlier commit back. Set `REQUIRED_FILES` to the files the deploy cannot run without, so a commit from before a change of layout is refused. Keep its `purge_hosts` and `health_paths` the same as in the deploy files. |
| `deploy-alert.yml` | Emails the team when a deploy or a rollback fails. Set `to`. It only runs from the default branch. |
| `security-audit.yml` | Weekly audit, and on pull requests. |
| `dependabot-automerge.yml`, `stale.yml` | Where Dependabot is used. |

From [`templates`](../templates), copy `scripts` to `.github/scripts`, `deploy/deploy.sh` to `deploy/`, `dependabot.yml` to `.github/`, and the lint presets that fit the project to the root (drop `.wordpress` or `.laravel` from the Biome file name).

- Pin every action to a commit, with the version in a comment.
- Every workflow declares its own `permissions`.
- Repositories of the same type keep `deploy.yml`, `rollback.yml` and `.github/scripts` identical. Only the values in the deploy files (address, user, key pages, purge hosts) differ.
- The PHP version is set once, in `.php-version`, and the Node version in `.nvmrc`.

## Secrets and variables

| Name | Kind | Use |
|---|---|---|
| `SSH_PRIVATE_KEY_DEVELOPMENT`, `SSH_PRIVATE_KEY_PRODUCTION` | Secret | Deploy key of the site user |
| `CF_ACCESS_CLIENT_ID`, `CF_ACCESS_CLIENT_SECRET` | Secret | Cloudflare Access service token for SSH |
| `CLOUDFLARE_PURGE_TOKEN` | Secret | Cache purge |
| `CLOUDFLARE_API_TOKEN` | Secret | Worker deploys |
| `SMTP_SERVER`, `SMTP_PORT`, `SMTP_USERNAME`, `SMTP_PASSWORD`, `SMTP_FROM` | Organization secret | Deploy alert emails |
| `SSH_TUNNEL_HOSTNAME`, `SSH_KNOWN_HOSTS` | Variable | The server's tunnel and host keys |
| `CLOUDFLARE_ZONE_ID`, `CLOUDFLARE_ACCOUNT_ID` | Variable | Purge and Worker deploys |

## Settings

- Ruleset on each deploy branch: require the CI checks. On `production`, also require a pull request.
- The check names in the ruleset are the job names in the workflows. Change both together, or pull requests are blocked.
- The `production` environment accepts the `production` branch only.
- Squash into `development`. Where releases promote one deploy branch into the next, use a merge commit for the promotion.
- Delete branches after merge.
- Dependabot alerts and security updates on.

## Rolling back

Actions > Rollback > Run workflow. Pick the branch of the site, `development` or `production`, and paste the full commit sha. Only a commit or merge made on that branch itself is accepted, and only if it has the files listed in `REQUIRED_FILES`. Database changes are not undone, and the next deploy of the branch brings the site forward again, so revert the faulty change too.

## Renaming a branch

1. Search for the old name in workflows, scripts, `dependabot.yml`, documentation, rulesets, environments, and the hosting and other tools that use the branch.
2. Merge a change that makes the workflows accept both names.
3. Add the new name to the rulesets and environments.
4. Agree a time, then rename the branch in GitHub. Open pull requests move with it.
5. Update the hosting, run one deploy and check the site.
6. Remove the old name and tell the team to update their local copies.

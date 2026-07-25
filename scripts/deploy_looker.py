"""
Validates LookML and deploys it to production for one environment's Looker
project, via the Looker API. Run AFTER scripts/sync_looker_repo.sh has
pushed the current looker/ content to that project's connected git repo.

Required environment variables (set as masked CI/CD variables in GitLab —
same pattern as GCP_SA_KEY_DEV/PROD):
    LOOKER_BASE_URL           e.g. https://yourcompany.looker.com:19999
    LOOKER_CLIENT_ID_<ENV>    Looker API3 client ID for that environment
    LOOKER_CLIENT_SECRET_<ENV>
    LOOKER_PROJECT_ID_<ENV>   Looker's internal project name, e.g.
                              ecom_batch_medallion_dev / _prod

Usage:
    python scripts/deploy_looker.py --env dev
    python scripts/deploy_looker.py --env prod

Exit codes:
    0  deploy succeeded, LookML validation clean
    1  LookML validation returned errors (deploy still attempted first,
       since `deploy_to_production` in Looker is itself a git-pull; the
       validation call is what actually tells you if the result is sane)
    2  configuration or API error (missing env var, auth failure, etc.)
"""
from __future__ import annotations

import argparse
import os
import sys

try:
    import looker_sdk
except ImportError:  # pragma: no cover
    print(
        "ERROR: looker_sdk not installed. "
        "pip install -r scripts/requirements-looker.txt",
        file=sys.stderr,
    )
    sys.exit(2)


def _require_env(name: str) -> str:
    value = os.environ.get(name)
    if not value:
        print(f"ERROR: required environment variable '{name}' is not set.", file=sys.stderr)
        sys.exit(2)
    return value


def build_sdk(env: str) -> "looker_sdk.sdk.api40.methods.Looker40SDK":
    env_upper = env.upper()

    # looker_sdk normally reads a looker.ini file; here we configure it
    # entirely from env vars so nothing environment-specific is ever
    # written to disk or committed.
    os.environ["LOOKERSDK_BASE_URL"] = _require_env("LOOKER_BASE_URL")
    os.environ["LOOKERSDK_CLIENT_ID"] = _require_env(f"LOOKER_CLIENT_ID_{env_upper}")
    os.environ["LOOKERSDK_CLIENT_SECRET"] = _require_env(f"LOOKER_CLIENT_SECRET_{env_upper}")
    os.environ.setdefault("LOOKERSDK_VERIFY_SSL", "true")

    return looker_sdk.init40()


def deploy_and_validate(env: str) -> int:
    env_upper = env.upper()
    project_id = _require_env(f"LOOKER_PROJECT_ID_{env_upper}")
    sdk = build_sdk(env)

    print(f"[deploy-looker-{env}] deploying project '{project_id}' to production...")
    try:
        sdk.deploy_to_production(project_id)
    except looker_sdk.error.SDKError as exc:
        print(f"[deploy-looker-{env}] ERROR: deploy_to_production failed: {exc}", file=sys.stderr)
        return 2
    print(f"[deploy-looker-{env}] deploy call succeeded.")

    print(f"[deploy-looker-{env}] validating LookML...")
    try:
        result = sdk.validate_project(project_id)
    except looker_sdk.error.SDKError as exc:
        print(f"[deploy-looker-{env}] ERROR: validate_project failed: {exc}", file=sys.stderr)
        return 2

    errors = [e for e in (result.errors or [])]
    if errors:
        print(
            f"[deploy-looker-{env}] LookML VALIDATION FAILED "
            f"({len(errors)} error(s)) on the just-deployed production model:",
            file=sys.stderr,
        )
        for e in errors:
            file_name = getattr(e, "file_path", "?")
            line = getattr(e, "line_number", "?")
            message = getattr(e, "message", str(e))
            print(f"  - {file_name}:{line}: {message}", file=sys.stderr)
        return 1

    print(f"[deploy-looker-{env}] LookML validation clean. Deploy complete.")
    return 0


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--env", choices=["dev", "prod"], required=True)
    args = parser.parse_args()
    sys.exit(deploy_and_validate(args.env))


if __name__ == "__main__":
    main()

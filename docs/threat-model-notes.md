# Notes on the threat model draft

The files `threat-model.md`, `threat-model.yaml` and `threat-model.json` in the
repository root were drafted on 2026-12-24 with the Alpha-Omega
[threat-model plugin](https://github.com/alpha-omega-security/threat-model),
version 1.2.1 at commit `192fd60cd0afe8851128ce4c68ed68c174c11948`, and the
Geolonia question bank (the parts on hosted services and on upkeep).

## How to finish the draft

1. Answer the questions in section 1.18, in one batch if you like: "Q1 yes,
   Q2 no, because ...".
2. Each answer replaces the tag of the statements it covers with
   `(maintainer, YYYY-MM)`. A "no" changes the statement as well.
3. Bind the model to the commit that is on `main` at that moment, and check the
   statements that open pull requests have changed.
4. When no assumption and no open question is left, set the status to accepted
   and remove the draft paragraph from `SECURITY.md`.
5. Regenerate the YAML and the JSON, and run the plugin's validator:

```bash
python3 tests/harness/validate_model.py threat-model.md threat-model.yaml --json-report threat-model.json --source-root .
```

The commands run from a checkout of the threat-model plugin, with the paths
adjusted to this repository.

## What was left out

The model describes the plugin as it is at the commit it names. Ideas for
improvements belong in issues and pull requests, not in the model. The table
that routes the backtest items is not published, only its totals.

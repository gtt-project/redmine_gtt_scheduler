# Notes on the threat model

The files `threat-model.md`, `threat-model.yaml` and `threat-model.json` in the
repository root were written in December 2026 with the Alpha-Omega
[threat-model plugin](https://github.com/alpha-omega-security/threat-model),
version 1.2.1 at commit `192fd60cd0afe8851128ce4c68ed68c174c11948`, and the
Geolonia question bank (the parts on hosted services and on upkeep). A
maintainer answered the questions below and accepted the model in 2026-12.

## Questions and answers

- **Q1**: Are the scope and the roles right, including the state author, who
  influences a plan only by editing issues?
  Answer: yes, and `test/`, `.github/` and `contrib/vroom` stay out of scope.
- **Q2**: Is the solver service trusted for the content of its answers?
  Answer: yes. A plan is a proposal that a person reviews.
- **Q3**: Is it right that the plugin starts no processes, reads no files or
  environment variables, and connects only to the solver?
  Answer: yes, and a change to that is a trigger for §1.16.
- **Q4**: Which channel should receive security reports?
  Answer: the GTT Project policy that already applies to all repositories:
  GitHub private vulnerability reporting first, and the e-mail address in that
  policy as the fallback.
- **Q5**: Are the access rules in §1.11 complete and worded correctly?
  Answer: yes. They now cover hidden issues, read-only fields and linked users.
- **Q6**: Which data may be sent to the solver?
  Answer: ids, coordinates, times and numbers, but no names, subjects or
  descriptions. This is a guarantee of the built-in adapter. Another registered
  backend builds its own request.
- **Q7**: Are locations of workers and stored plans personal data that the
  operator must protect?
  Answer: yes. The plugin keeps them as long as the run exists and escapes text
  on its own pages, and the rest is the operator's job.
- **Q8**: Is it acceptable that only the number of days is limited, not the
  number of issues, runs or views?
  Answer: yes, as a stated limit. The solver service has its own limits.
- **Q9**: Is "the last write wins" acceptable when two people edit the same
  resource?
  Answer: yes, because runs are locked and a resource is a small form.
- **Q10**: Is a deployment for production use supported before the first
  release?
  Answer: not yet. The README says early development, and the model says the
  same until a release changes it.
- **Q11**: Are administrators, backend plugins, the job queue and the network
  to the solver out of scope as attackers?
  Answer: yes. The operator provides a private network and a private queue.
- **Q12**: How is this model kept up to date?
  Answer: `strict` policy, bound again to each release.

## Keeping it up to date

Check the model at each release, and when one of the conditions in section 1.16
applies:

1. Compare its statements with the code, and set the new commit in section 1.1.
2. Regenerate the YAML and the JSON, and run the plugin's validator:

```bash
python3 tests/harness/validate_model.py threat-model.md threat-model.yaml --json-report threat-model.json --source-root .
```

The commands run from a checkout of the threat-model plugin, with the paths
adjusted to this repository.

## What was left out

The model describes the plugin as it is at the commit it names. Ideas for
improvements belong in issues and pull requests, not in the model. The table
that routes the backtest items is not published, only its totals.

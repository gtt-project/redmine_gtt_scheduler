# Security policy

## Reporting a vulnerability

Please do not report a suspected vulnerability in a public issue, discussion
or pull request.

Use GitHub's private vulnerability reporting on this repository: open the
**Security** tab and choose **Report a vulnerability**. Only you and the
maintainers can see the report.

If you cannot use GitHub, the
[GTT Project security policy](https://github.com/gtt-project/.github/blob/main/SECURITY.md)
names an e-mail address: <hello@gtt-project.org>.

Please include:

- the plugin version or commit, and the Redmine version;
- the solver backend, if the problem involves it;
- the roles and permissions of the accounts you used;
- the steps to reproduce the problem and what an attacker gains from it.

## What is in scope

[`threat-model.md`](threat-model.md) describes what this plugin protects, what
it leaves to Redmine and to the operator, and how a report is judged.

Problems in Redmine, `redmine_gtt`, `redmine_issue_datetime`, VROOM, vroom-express or OSRM belong to those projects.
If you are not sure where a problem belongs, report it here.

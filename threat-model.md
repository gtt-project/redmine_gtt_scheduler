# Threat model: redmine_gtt_scheduler

## 1.1 Header

- **Project**: redmine_gtt_scheduler, version 0.1.0 (`init.rb`), repository
  <https://github.com/gtt-project/redmine_gtt_scheduler>. A Redmine plugin,
  licensed GPL-3.0.
- **Version binding**: commit `dbeb5c647ac6f41e4bdb42f3a6bf7c8045adf5fc` on
  `main` (2026-12-24). A report against version *N* is triaged against the
  model as it stood at *N*. Unmerged branches and open pull requests are not
  modeled.
- **Date**: 2026-12-24.
- **Authors**: draft written with AI assistance for the maintainers to review.
  No maintainer has confirmed it yet.
- **Generation metadata**:
  - Model/agent: Claude Opus 5.6 (`claude-opus-5-6`), run inside Claude Code.
  - Effort level: session default.
  - Plugins/skills: the Alpha-Omega `threat-model` plugin, version 1.2.1 at
    commit `192fd60cd0afe8851128ce4c68ed68c174c11948`, with its recon, surface,
    interview (draft-first), authoring, backtest and sidecar specialists; the
    Geolonia question-bank extension (`threat-model-geolonia`), sections A
    (hosted service) and G (meta).
- **Reporting cross-reference**: findings against §1.11 go to the maintainers
  privately, as `SECURITY.md` describes. Findings under §1.3 and §1.12 are
  answered by citing this document.
- **Status**: draft, 2026-12. An **inferred** claim may escalate a report but
  never close it, and an **assumption** closes only what the triage policy
  permits.
- **Triage policy**: `strict`. An **assumption** behaves like an **inferred**
  claim: it escalates and never closes.
- **Provenance legend**: *(documented, source)* = stated in the named project
  document or code comment; *(maintainer, YYYY-MM)* = confirmed by a maintainer
  (none yet); *(assumption, QN)* = a conservative default that waits for the
  answer to question `QN` in §1.18; *(inferred, QN)* = still open as question
  `QN`.
- **Glossary**: a short key is at the end of this document.
- **Confidence**: 125 documented / 0 maintainer / 1 inferred / 32 assumption.
- **Backtest note**: routed a 26-item corpus in 12 clusters over all 4 in-scope
  component families: 16 items with a real historical outcome, taken from fix
  commits of this repository, and 10 synthesized. Dispositions: 15 `VALID`, 1
  `VALID-HARDENING`, 2 `BY-DESIGN: property-disclaimed`, 1 `OUT-OF-MODEL:
  trusted-input`, 2 `OUT-OF-MODEL: adversary-not-in-scope`, 1 `OUT-OF-MODEL:
  unsupported-component`, 1 `KNOWN-NON-FINDING`, 3 `MODEL-GAP`. Fail-safe
  figure: 1 of the 16 historically-fixed items route to a closing disposition,
  and it escalates instead of closing: it needs values written past the
  validations. The `MODEL-GAP` items are a display detail, a refused valid
  input and the deletion of projects, and are left open. Of the 7 closing
  routes, 4 close and 3 escalate, because they rest on an **assumption**. The
  routing table is not published.
- **Sibling models**: none. `redmine_gtt` and `redmine_issue_datetime` are not
  modeled here.

redmine_gtt_scheduler plans who visits which Redmine issue, in which order and
when. It sends open issues with a location, together with a set of workers or
vehicles, to a routing solver over HTTP. It shows the answer as a proposal.
Only when a user applies the proposal does it write dates, times and assignees
to the issues.

> **Triager quick-start.** Given an inbound finding:
>
> 1. Read the triage policy above (`strict`).
> 2. Find the sink in the §1.7 input table, or in the §1.8 output table for "downstream may assume X" findings.
> 3. Find the contract dimension in the §1.7 matrix and follow it to the claim it routes to.
> 4. Check the attacker's capability against §1.7 and §1.10, the component against §1.2 and §1.3, and any setting it needs against §1.6.
> 5. If the root cause is in a dependency, apply §1.9.
> 6. Apply the §1.17 precedence order, beginning with an exact §1.15 match, and assign exactly one disposition. If none fits, use `MODEL-GAP` and trigger §1.16.
> 7. **Before closing, check the provenance of the claim that licenses it.** Only **documented** and **maintainer** claims close a report under this policy. A disclaimer marked "absence-based" never closes a security-critical report.
>
> Record a closing route as `closed`, `provisional` or `escalated`. While this model is a draft, `escalated` is a normal outcome.

## 1.2 Scope and intended use

The plugin runs inside one Redmine process, on Redmine 6.0 or later with
`redmine_gtt` and `redmine_issue_datetime` *(documented, README.md,
Requirements)*. The solver, by default vroom-express with VROOM and OSRM, is a
separate service on an internal network *(documented, docs/design.md, section 8
Infrastructure)*. The project calls itself early development without a release
yet *(documented, README.md, Status)*.

Roles:

- **Redmine administrator and operator**: trusted. They install the plugin, set
  the solver address and backend, run the solver service and grant the
  permissions *(documented, README.md, Installation)*.
- **Dispatcher**: a project member with `manage_scheduler`. Starts, applies and
  discards runs and manages resources. Trusted for the projects where the role
  is granted *(documented, docs/design.md, section 7 Permissions)*.
- **Viewer**: a user with `view_scheduler`, who sees runs and results, but not
  the subject or location of issues hidden from them *(documented,
  docs/design.md, section 7 Permissions)*.
- **State author**: any Redmine user who writes issues that a run later plans.
  They choose the location, dates, effort and custom values, and need no
  scheduler permission *(assumption, Q1)*.
- **Solver service**: a trusted helper that computes the plan. Its answers are
  checked for their form and for known ids; the plan itself is trusted
  *(assumption, Q2)*.
- **Backend author**: writes another solver adapter that registers itself with
  this plugin. That code runs inside Redmine *(documented, docs/design.md,
  section 2, Solver adapter)*.

| Component family | Representative entry point | Touches outside the process? | In model? | Provenance |
| --- | --- | --- | --- | --- |
| `run-pages` | `SchedulerRunsController#index` and `#show`, the timeline, the route map and its script | database | in | *(documented, docs/design.md, section 6 UI)* |
| `planning-workflow` | `SchedulerRunsController#create`, `#apply` and `#discard`, `SchedulerSolveJob`, `Solver`, `SolutionApplier` | database, job queue | in | *(documented, docs/design.md, section 5 Workflow)* |
| `resources` | `SchedulerResourcesController` and `SchedulerResource` | database | in | *(documented, docs/design.md, section 3 Data model)* |
| `solver-exchange` | `ProblemBuilder`, `VroomExpressAdapter`, the adapter registry and the polyline decoder | network, database | in | *(documented, docs/design.md, section 2, Solver adapter)* |
| `example-solver-stack` | `contrib/vroom/` | network, containers | out (see §1.3) | *(documented, contrib/vroom/README.md, opening paragraphs)* |
| `redmine-core-and-gtt` | authentication, roles, issue rules, journals; `redmine_gtt` geometry and map; `redmine_issue_datetime` | n/a | out (see §1.3) | *(documented, README.md, Requirements)* |
| `solver-software` | vroom-express, VROOM, OSRM and the map data | network | out (see §1.3) | *(documented, README.md, Architecture)* |
| `tests-and-ci` | `test/` and `.github/` | n/a | out (see §1.3) | *(assumption, Q1)* |

## 1.3 Out of scope (explicit non-goals)

- **Not a production solver deployment.** `contrib/vroom` is an example to copy
  and adapt. Its API has no authentication *(documented,
  contrib/vroom/README.md, opening paragraphs)*.
- **Not the solver.** Bugs in VROOM, vroom-express or OSRM go to those projects
  *(documented, README.md, Architecture)*.
- **Not an automatic scheduler.** Nothing changes an issue before a user
  applies a run *(documented, docs/design.md, section 5 Workflow)*.
- **Not a permission system.** The plugin adds two permissions; roles and issue
  permissions come from Redmine *(documented, docs/design.md, section 7
  Permissions)*.
- **Development files are not modeled.** This covers `test/` and `.github/`
  *(assumption, Q1)*.
- **Threats not defended against**: a hostile administrator or host, who
  already controls the database and the code; a hostile backend plugin, which
  already runs inside Redmine; and attacks on the network between Redmine and
  the solver *(assumption, Q11)*.

## 1.4 Trust boundaries and data flow

There are three boundaries. Redmine checks who sends a request. The job queue
carries only a run id to the background job. The solver service sits behind an
HTTP call.

```mermaid
flowchart LR
  subgraph untrusted["Untrusted"]
    Author["State authors: issue location, dates, effort, custom values"]
    User["Signed-in or anonymous users"]
  end
  subgraph redmine["Redmine process"]
    Gate["Project module and permission check"]
    Pages["run-pages"]
    Plan["planning-workflow"]
    Res["resources"]
    Solve["solver-exchange (background job)"]
    Db[("Database")]
  end
  subgraph internal["Internal network, run by the operator"]
    Solver["vroom-express, VROOM, OSRM"]
  end
  User --> Gate
  Gate -->|view_scheduler| Pages --> Db
  Gate -->|manage_scheduler| Plan --> Db
  Gate -->|manage_scheduler| Res --> Db
  Author --> Db
  Plan -->|run id| Solve
  Db --> Solve
  Solve <-->|"HTTP, JSON"| Solver
```

Data changes its trust level in two places. A plan becomes issue data only
through the apply step, which a user starts *(documented, docs/design.md,
section 5 Workflow)*. The solver's answer is checked for its form and for known
ids and is then stored as a proposal. Whether the plan is a good one is left to
the solver *(assumption, Q2)*.

Reachability precondition per component:

- `run-pages`: reachable from a request that passed the project module and
  `view_scheduler` checks *(documented, docs/design.md, section 6 UI)*.
- `planning-workflow`: reachable from a request that passed the project module
  and `manage_scheduler` checks, and from the job queue *(documented,
  docs/design.md, section 5 Workflow)*.
- `resources`: reachable from a request that passed the project module and
  `manage_scheduler` checks *(documented, docs/design.md, section 3 Data
  model)*.
- `solver-exchange`: reachable from a running solve job: from issue data on the
  way out and from the solver's answer on the way back *(documented,
  docs/design.md, section 2, Solver adapter)*.

## 1.5 Assumptions about the environment

- **Runtime**: Redmine 6.0 or later. CI covers Redmine 6.1 on Ruby 3.4, and
  Redmine 7.0 on Ruby 3.4 and 4.0, with PostGIS *(documented, docs/design.md,
  section 11 Testing)*.
- **Background jobs**: solving runs as an ActiveJob job. With a queue backend,
  a worker must be running *(documented, README.md, Installation)*.
- **Solver network**: the solver is reached on a private network and has no
  authentication of its own *(documented, docs/design.md, section 8
  Infrastructure)*.
- **Clock**: all planned times use the reference zone of
  `redmine_issue_datetime` *(documented, `lib/redmine_gtt_scheduler.rb`,
  `reference_zone` comment)*.

Side effects on the host, from reading all shipped sources of the plugin.
Redmine, Rails and the plugins named in §1.9 can do more on its behalf.

| Effect | Stance | Components | Conditions | Provenance |
| --- | --- | --- | --- | --- |
| Database writes | present | `planning-workflow`, `resources`, `solver-exchange` | the plugin's own four tables; on apply, dates, times, assignee and a note on each planned issue | *(documented, docs/design.md, sections 3 and 5)* |
| Outbound network requests | present | `solver-exchange` | one HTTP POST per solve to the configured solver address | *(documented, README.md, Architecture)* |
| Background jobs | present | `planning-workflow` | one job per run | *(documented, README.md, Installation)* |
| Logs | present | `run-pages`, `planning-workflow`, `solver-exchange` | crashes of a solve with a short backtrace, failed diagnostics, and replaced backends | *(documented, `lib/redmine_gtt_scheduler/scheduler/solver.rb`, `call` comment)* |
| Child processes | absent | `run-pages`, `planning-workflow`, `resources`, `solver-exchange` | the shipped Ruby starts none | *(assumption, Q3)* |
| Files | absent | `run-pages`, `planning-workflow`, `resources`, `solver-exchange` | the plugin itself reads and writes no files at run time | *(assumption, Q3)* |
| Environment variables | absent | `run-pages`, `planning-workflow`, `resources`, `solver-exchange` | the shipped Ruby reads none | *(assumption, Q3)* |

## 1.6 Build-time and configuration variants

There are no build-time switches. The settings below change behaviour. Whether
a setting is supported decides the routing, not whether it is the default.

| Knob | Default | Effect on the model | Stance | Provenance |
| --- | --- | --- | --- | --- |
| Solver address | `http://vroom:3000` | where issue locations and times are sent | supported | *(documented, README.md, Installation)* |
| Solver reachable from untrusted networks | no | anyone there could use the solver, and answers could be forged | unsupported | *(documented, docs/design.md, section 8 Infrastructure)* |
| Solver backend | `vroom_express` | another plugin's adapter replaces the HTTP call of this plugin | supported | *(documented, docs/design.md, section 2, Solver adapter)* |
| Solver timeout | 60 seconds | how long one background job waits for an answer | supported | *(documented, init.rb, default settings)* |
| Road geometry | on | larger answers, and real roads on the map | supported | *(documented, docs/design.md, section 6 UI)* |
| Skills field, capacity field, shipment relation | off | more issue data goes into the plan, as numbers | supported | *(documented, docs/design.md, section 4 Mapping)* |
| Permissions `view_scheduler` and `manage_scheduler` | not granted | open the pages and the workflow; `manage_scheduler` can be granted to members only | supported | *(documented, init.rb, `project_module` block)* |

## 1.7 Assumptions about inputs

The table covers all 12 controller actions, the job argument, the issue data a
run reads, the solver's answer and the settings. Nothing else of the plugin
reads outside data *(assumption, Q3)*.

| Entry point | Input operand | Attacker-controllable? | Control kind | Caller must enforce | Provenance |
| --- | --- | --- | --- | --- | --- |
| all routes below `/projects/:project_id/` | identity of the request, resolved by Redmine | yes | x-identity | none: module-and-permission-gate | *(documented, docs/design.md, section 7 Permissions)* |
| `GET scheduler_runs` and `GET scheduler_runs/:id` | run `id`, looked up inside the project, and `page` | yes | resource-name, data | none: runs-stay-in-their-project | *(documented, `app/controllers/scheduler_runs_controller.rb`, `find_run`)* |
| `POST scheduler_runs` | first and last day, at most 14 days | yes | data, size | none: planning-range-capped | *(documented, docs/design.md, section 3 Data model)* |
| `POST scheduler_runs` | ids of the resources to plan with | yes | resource-name | none: runs-stay-in-their-project | *(documented, `app/controllers/scheduler_runs_controller.rb`, `selected_resources` comment)* |
| `POST scheduler_runs` | number of runs started | yes | rate | grant `manage_scheduler` only to dispatchers | *(assumption, Q8)* |
| `POST scheduler_runs/:id/apply` and `/discard` | run `id` | yes | resource-name | none: apply-needs-issue-edit-rights | *(documented, docs/design.md, section 7 Permissions)* |
| `scheduler_resources`: list, new, create, edit, update, delete | name, start and end point, hours, break, days, skills, capacity | yes | data | grant `manage_scheduler` only to dispatchers | *(documented, docs/design.md, section 3 Data model)* |
| `scheduler_resources`: create, update | id of the linked user | yes | resource-name | none: linked-users-are-members | *(documented, docs/design.md, section 7 Permissions)* |
| issues hidden from the user | issues that a run of the project contains and the viewer may not see | yes | x-identity | none: hidden-issues-stay-hidden | *(documented, docs/design.md, section 7 Permissions)* |
| solve job | run id from the job queue | no | resource-name | keep the job queue private to Redmine | *(assumption, Q11)* |
| issues of the project | location, dates, times, effort, priority, relations and the configured custom fields | yes | data | review a proposal before applying it | *(documented, docs/design.md, section 4 Mapping)* |
| issues of the project | number of open issues with a location | yes | size | set size and time limits in the solver service | *(assumption, Q8)* |
| solver answer | JSON with routes, steps, unassigned ids and encoded road lines | no | data, size | run the solver on a private network | *(documented, docs/design.md, section 8 Infrastructure)* |
| plugin settings | solver address, backend, timeout, default service time, field choices | no | data, resource-name | set the solver address to a service you run | *(documented, README.md, Installation)* |

Contract-dimension matrix, one row per dimension and in-scope component:

| Component | Dimension | Status | Conditions / boundary | Routes to | Provenance |
| --- | --- | --- | --- | --- | --- |
| run-pages | numeric domain | N/A | numbers come from stored plans | §1.7 | *(documented, docs/design.md, section 6 UI)* |
| run-pages | failure atomicity | N/A | read-only pages | §1.7 | *(documented, docs/design.md, section 6 UI)* |
| run-pages | recursive/cyclic topology | N/A | flat lists per resource and day | §1.7 | *(documented, docs/design.md, section 6 UI)* |
| run-pages | callback execution | N/A | no caller-supplied code | §1.7 | *(documented, docs/design.md, section 6 UI)* |
| run-pages | serialization/reconstruction | claimed | stored answers that are not usable JSON objects or road lines do not break the page | §1.11 `stored-answers-read-safely` | *(documented, `app/models/scheduler_run.rb`, `parsed_response` comment)* |
| run-pages | reference lifecycle | claimed | a deleted resource does not break the page | §1.11 `stored-answers-read-safely` | *(documented, `app/controllers/scheduler_runs_controller.rb`, `show` comment)* |
| run-pages | concurrency/reentrancy | N/A | no shared state | §1.7 | *(documented, docs/design.md, section 6 UI)* |
| run-pages | resource complexity | disclaimed | the reasons for unplanned issues are computed again on every view | §1.12 `size-limits` | *(assumption, Q8)* |
| run-pages | x-authorization | claimed | the project module and `view_scheduler` are checked on every request | §1.11 `module-and-permission-gate` | *(documented, docs/design.md, section 7 Permissions)* |
| planning-workflow | numeric domain | claimed | a run covers at most 14 days | §1.11 `planning-range-capped` | *(documented, docs/design.md, section 3 Data model)* |
| planning-workflow | failure atomicity | claimed | apply writes all planned issues or none | §1.11 `apply-all-or-nothing` | *(documented, `lib/redmine_gtt_scheduler/scheduler/solution_applier.rb`, class comment)* |
| planning-workflow | recursive/cyclic topology | N/A | a run is a flat list of stops | §1.7 | *(documented, docs/design.md, section 3 Data model)* |
| planning-workflow | callback execution | N/A | no caller-supplied code; adapters are covered by `solver-exchange` | §1.7 | *(documented, docs/design.md, section 2, Solver adapter)* |
| planning-workflow | serialization/reconstruction | N/A | the job carries only a run id | §1.7 | *(assumption, Q11)* |
| planning-workflow | reference lifecycle | claimed | every run ends in a final status, also after an error inside the job | §1.11 `run-always-ends` | *(documented, docs/design.md, section 5 Workflow)* |
| planning-workflow | concurrency/reentrancy | claimed | solving, applying and discarding one run lock the run and check its status | §1.11 `runs-change-state-once` | *(documented, `lib/redmine_gtt_scheduler/scheduler/solution_applier.rb`, `call` comment)* |
| planning-workflow | resource complexity | disclaimed | no limit on the number of runs | §1.12 `size-limits` | *(assumption, Q8)* |
| planning-workflow | x-authorization | claimed | every route checks the module and one permission; apply also checks that the user may see and edit each issue and the planned fields | §1.11 `apply-needs-issue-edit-rights` | *(documented, docs/design.md, section 7 Permissions)* |
| resources | numeric domain | claimed | coordinates, working hours, break and capacity are checked when a resource is saved | §1.11 `resource-values-checked` | *(documented, `app/models/scheduler_resource.rb`, validations)* |
| resources | failure atomicity | N/A | one row per save | §1.7 | *(documented, docs/design.md, section 3 Data model)* |
| resources | recursive/cyclic topology | N/A | flat rows | §1.7 | *(documented, docs/design.md, section 3 Data model)* |
| resources | callback execution | N/A | no caller-supplied code | §1.7 | *(documented, docs/design.md, section 3 Data model)* |
| resources | serialization/reconstruction | N/A | skills and days are stored as JSON lists of names and weekdays | §1.7 | *(documented, docs/design.md, section 3 Data model)* |
| resources | reference lifecycle | claimed | a resource that is part of a plan cannot be deleted | §1.11 `used-resources-are-kept` | *(documented, `app/models/scheduler_resource.rb`, `restrict_with_error`)* |
| resources | concurrency/reentrancy | N/A | last write wins on one row | §1.7 | *(assumption, Q9)* |
| resources | resource complexity | N/A | constant work per request | §1.7 | *(documented, docs/design.md, section 3 Data model)* |
| resources | x-authorization | claimed | the project module and `manage_scheduler` are checked on every request | §1.11 `module-and-permission-gate` | *(documented, docs/design.md, section 7 Permissions)* |
| solver-exchange | numeric domain | claimed | a road line outside the valid ranges, or far from all stops, is not drawn | §1.11 `stored-answers-read-safely` | *(documented, docs/design.md, section 6 UI)* |
| solver-exchange | failure atomicity | claimed | a solver error, a timeout, an answer that is not a VROOM response or one with unknown ids fails the run and stores no plan | §1.11 `answers-are-checked` | *(documented, docs/design.md, section 2, Solver adapter)* |
| solver-exchange | recursive/cyclic topology | N/A | an issue in several shipment relations is left out with a reason | §1.7 | *(documented, docs/design.md, section 4 Mapping)* |
| solver-exchange | callback execution | disclaimed | a registered adapter runs with all rights of Redmine | §1.12 `backend-sandbox` | *(documented, docs/design.md, section 2, Solver adapter)* |
| solver-exchange | serialization/reconstruction | disclaimed | the order, times and choice of issues are taken from the solver | §1.12 `plan-correctness` | *(assumption, Q2)* |
| solver-exchange | reference lifecycle | N/A | ids in a request are made for that request only | §1.7 | *(documented, docs/design.md, section 4 Mapping)* |
| solver-exchange | concurrency/reentrancy | N/A | one request per solve; a repeated job may send another | §1.7 | *(documented, docs/design.md, section 5 Workflow)* |
| solver-exchange | resource complexity | disclaimed | the number of issues, and with it the request, grows with the project | §1.12 `size-limits` | *(assumption, Q8)* |
| solver-exchange | x-outbound-requests | claimed | the destination comes only from the plugin settings | §1.11 `solver-address-from-settings` | *(documented, docs/design.md, section 8 Infrastructure)* |
| solver-exchange | x-data-minimization | unresolved | which issue data may leave Redmine towards the solver | §1.18 Q6 | *(inferred, Q6)* |

## 1.8 Assumptions and guarantees about outputs

Text that comes from Redmine stays as untrusted as it was: the plugin does not
clean it. Its own pages escape text through Rails *(assumption, Q7)*.

| Output channel | Component | Taint | Downstream must not assume | Provenance |
| --- | --- | --- | --- | --- |
| Request to the solver | `solver-exchange` | issue ids, coordinates, time windows, service times, priorities, loads and numeric skill ids; start and end points and hours of resources; no names or subjects | that locations are anonymous: a start point can be somebody's home | *(documented, docs/design.md, section 4 Mapping)* |
| Run pages | `run-pages` | planned issues, times, resource names, linked users and error messages of failed runs, which can name the solver address; an issue the viewer may not see appears only as a number, with its planned times or the reason it was left out | that a proposal is final or that arrival times are exact | *(documented, docs/design.md, section 5 Workflow)* |
| Map data inside the run page | `run-pages` | GeoJSON with stops and routes, drawn by `redmine_gtt` | that a line is always a real road: straight lines are labelled as such | *(documented, docs/design.md, section 6 UI)* |
| Changes to issues on apply | `planning-workflow` | dates, times, assignee and a note that names the run | that times were stored when a warning says they were not | *(documented, `lib/redmine_gtt_scheduler/scheduler/solution_applier.rb`, `times_warning` comment)* |
| Stored request and answer | `planning-workflow` | the full JSON of each solve, kept with the run | that coordinates disappear when an issue is moved or deleted | *(documented, docs/design.md, section 3 Data model)* |

## 1.9 Assumptions about dependencies

The plugin relies on Redmine, two plugins and one external service
*(documented, README.md, Requirements)*. It has no gems of its own
*(assumption, Q3)*.

| Dependency | Relied on for | Violation triaged | Provenance |
| --- | --- | --- | --- |
| Redmine core | authentication, project permissions, the right to edit an issue, journals and CSRF protection | upstream (`OUT-OF-MODEL: dependency-contract`) | *(documented, docs/design.md, section 7 Permissions)* |
| redmine_gtt | issue geometry, the map and the safe display of map popups | upstream (`OUT-OF-MODEL: dependency-contract`) | *(documented, README.md, Requirements)* |
| redmine_issue_datetime | the reference zone and the storage of start and due times | upstream (`OUT-OF-MODEL: dependency-contract`) | *(documented, README.md, Requirements)* |
| vroom-express, VROOM and OSRM | a feasible plan for the given request, within their own size and time limits | upstream (`OUT-OF-MODEL: dependency-contract`) | *(documented, README.md, Requirements)* |
| Rails and Ruby's `net/http` | bound query parameters, escaping in views, transactions, job delivery, and timeouts | upstream (`OUT-OF-MODEL: dependency-contract`) | *(assumption, Q7)* |

A dependency that fails its own contract while the plugin uses it correctly is
forwarded upstream. The plugin using a dependency wrongly is in-model.

## 1.10 Adversary model

The list assumes one Redmine instance run by one operator, with the solver on a
private network *(documented, docs/design.md, section 8 Infrastructure)*.

| Actor | In scope? | Capabilities held | Capabilities excluded | Goals | Provenance |
| --- | --- | --- | --- | --- | --- |
| Anonymous or signed-in user without scheduler permissions | **yes** | send any request to any route | holds neither `view_scheduler` nor `manage_scheduler` in the project | read plans; change issues or resources | *(documented, docs/design.md, section 7 Permissions)* |
| Viewer | **yes** | open every run of the project | cannot start, apply or discard runs; cannot manage resources; cannot see issues that Redmine hides from them | change plans; read hidden issues; reach another project's plans | *(documented, docs/design.md, section 7 Permissions)* |
| Dispatcher | **yes** | start, apply and discard runs; enter resource data within the checked ranges | cannot see or edit issues that Redmine does not let them see or edit; cannot change plugin settings | change issues or fields they may not edit; learn names of users outside the project; reach another project's data; overload the solver | *(documented, docs/design.md, section 7 Permissions)* |
| State author | **yes** | choose location, dates, effort, custom values and relations of issues they may edit | holds no scheduler permission through this role | distort a plan; make solving fail or take long | *(assumption, Q1)* |
| Someone on the network between Redmine and the solver | no | read and change requests and answers | none (has already won) | n/a | *(assumption, Q11)* |
| Administrator, operator or author of an installed backend plugin | no | control settings, code and database | none (has already won) | n/a | *(assumption, Q11)* |

## 1.11 Security properties the project provides

Each property names what a violation looks like, how serious it is, and what
turns it off.

- **`module-and-permission-gate`** (`run-pages`, `planning-workflow`,
  `resources`): Every route needs the project module and either
  `view_scheduler` (run list and run page) or `manage_scheduler` (everything
  else). `manage_scheduler` can be granted only to members
  (`app/controllers/scheduler_runs_controller.rb:8`). *Violation symptom*:
  `x-auth-bypass`. *Tier*: security-critical. *Voided by*: nothing in the
  plugin's settings. *(documented, init.rb, `project_module` block)*
- **`apply-needs-issue-edit-rights`** (`planning-workflow`): Applying a run
  needs `manage_scheduler` and also that the user may see every planned issue,
  may edit its attributes, and may change the start date, the due date and, for
  a linked user, the assignee under the workflow. One issue that fails stops
  the whole apply
  (`lib/redmine_gtt_scheduler/scheduler/solution_applier.rb:83`). *Violation
  symptom*: `x-auth-bypass`. *Tier*: security-critical. *Voided by*: nothing in
  the plugin's settings. *(documented, docs/design.md, section 7 Permissions)*
- **`hidden-issues-stay-hidden`** (`run-pages`, `solver-exchange`): A run plans
  only issues that the user who started it may see. On the run page, a stop at
  an issue the viewer may not see is a bare number with its times, without
  subject or location, and the route line of that day is left out. Error
  messages of failed runs carry no text from the solver. *Violation symptom*:
  `info-leak`. *Tier*: security-critical. *Voided by*: another registered
  backend that puts issue data into its error messages. *(documented,
  docs/design.md, section 7 Permissions,
  `lib/redmine_gtt_scheduler/scheduler/route_geo_json.rb`, `call` comment, and
  `adapter.rb`, `SolverError` comment)*
- **`linked-users-are-members`** (`resources`): A resource can be linked only
  to a member of the project, so the form cannot be used to read the name of
  another user. The check runs when the link changes; links made before the
  check existed, or to people who left the project later, stay. *Violation
  symptom*: `info-leak`. *Tier*: security-critical. *Voided by*: nothing in the
  plugin's settings. *(documented, docs/design.md, section 7 Permissions)*
- **`runs-change-state-once`** (`planning-workflow`): A run is applied at most
  once. Solving, applying and discarding lock the run, so a late or repeated
  job cannot change an applied or discarded run. *Violation symptom*:
  `wrong-output`. *Tier*: correctness-only. *Voided by*: nothing in the
  plugin's settings. *(documented,
  `lib/redmine_gtt_scheduler/scheduler/solution_applier.rb`, `call` comment,
  and `app/models/scheduler_run.rb`, `start_solving` comment)*
- **`outdated-plans-are-refused`** (`planning-workflow`): Applying is refused
  when a planned issue was closed, moved to another project, rescheduled,
  reassigned or given another estimate after the run was started. *Violation
  symptom*: `wrong-output`. *Tier*: correctness-only. *Voided by*: writes that
  bypass the issue history. *(documented, docs/design.md, section 5 Workflow)*
- **`nothing-written-before-apply`** (`planning-workflow`, `solver-exchange`):
  Starting, solving or discarding a run changes no issue. *Violation symptom*:
  `wrong-output`. *Tier*: correctness-only. *Voided by*: nothing in the
  plugin's settings. *(documented, docs/design.md, section 5 Workflow)*
- **`runs-stay-in-their-project`** (`run-pages`, `planning-workflow`,
  `resources`): Runs and resources are looked up inside the project of the
  request. The id of another project's resource in the form is ignored.
  *Violation symptom*: `info-leak`. *Tier*: security-critical. *Voided by*:
  nothing in the plugin's settings. *(documented,
  `app/controllers/scheduler_runs_controller.rb`, `find_run` and
  `selected_resources`)*
- **`solver-address-from-settings`** (`solver-exchange`): The built-in adapter
  sends requests only to the address in the plugin settings. No request
  parameter and no issue data can change it
  (`lib/redmine_gtt_scheduler/scheduler/vroom_express_adapter.rb:107`).
  *Violation symptom*: `x-ssrf`. *Tier*: security-critical. *Voided by*:
  choosing another registered backend, which then decides for itself. An HTTP
  proxy set in the environment of Redmine is used as usual. *(documented,
  docs/design.md, section 8 Infrastructure)*
- **`apply-all-or-nothing`** (`planning-workflow`): The apply step changes all
  planned issues in one transaction, or none. If Redmine moves a planned date
  while saving, nothing is applied. Every change to a planned issue is in its
  history. If the tracker of an issue is not enabled for times, a warning names
  it. A date field that a tracker does not use stays empty without a warning.
  *Violation symptom*: `wrong-output`. *Tier*: correctness-only. *Voided by*:
  nothing in the plugin's settings. *(documented,
  `lib/redmine_gtt_scheduler/scheduler/solution_applier.rb`, class comment, and
  docs/design.md, section 5 Workflow)*
- **`run-always-ends`** (`planning-workflow`, `solver-exchange`): A solve that
  starts ends as `proposed` or `failed` with a message, or as `discarded` when
  a user discards it, also when the solver is down or answers with an error.
  *Violation symptom*: `hang`. *Tier*: correctness-only. *Voided by*: a job
  queue without a running worker, or a worker process that is killed. A run
  left in `solving` can be discarded. *(documented, docs/design.md, section 5
  Workflow)*
- **`answers-are-checked`** (`solver-exchange`): The built-in adapter accepts
  only a JSON object with VROOM's success code whose routes, if any, are well
  formed and name only issues and vehicles from the request. Anything else
  fails the run. Issues missing from the answer are not noticed. *Violation
  symptom*: `wrong-output`. *Tier*: correctness-only. *Voided by*: choosing
  another registered backend, which then checks its own answers. *(documented,
  docs/design.md, section 2, Solver adapter)*
- **`request-keeps-work-in-window`** (`solver-exchange`): The request asks for
  plans in which the work also ends inside the issue's time window, apart from
  the rounding of the time fields. Longer work is left out with a reason.
  *Violation symptom*: `wrong-output`. *Tier*: correctness-only. *Voided by*:
  choosing another registered backend, which builds its own request.
  *(documented, docs/design.md, section 4 Mapping)*
- **`resource-values-checked`** (`resources`): A resource is saved only with
  coordinates in the valid range, an end of work after its start, a break that
  fits its window, and a capacity that is not negative. *Violation symptom*:
  `wrong-output`. *Tier*: correctness-only. *Voided by*: values written past
  the validations. *(documented, `app/models/scheduler_resource.rb`,
  validations)*
- **`planning-range-capped`** (`planning-workflow`): One run plans at most 14
  days. *Violation symptom*: `x-oversized-request`. *Tier*: correctness-only.
  *Voided by*: nothing in the plugin's settings. *(documented, docs/design.md,
  section 3 Data model)*
- **`stored-answers-read-safely`** (`run-pages`, `solver-exchange`): An answer
  that cannot be parsed, or a road line that cannot be decoded, does not break
  the run page. The map falls back to straight lines and says so. *Violation
  symptom*: `crash`. *Tier*: correctness-only. *Voided by*: a stored JSON
  object whose lists have another type, from an older version or another
  backend. *(documented, docs/design.md, section 6 UI)*
- **`used-resources-are-kept`** (`resources`): A resource that a plan uses
  cannot be deleted. It can be made inactive. Deleting the whole project
  deletes both. *Violation symptom*: `wrong-output`. *Tier*: correctness-only.
  *Voided by*: nothing in the plugin's settings. *(documented,
  `app/models/scheduler_resource.rb`, `restrict_with_error`)*

### Worked routing examples

De-identified from the backtest.

| Reported | Sink | Attacker needs | Symptom | Routes to | Licensed by |
| --- | --- | --- | --- | --- | --- |
| A viewer reads the subject of a private issue on the run page | `GET scheduler_runs/:id` | `view_scheduler`, no access to the issue | info-leak | `VALID` | `hidden-issues-stay-hidden` |
| A dispatcher changes an issue they cannot edit by applying a run | `POST scheduler_runs/:id/apply` | `manage_scheduler` | x-auth-bypass | `VALID` | `apply-needs-issue-edit-rights` |
| The solver API of the example stack has no authentication | `contrib/vroom/` | access to the container network | missing authentication | `OUT-OF-MODEL: unsupported-component` **(closed)** | §1.3, stated in its README |
| Requests to the solver can be read on the network | solver request | access to the internal network | info-leak | `OUT-OF-MODEL: adversary-not-in-scope` **(escalated)** | §1.10, still an **assumption** |

## 1.12 Security properties the project does *not* provide

The tier is the worst impact of a report the disclaimer would close. A row
marked "absence-based" rests on nothing being promised, so it never closes a
security-critical report on its own.

| ID | The plugin does not provide | Conditions / boundary | Tier | False friend? | Provenance |
| --- | --- | --- | --- | --- | --- |
| `solver-authentication` | Authentication towards the solver, or a check that an answer really comes from it. | `solver-exchange`; stated: a private network is assumed | security-critical | no | *(documented, docs/design.md, section 8 Infrastructure)* |
| `transport-to-the-solver` | Encryption of the solver traffic. The default address uses `http`; an `https` address works. | `solver-exchange`; absence-based | security-critical | no | *(assumption, Q11)* |
| `plan-correctness` | A plan that is optimal, feasible in real traffic, or safe to follow without review. | `solver-exchange`, `planning-workflow`; absence-based | correctness-only | **yes**: planned times look exact and are estimates from map data | *(assumption, Q2)* |
| `unassigned-reasons-from-the-solver` | The solver's own reason why an issue was left out. The plugin derives one from current data. | `run-pages`; stated | correctness-only | no | *(documented, docs/design.md, section 5 Workflow)* |
| `backend-sandbox` | Isolation of other solver backends. An adapter is Ruby code inside Redmine. | `solver-exchange`; stated by the interface | security-critical | **yes**: the registry looks like a plugin sandbox and is only a list of classes | *(documented, docs/design.md, section 2, Solver adapter)* |
| `size-limits` | A limit on the number of issues in a run, of runs, or of stored data, and any rate limit. | `run-pages`, `planning-workflow`, `resources`, `solver-exchange`; absence-based; only the days are capped | security-critical | no | *(assumption, Q8)* |
| `payload-expiry` | Removal of stored requests and answers. They stay with the run, coordinates included. | `planning-workflow`, `solver-exchange`; stated: kept for debugging and to repeat a run | security-critical | no | *(documented, docs/design.md, section 3 Data model)* |
| `changes-without-history` | Detection of any other change before applying a run, such as a new location, priority, skill, load or relation. | `planning-workflow`; stated | correctness-only | **yes**: the check for changed issues looks complete and covers only dates, times, assignee, estimate, status and project | *(documented, docs/design.md, section 5 Workflow)* |
| `times-for-every-tracker` | Times on issues whose tracker is not enabled in `redmine_issue_datetime`. Those issues get only dates and the assignee, and a warning is shown. | `planning-workflow`; stated | correctness-only | no | *(documented, README.md, Installation)* |

Well-known attack classes left to others: cross-site request forgery is handled
by Redmine, overload of the solver by its own limits, and misuse of worker
locations by the organisation that enters them *(assumption, Q8)*.

## 1.13 Downstream responsibilities

- Run the solver on a network that only Redmine can reach, and put access
  control in front of it before opening it further. (`keep-the-solver-private`)
  *(documented, docs/design.md, section 8 Infrastructure)*
- Set the solver address to a service you run. A public service would receive
  the locations of issues and workers. (`use-your-own-solver`) *(assumption,
  Q6)*
- Set limits for request size, number of locations and computing time in the
  solver service. (`set-solver-limits`) *(documented,
  `contrib/vroom/conf/config.yml`, `cliArgs`)*
- Grant `manage_scheduler` to dispatchers and `view_scheduler` to people who
  may see plans and worker names. (`grant-scheduler-permissions-deliberately`)
  *(documented, README.md, Installation)*
- Dispatchers: review a proposal before applying it. Issue authors influence it
  through locations, dates and effort. (`review-a-proposal`) *(documented,
  docs/design.md, section 5 Workflow)*
- Treat the scheduler tables and their backups as location data about workers
  and sites. Prefer a depot over a home address as the start point.
  (`protect-stored-locations`) *(assumption, Q7)*
- Keep a job worker running when you use a queue backend, and keep the queue
  private to Redmine. (`run-a-job-worker`) *(documented, README.md,
  Installation)*
- Enable the planned trackers in `redmine_issue_datetime`.
  (`enable-trackers-for-times`) *(documented, README.md, Installation)*

## 1.14 Known misuse patterns

- **Publishing the example solver stack on the internet.** It has no
  authentication, and anyone could use it. Instead: keep it on an internal
  network. *(documented, contrib/vroom/README.md, opening paragraphs)*
- **Pointing the solver address at Redmine itself or at a third-party
  service.** Every solve then fails, or sends locations to somebody else.
  Instead: use the address of your own vroom-express. *(documented, init.rb,
  `vroom_url` comment)*
- **Using home addresses as start points without telling the workers.**
  Everyone who can see the plans or read the database can learn them. Instead:
  use a depot, or agree on it first. *(assumption, Q7)*

## 1.15 Known non-findings (recurring false positives)

| ID | Components | Symptom / attack class | What gets reported | Conditions for an exact match | Discharged by | Provenance |
| --- | --- | --- | --- | --- | --- | --- |
| `derived-unassigned-reason` | `run-pages` | wrong-output | "the reason shown for an unplanned issue does not match the solver" | the reason is shown under the heading that says it was derived locally, and the issue really was left out | `unassigned-reasons-from-the-solver` | *(documented, docs/design.md, section 5 Workflow)* |

## 1.16 Conditions that would change this model

Revise this model when any of these happens:

- a new route, a new permission, or a REST API for runs and resources;
- new data in the solver request, or a solver outside the operator's network;
- authentication towards the solver, limits on run size, or removal of stored
  payloads;
- another backend shipped with the plugin;
- the first release, or a Redmine major version that changes permissions or
  issue editing;
- an answer to a question in §1.18, or a report that fits no disposition.

## 1.17 Triage dispositions

| Disposition | Meaning | Licensed by |
| --- | --- | --- |
| `VALID` | Breaks a claimed property through an in-scope actor and input. | §1.11, §1.7, §1.10 |
| `VALID-HARDENING` | Breaks no claimed property, but a §1.14 misuse is easy enough to prevent. | §1.14 |
| `OUT-OF-MODEL: trusted-input` | Needs control of an operand marked trusted. | §1.7 |
| `OUT-OF-MODEL: adversary-not-in-scope` | Needs an excluded capability. | §1.10 |
| `OUT-OF-MODEL: unsupported-component` | Lands in out-of-scope code. | §1.3 |
| `OUT-OF-MODEL: non-default-build` | Needs a configuration marked unsupported. | §1.6 |
| `OUT-OF-MODEL: dependency-contract` | A dependency failed its own contract. Forward upstream. | §1.9 |
| `BY-DESIGN: property-disclaimed` | Concerns a property the plugin does not provide. | §1.12 |
| `KNOWN-NON-FINDING` | Matches a §1.15 entry exactly. | §1.15 |
| `MODEL-GAP` | Fits none of the above. | triggers §1.16 |

**Precedence, first matching rule wins:** exact §1.15 match, unsupported
component, unsupported configuration, dependency contract, trusted input,
excluded actor, disclaimed property, violated property (`VALID`, otherwise
possibly `VALID-HARDENING`), and last `MODEL-GAP`.

**Closure constraint, all statuses.** A disposition that closes a report
against the reporter needs a **documented** or **maintainer** claim. An
**inferred** claim only escalates. This model declares `strict`, so an
**assumption** also only escalates. An **assumption** never licenses
`KNOWN-NON-FINDING`, a security-critical disclaimer or `dependency-contract`
under any policy. `VALID` and `MODEL-GAP` are not closes. An escalated finding
keeps its disposition; it is not a `MODEL-GAP`.

## 1.18 Open questions for the maintainers

The questions come in waves and can be answered in one batch, for example "Q1
yes, Q2 no, because ...". Each has a proposed answer.

### Wave 1: scope, solver and reporting

- **Q1**: Are the scope and the roles right, including the state author, who
  influences a plan only by editing issues?
  - Proposed answer: yes, and `test/`, `.github/` and `contrib/vroom` stay out
    of scope
  - Lands in: §1.2, §1.3 and §1.10.
- **Q2**: Is the solver service trusted for the content of its answers?
  - Proposed answer: yes. A plan is a proposal that a person reviews
  - Lands in: §1.8, §1.9 and §1.12.
- **Q3**: Is it right that the plugin starts no processes, reads no files or
  environment variables, and connects only to the solver?
  - Proposed answer: yes, and a change to that is a trigger for §1.16
  - Lands in: §1.5.
- **Q4**: Which channel should receive security reports?
  - Proposed answer: the GTT Project policy that already applies to all
    repositories: GitHub private vulnerability reporting first, and the e-mail
    address in that policy as the fallback. Please confirm that someone reads
    that mailbox
  - Lands in: `SECURITY.md` and §1.1.
- **Q5**: Are the access rules in §1.11 complete and worded correctly?
  - Proposed answer: yes. They now cover hidden issues, read-only fields and
    linked users. Please check the wording
  - Lands in: §1.11.

### Wave 2: data, limits and running side by side

- **Q6**: Which data may be sent to the solver?
  - Proposed answer: ids, coordinates, times and numbers, but no names,
    subjects or descriptions. Choose between a guarantee in §1.11 and a plain
    description in §1.8
  - Lands in: §1.11 or §1.12.
- **Q7**: Are locations of workers and stored plans personal data that the
  operator must protect?
  - Proposed answer: yes. The plugin keeps them as long as the run exists and
    escapes text on its own pages, and the rest is the operator's job
  - Lands in: §1.8, §1.13 and §1.14.
- **Q8**: Is it acceptable that only the number of days is limited, not the
  number of issues, runs or views?
  - Proposed answer: yes, as a stated limit. The solver service has its own
    limits
  - Lands in: §1.7 and §1.12.
- **Q9**: Is "the last write wins" acceptable when two people edit the same
  resource?
  - Proposed answer: yes, because runs are locked and a resource is a small
    form
  - Lands in: §1.7.

### Wave 3: excluded actors and upkeep

- **Q10**: Is a deployment for production use supported before the first
  release?
  - Proposed answer: not yet. The README says early development, and the model
    says the same until a release changes it
  - Lands in: §1.2 and §1.6.
- **Q11**: Are administrators, backend plugins, the job queue and the network
  to the solver out of scope as attackers?
  - Proposed answer: yes. The operator provides a private network and a private
    queue
  - Lands in: §1.3, §1.10 and §1.12.
- **Q12**: How is this model kept up to date?
  - Proposed answer: `strict` policy, bound again to each release
  - Lands in: §1.1 and §1.16.

## 1.19 Machine-readable companions

`threat-model.yaml` is an index derived from this document and bound to its
SHA-256. `threat-model.json` is a flat export for consumers of the plugin's
report schema. The order of authority is prose, then YAML, then JSON, and both
files are regenerated after every change here.

The JSON schema has no value for `OUT-OF-MODEL: dependency-contract` and folds
**assumption** into `inferred`. Its description and trust-boundary texts were
completed by hand. Triage reads the prose and the YAML, not the JSON alone.

## Glossary

- **Threat model**: the written security contract between the plugin and the
  people who run it or build on it. It is not a list of bugs.
- **Disposition**: the single answer a report gets (§1.17).
- **Disclaimed property**: something the plugin openly does not promise.
- **False friend**: a feature that looks like protection and is not.
- **Provenance tag**: who said so. Only **documented** and **maintainer**
  claims can close a report.
- **Sink**: the place where outside data enters, such as a route or a field.
- **Run**: one planning attempt with its request, answer and proposal.
- **Resource**: a worker, crew or vehicle that can be given work.
- **Apply**: the step that writes a proposal to the issues.
- **State author**: a user who influences a plan only by editing issues.

# Prepare an npm cache copy

`mantle cache-migrate` is an optional copy-first npm cache pilot. It is never
loaded by shell startup. Planning queries the explicitly selected npm version
and effective cache path, records bounded source identities and digests, and
writes a private plan. Source and destination must be absolute, owned paths;
the destination must not exist. Stop processes that write to the source cache.

```sh
mantle cache-migrate plan --source /absolute/current/npm-cache \
  --destination /absolute/new/npm-cache --output /absolute/private/plan.json \
  --npm /absolute/path/to/npm
# Review the private plan before applying it.
mantle cache-migrate apply --plan /absolute/private/plan.json \
  --journal /absolute/private/journal.json
mantle cache-migrate rollback --journal /absolute/private/journal.json
```

Python 3.9+ and a working npm executable are required only for these selected
operations. Plans and journals contain private paths: keep them outside Git and
do not paste them into public issues. The `reviewed` catalog status describes
the inspected command requirements, not human approval or a native Mac result.

Apply rechecks source, tool and configuration facts, exclusively reserves the
journal and destination, then copies regular files and modes while preserving
the original cache and all npm configuration. It refuses symlinks, hardlinks,
special files, excessive inventories, stale plans and existing destinations.
Limits are 4096 entries, 2 GiB total and 16 directory levels. An interrupted
copy is preserved with an incomplete journal; automatic resume and deletion
are intentionally unavailable. Review it locally and prepare a fresh plan and
destination when safe. A repeat apply never overwrites that attempt.

Success means `copied-awaiting-manual-cutover`. This command does not select the
new cache or retire the original. Test npm against the prepared copy separately
before choosing any effective configuration change. The original remains the
recovery source. Native Mac configuration precedence, actual private-cache
cutover and any later retirement remain issue57 acceptance.

Rollback verifies that source, copied contents and effective configuration still
match the completed plan. It moves the unchanged prepared copy to a new private
quarantine and records its location; no cache bytes are deleted. Added or
changed data refuses rollback and remains available for local reconciliation.
Changing npm configuration after apply also requires manual reconciliation.

The focused suite exercises real disposable filesystem copies, interruption,
stale/configuration drift, conflicts, private permissions and rollback
preservation using controlled npm observations. A separate real npm 11.19.0 rehearsal against disposable cache bytes also
passes plan/apply/rollback, preserving the original and effective configuration.
These controls do not attest a
real user's npm configuration or native macOS. Keep remaining snags in
[#57](https://github.com/egohygiene/mantle/issues/57) and the
[foundation roadmap](https://github.com/egohygiene/.github/issues/96).

ADR not required: this implements the bounded first npm pilot within Mantle's
existing explicit-command ownership and recovery boundaries. It does not add a
generic home-directory mover or change shell initialization.

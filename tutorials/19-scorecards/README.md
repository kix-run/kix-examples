# 19 — Scorecards and compile-time policy

> **Recommended reading:** [10-reuse-packages](../10-reuse-packages/)
> (the cluster body here is identical to 10's),
> [06-service-dep](../06-service-dep/),
> [08-namespace-deps](../08-namespace-deps/),
> [09-typed-options](../09-typed-options/).

Kix has a compile-time rule engine called the **scorecard**. Rules
run during `nix build` and can fire findings at four levels —
`manifest`, `package`, `namespace`, `cluster` — with `info`,
`warning`, or `error` severity.

`error` findings at the first three levels fail the build; cluster-
level errors land in `result/kix-scorecard.json` (see the note
below). All findings appear in the JSON regardless.

This example reuses the multi-instance layout from `10` so the
cluster-level rule has more than one gateway to inspect. The scorecard
turns on three things: one built-in rule category, one package-level
custom rule, and one cluster-level custom rule.

**You'll learn:** how to enable the scorecard, how to use built-ins,
how to override severity, how to scope custom rules with
`meta.provides`, and which findings can fail the build.

## Layout

```
cluster.nix                # the cluster — instances, namespaces, wiring
scorecard.nix              # the rules we want true about the cluster
reverse-proxy-package.nix  # proxy package, plus a capability marker for rules
```

The scorecard lives in its own file because it is the focus of this
example. Open `cluster.nix` and look for the `scorecard` attribute:
the cluster imports `./scorecard.nix` and passes in `lib` and `kix`.

## The scorecard

Open `scorecard.nix`. The top-level shape is small: `enable = true`,
one `levels` entry, and a `rules` attrset. The `rules` attrset
turns on the built-in `reliability` category and adds two custom rules
under `custom`.

### Rule 1 — Built-in `reliability` + a raised level

`kix.rules.reliability` bundles `hasCpuRequest`, `hasMemoryRequest`,
`hasCpuLimit`, `hasMemoryLimit`, `hasLivenessProbe`, `hasReadinessProbe`,
`hasTerminationGracePeriod`, and `volumeHasSource`. They run as `warning`/`info` by default. An entry in `levels`
lets you raise one rule to `error` without copying or forking the
built-in category.

### Rule 2 — `proxyMaxBodySizeMustBeExplicit` (package-level)

In `scorecard.nix`, look at
`custom.proxyMaxBodySizeMustBeExplicit`. It is a package-level rule, so
it runs once per instance and can inspect that instance's resolved
`config`.

The `appliesTo` function scopes the rule to packages whose
`meta.provides` includes `"reverse-proxy"`. That marker is declared in
`reverse-proxy-package.nix`, in the package's `meta` attrset.

Nginx rejects request bodies larger than its default 1 MB. Encoding
that as a rule forces every reverse-proxy instance to set a value
explicitly, instead of leaving the limit implicit.

### Rule 3 — `noProxyPathCollision` (cluster-level)

In `scorecard.nix`, look at `custom.noProxyPathCollision`. It is a
cluster-level rule, so its `check` function receives `allInstances`
across every namespace.

The rule flattens that namespace map, keeps only reverse-proxy
instances with the `isProxy` helper, groups them by `proxyPath`, and
reports any path with more than one owner.

Only a cluster-level rule can catch this. A manifest-level rule sees
one resource at a time; a package-level rule sees one instance. Checks
that compare instances need the cluster as input.

> [!NOTE]
> **Cluster-level findings don't currently fail `nix build` on their
> own** — they appear in `result/kix-scorecard.json` with the right
> severity, but the build keeps going.
> Manifest/package/namespace-level errors *do* fail the build via
> Kix's assertion mechanism (build stops, finding is also in the
> JSON). In production, CI tooling should read the JSON and fail
> if `summary.errors > 0`.

## Run

```sh
# kind cluster assumed up — see the top-level README if not
kix deploy 19-scorecards -y

# As in 10, two terminals.
kix pf 19-scorecards -n app-v1 gateway 8081:80    # blocks
kix pf 19-scorecards -n app-v2 gateway 8082:80    # other terminal
```

```sh
curl http://localhost:8081/v1/   # → Response from app-v1
curl http://localhost:8082/v2/   # → Response from app-v2
```

Inspect findings:

```sh
cat result/kix-scorecard.json | jq .summary
cat result/kix-scorecard.json | jq '.findings[] | select(.severity=="error")'
```

## Things to try

- **Force a probe miss:** delete `livenessProbe` from
  `reverse-proxy-package.nix`. Build fails with a clear assertion
  message — that's `reliability.hasLivenessProbe` + the raised level
  working together.
- **Force a body-size default:** change `maxBodySize = "10m";` to
  `maxBodySize = "1m";`. Build fails (package-level error).
- **Force a path collision:** change `proxyPath = "/v2/";` to
  `"/v1/";`. Build succeeds, but the finding appears in
  `result/kix-scorecard.json` (see the note above on cluster-level
  rules).
- **Soften a built-in:** add
  `levels."reliability.hasCpuLimit" = { level = "info"; reason = "..."; };`.
  The CPU limit warnings drop to `info`. A lower level needs a
  reason.
- **Disable a rule:** add
  `levels."reliability.hasTerminationGracePeriod" = { level = "off"; reason = "..."; };`.
  Its findings leave the report, and `kix check` counts the rule as off.

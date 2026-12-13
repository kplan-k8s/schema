# KPlan schema

The contract shared by application packages, platform settings and engines:
`Application` and everything it contains, and `PlatformSettings`. Packages and platforms are
written against this schema; engines turn both into Kubernetes manifests.

- [Schema reference](docs/reference.md): generated from the docstrings, shipped with the module
- Reference engine, guides and examples: the KPlan engine repository

## Using the module

Packages, platforms, engines and handlers name the schema version they are written for in their
`kplan.yaml`:

```yaml
spec:
  schema:
    version: <version>
```

kplan checks that all modules of an instance agree on it and provides the schema when it
renders (`kplan run`, `render`): packages have no `kcl.mod` of their own (see the
[package library template](https://github.com/kplan-k8s/package-template)). Packages of a library
may use different schema versions. Used directly from KCL:

```toml
[dependencies]
schema = { oci = "oci://ghcr.io/kplan-k8s/schema", tag = "<version>" }
```

## Mirrors and private registries

On a private setup, e.g. Gitea with Harbor or Gitea's own package registry, the schema can come
from a mirror instead of `ghcr.io/kplan-k8s/schema`:

1. Copy the versions you use into your registry, e.g. with a Harbor replication rule from
   `ghcr.io`, or `oras cp ghcr.io/kplan-k8s/schema:<version> <registry>/<project>/schema:<version>`.
2. Name the mirror in the platform's `kplan.yaml`; everyone using the platform then fetches the
   schema from there:

   ```yaml
   spec:
     schema: { type: oci, url: <registry>/<project>/schema, version: <version> }
   ```

   For a platform that gives only the version, the environment variable `KPLAN_SCHEMA_OCI`
   names the mirror instead, wherever kplan resolves (developers, the lock workflow; see
   kplan's [environment](https://github.com/kplan-k8s/cli#environment)).

Lock files record the URL the schema was resolved from; Argo CD's plugin renders from them and
needs only read access to the mirror (see [argocd-cmp](https://github.com/kplan-k8s/argocd-cmp#usage)). Used
directly from KCL, the dependency names the mirror: `schema = { oci = "oci://<registry>/<project>/schema", tag = "<version>" }`.

## Development

Prerequisite: [KCL](https://www.kcl-lang.io/docs/user_docs/getting-started/install) 0.13.x.

| Command | What it does |
|---------|--------------|
| `make check` | tests, lint and docs check; run before every commit |
| `make test` | schema checks in `tests/` (`make test RUN=<regex>` runs matching tests only) |
| `make docs` | regenerates `docs/reference.md` after docstring changes |
| `make release` | bumps the version, commits, tags and pushes to git; the repository's workflow publishes the module |
| `make build push CUSTOM_OCI=<registry>` | pushes a build, e.g. to a private registry for tests |

Schema changes usually come with engine changes: check out this repository as `schema/` inside the
engine repository and run the engine's `make check` as well before releasing. Record changes,
with their reasons, in `CHANGELOG.md`.

## Compatibility

`kplan.yaml` holds the schema's version (with `kcl.mod`, which `make version` keeps equal) and
how far back it is compatible: `compatible.packages` and `compatible.settings` are the oldest
schema versions that packages (and handlers) and platform settings may be written for to render
with this schema. kplan chooses a platform's toolchain by them: an engine renders packages
written for any schema version from `compatible.packages` up to its own schema version. Raise a
bound when a change breaks what was written for older versions:

| Compatible: the bound stays | Breaking: raise the bound |
|---|---|
| new optional attributes, new schemas | removing or renaming an attribute |
| new values in a union (`"a" \| "b" \| "c"`) | a new required attribute |
| checks that only concern new attributes | stricter checks on existing attributes |
| new data types, services, codes | changing a default |
| a new settings attribute the engine has a default for, or needs only when a package uses the feature | a new settings attribute the engine needs for every render |

The schemas handlers implement (e.g. `GatewayAuthentication`) count as part of the packages' bound,
as handlers follow the packages' rule.

## License

Apache-2.0, see [LICENSE](LICENSE). Copyright The KPlan authors.

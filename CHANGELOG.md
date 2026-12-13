# Changelog

Decisions about the schema, with their reasons; newest first. Versions are those of `kcl.mod`.

## 2026-12-13

- The workflow `publish.yml` publishes a version tag to ghcr.io after `make check`: official
  releases reach the registry only through the repository's workflows, never from a Makefile.
- Documentation: kplan-cli is now `kplan`.
- Licence: Apache-2.0, copyright "The KPlan authors". The licence of what KPlan builds on
  (Kubernetes, Argo CD, KCL), permissive so that organisations can build private engines,
  packages and platforms on it, with a patent grant. The templates are MIT-0, the package library
  MPL-2.0.

## 2026-12-12

- `kplan.yaml` (kind `KPlanSchema`) declares how far back the schema is compatible:
  `compatible.packages` and `compatible.settings`, so that packages and platforms need not move
  with every schema version (kplan-cli 0.11.0 chooses a platform's toolchain by them; design in
  the engine repository, `docs/concepts/schema-compatibility.md`). Two bounds, as a break in the
  platform settings concerns only platform owners. It also holds the version, as the engine's
  does. First bounds: 0.1.17 for both, as all packages and platforms in use are on 0.1.17; older
  versions would need checking for nothing (the last breaks: 0.1.16 for handlers, 0.1.10 for
  packages, 0.1.6 for settings).

- Files from Secrets that exist already: `SecretReference` items with `volume` are mounted like
  `Secret` items, e.g. a certificate Secret created elsewhere. A general fallback, so that
  packages need no `VolumeAdvanced` escape hatch for it.
- `Certificate` data items and `PlatformSettings.certificates`: a package asks for a TLS
  certificate for a host name of the instance (its own, or that of `direct` ports with a
  `dnsSuffix`), the platform names the issuer. The package says what it needs, the platform how
  it is issued, as with secrets; the usual case for protocols the gateway does not terminate
  (IMAP, MQTT). Not a service: it is mounted like other data items. `dnsSuffix` must be one of a
  direct port, else the host name has no DNS record.

- `AuthenticationSettings.upfront`, `InstanceConfig.requireLogin` and the kind
  `GatewayAuthentication`: applications without a login of their own (e.g. MeTube) are protected
  by the gateway if the instance owner asks for it, and public otherwise. A flag of the existing
  service rather than a new one: the gateway needs the same issuer and client. The engine passes
  them to the platform as a custom resource, so that platforms plug in their identity-aware proxy
  with a handler.
- `OIDC_OP.endpoints` (authorization, token, JWKS; templates with `{applicationId}`),
  `AuthenticationSettings.clientId`, and in `GatewayAuthentication` the endpoints, the client id
  and the name of the client secret in the store: gateways that log users in on behalf of an
  application need them at render time, and they describe the platform's identity provider, not
  a handler.

## 2026-12-11

- `ValueResolver.code` names `component-url` (engine 0.1.21) as the way to address other
  components: the engine knows the scheme and port of its Services, the package doesn't.
- `Database.extensions` and `DatabaseServer.extensions`, and several servers per database type
  in `PlatformSettings.databases`: a package states the extensions it needs, the platform those
  each server provides, and the engine picks a matching server. A list per type keeps existing
  settings valid.
- The Redis codes `username` and `password` stay, though the reference engine leaves them out
  (it runs Redis without authentication): other engines may secure Redis.
- The `AuthenticationSettings` env code `scopes_space`: many applications expect their scopes
  separated by spaces, as in OAuth; a second code rather than a separator attribute, so that one
  service can pass both forms.
- `InstanceConfig.volumeGid` overrides the volumes' group, which defaults to the components'
  `gid` (engine 0.1.20); before, an instance had to set it for non-root applications.

## 2026-12-10

- 0.1.12: `ComponentTask.timeout` (seconds, Job `activeDeadlineSeconds`). Argo CD waits for a
  `runOnDeploy` Job; without a limit, a pod that never starts (image pull, missing secret,
  unschedulable) blocked the sync indefinitely. The limit counts from the Job's start, so it
  covers those cases. It is a package attribute: only the package knows how long its job may
  run (a large migration); the engine sets the default.
- 0.1.12: `OIDC_OP.issuer`, the issuer as the identity provider forms it, with
  `{applicationId}`. `issuerBase` + id could not express Authentik's trailing slash, and OIDC
  clients compare issuers exactly. A template rather than a suffix, because it also covers
  providers with one issuer for all applications. `issuerBase` stays; a platform sets one of
  them.

## 2026-11-25

- 0.1.11: `ComponentTask.runOnDeploy`: a Job run on every deployment, e.g. database migrations.
  A plain Job can't take a new image (its pod template is immutable), so the engine makes it a
  hook of the GitOps tool. A flag stating the purpose rather than generic annotations, so that
  packages don't depend on Argo CD. Not with `schedule`.

## 2026-11-13

- 0.1.10: `Metadata.images` (`ImageSpecs`: an `Image` with `releaseNotes`, placeholders
  `{version}` and `{tag}`); units take their images from there. Repository, tag and release
  notes are in one place with the package's other information, and packages with several images
  name the release notes of each. Placeholders, because KCL config values can't be rewritten
  from the schema; `kplan-cli describe` fills them in.

## 2026-11-07

- 0.1.8: the `volume` of Configuration and Secret items must be a DNS label (Kubernetes rejects
  others as volume names).
- 0.1.7: the probe timing profile is chosen by the instance (`InstanceConfig.probeTiming`), not
  the package: how quickly a failure must be noticed depends on how important the service is,
  which only its owner knows.
- 0.1.6: `PlatformSettings.probes` holds all timing profiles: `normal` (required) and `fast`,
  `relaxed`, `slow`, which override it attribute by attribute, so platforms state only the
  differences.

## 2026-10-31

- 0.1.4: `Metadata.contact`: how to reach the package's owner.

## 2026-10-28

- `Metadata.category` is not used: the category of a package is in its `kplan.yaml`, where it
  names the repository path it is published under.

## 2026-10-25

- 0.1.1: `Port.sessionAffinity` accepts only "" and "ClientIP", and not on `hidden` ports.

## 2026-10-21

- Custom resource handlers: `PlatformSettings.customResources` installs handlers that validate
  and render kinds of custom resources, with the operator's settings. The engine can't know
  every CRD; handlers let operators add kinds without a new engine. Handlers give packages a
  schema per kind (extending `CustomResource`); `Metadata.customResourceHandlers` names the
  handlers a package was developed with, so instance owners know what to ask for.

## 2026-10-20

- `Application.customResources`: resources the engine does not generate, with the instance's
  metadata; RBAC, NetworkPolicy and cluster-scoped kinds are rejected, as they are the
  platform's. `Application.advancedList` is deprecated in their favour.
- Sets of volumes: `PersistenceSpecs.multiple`, bound to a `VolumeSet`, for applications that
  take any number of volumes (e.g. media libraries).

## 2026-10-19

- `InstanceConfig`: the instance owner's operational settings: the volume for each storage
  requirement, `volumeGid`, `criticality` and `sizing` per component. Storage is bound by the
  instance, not the package: the package states what it needs (`Metadata.persistence`), the
  owner of the instance decides where it lives.
- Security from the component's `uid`/`gid` (default 1000) instead of a pod security setting;
  `SecurityCapabilities` for Linux capabilities; `PlatformSettings.security` limits the level per
  cluster and namespace. Pods meet the "restricted" standard unless a package asks for more.
- `Sizing.memory` replaces `Sizing.size` (kept as alias); storage sizes are validated as
  Kubernetes quantities; `BaseUnit.readOnlyRootFilesystem`.

## 2026-10-18

- First version of the schema in this repository, after a review: deprecated features removed,
  documentation independent of a particular engine.

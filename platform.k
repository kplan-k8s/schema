import regex


schema PlatformSettings:
  """Settings of a platform (layer 3), maintained by the platform operator.

  Packages never see these directly; the engine combines them with an Application.

  Available functionality depends on engine.

  Attributes
  ----------
  defaultNamespace : str, required
      Namespace used unless the `instanceNamespace` option or ARGOCD_APP_NAMESPACE is set.
  stage : str, required
      Stage of the platform ("dev", "eval", "integration" or "prod"); `instanceStage` option overrides it.
  persistence : {str: str}, required
      Storage class per access pattern (see PersistenceSpecs.pattern); empty values fall back to `storageClass`.
  storageClass : str, required
      Default storage class.
  vendorLabel : str, required
      Domain prefix of platform labels, e.g. "example.com" gives "example.com/environment"; default "kplan.io"
  commonLabels : {str: str}, required
      Labels added to every resource.
  commonAnnotations : {str: str}, required
      Annotations added to every resource.
  revisionHistoryLimit : int, required
      Revision history kept for Deployments, StatefulSets and DaemonSets.
  timezone : str, required
      Value of the TZ variable in every container.
  networking : Networking, required
      Ingress gateways and network ranges.
  probes : ProbeProfiles, required
      Probe timing per profile (`InstanceConfig.probeTiming`): "normal" complete, the others overriding it
      attribute by attribute.
  sizingCPU : SizingPower, required
      CPU requests/limits per Sizing.speed.
  sizingRAM : SizingMemory, required
      Memory requests/limits per Sizing.size.
  secretProviders : {str: SecretProvidersSettings}, required
      Secret stores (external-secrets SecretStore names); the first one is the default.
  email : EMail, required
      Outgoing mail server.
  ldapServer : LDAPServer, required
      LDAP server.
  databases : {str: DatabaseServer | [DatabaseServer]}, required
      Database servers per type ("mariadb", "postgresql", ...); several per type when they
      provide different extensions: the first that provides all a package requires is used.
  redis : Image, required
      Image for Redis services.
  memcached : Image, required
      Image for Memcached services.
  nettool : Image, required
      Image for NetTool services.
  authentication : OIDC_OP, required
      OpenID Connect provider.
  security : SecurityLimits, optional
      Most permissive Pod Security Standard level packages may require, for the cluster and
      per namespace.
  certificates : CertificateIssuer, optional
      Issuer of the TLS certificates of `Certificate` data items; without it, packages with
      certificates cannot be rendered.
  customResources : {str: CustomResourceHandler}, optional
      Handlers for kinds of `Application.customResources`, by name. Kinds without a handler are
      rendered generically.
  """
  defaultNamespace: str
  stage: str
  persistence: {PersistenceAccessPatternTypes: str}
  storageClass: str
  vendorLabel: str = "kplan.io"
  commonLabels: {str: str}
  commonAnnotations: {str: str}
  revisionHistoryLimit: int
  timezone: str
  networking: Networking
  probes: ProbeProfiles
  sizingCPU: SizingPower
  sizingRAM: SizingMemory
  secretProviders: {str: SecretProvidersSettings}
  email: EMail
  ldapServer: LDAPServer
  databases: {str: DatabaseServer | [DatabaseServer]}
  redis: Image
  memcached: Image
  nettool: Image
  authentication: OIDC_OP
  security?: SecurityLimits = SecurityLimits {}
  certificates?: CertificateIssuer
  customResources?: {str: CustomResourceHandler}

schema SecurityLimits:
  """Most permissive Pod Security Standard level the components of packages may require.

  The level a component requires follows from its `uid` and the capabilities it gets (see
  `SecurityCapabilities`); rendering fails if it exceeds the limit for the target namespace.
  Label the namespaces accordingly (pod-security.kubernetes.io/enforce) so that the cluster
  enforces the same limits.

  Attributes
  ----------
  enable : bool, optional
      True to enable Pod Security Standard and `securityContext`, False otherwise; default True
  level : "restricted" | "baseline" | "privileged", optional
      Limit for all namespaces without an entry in `namespaces`; default "baseline".
  namespaces : {str: "restricted" | "baseline" | "privileged"}, optional
      Limits per namespace, by regular expression matching the whole namespace name; the first
      matching entry replaces `level`, e.g. { "kube-system|monitoring" = "privileged" }.
  """
  enable?: bool = True
  level: SecurityLevels = "baseline"
  namespaces: {str: SecurityLevels} = {}

  check:
    all p, _ in namespaces { regex.compile( p ) }, \
      "namespaces: invalid regular expression ${', '.join( [p for p, _ in namespaces if not regex.compile( p )] )}"

schema CertificateIssuer:
  """Issuer of TLS certificates: the engine creates a cert-manager Certificate per `Certificate`
  data item.

  Attributes
  ----------
  name : str, required
      Name of the cert-manager issuer.
  kind : "ClusterIssuer" | "Issuer", optional
      Kind of the issuer; an "Issuer" must exist in the namespace of each instance.
  """
  name: str
  kind: "ClusterIssuer" | "Issuer" = "ClusterIssuer"

schema Networking:
  """Network settings of the platform.

  Attributes
  ----------
  ingress : {str: GatewayAPIGateway}, required
      Gateway per stage. Stages without an entry use the "eval" entry.
  keyLBAllocation : str, optional
      Annotation key for the load balancer pool of "direct" ports.
  keyDNSAllocation : str, optional
      Annotation key for the DNS name of Services with a `dnsSuffix`.
  clusterDomain : str, optional
      Cluster DNS domain.
  rangeHosts : str, required
      CIDR of the nodes (resolve code "net-range", param "hosts").
  rangeServices : str, required
      CIDR of the Services (resolve code "net-range", param "services").
  """
  ingress: {str: GatewayAPIGateway}
  keyLBAllocation: str = ""
  keyDNSAllocation: str = ""
  clusterDomain: str = "cluster.local"
  rangeHosts: str
  rangeServices: str

schema GatewayAPIGateway:
  """A Gateway API Gateway that HTTPRoutes attach to.

  Attributes
  ----------
  name : str, required
      Gateway name.
  namespace : str, required
      Gateway namespace.
  section : str, required
      Listener (sectionName) to attach to; empty for all listeners.
  domain : str, required
      DNS domain; instances get "<instance>.<domain>".
  """
  name: str
  namespace: str
  section: str
  domain: str

schema ProbeProfiles:
  """Probe timing per profile, chosen by instances with `InstanceConfig.probeTiming`, e.g.
  { normal = { interval = 10, ... }, relaxed = { interval = 30, livenessInterval = 120 } }.

  Attributes
  ----------
  normal : ProbeSettings, required
      Timing of the profile "normal" (the default), and of startup probes for all profiles.
  fast : ProbeTiming, optional
      Profile "fast", e.g. to detect failures early; without it "normal".
  relaxed : ProbeTiming, optional
      Profile "relaxed", e.g. for applications that log every probe; without it "normal".
  slow : ProbeTiming, optional
      Profile "slow", probing even more rarely than "relaxed"; without it "normal".
  """
  normal: ProbeSettings
  fast?: ProbeTiming
  relaxed?: ProbeTiming
  slow?: ProbeTiming

schema ProbeSettings:
  """Probe timing of the profile "normal"; also that of startup probes.

  Attributes
  ----------
  interval : int, required
      periodSeconds of readiness probes, and of liveness probes without `livenessInterval`.
  livenessInterval : int, optional
      periodSeconds of liveness probes; default `interval`. Liveness only restarts a container,
      so it can be probed less often than readiness.
  timeout : int, required
      timeoutSeconds of all probes.
  failures : int, required
      failureThreshold of readiness and liveness probes.
  startupFailures : int, required
      Default startup budget in seconds (startup probes run every second).
  delay : int, required
      initialDelaySeconds of readiness and liveness probes.
  """
  interval: int
  livenessInterval?: int
  timeout: int
  failures: int
  startupFailures: int
  delay: int

  check:
    interval > 0 and _unsetOrPositive( livenessInterval ), "probe intervals must be greater than 0"

schema ProbeTiming:
  """Probe timing of a profile (`InstanceConfig.probeTiming`); attributes not set are those of
  the profile "normal".

  Attributes
  ----------
  interval : int, optional
      periodSeconds of readiness probes, and of liveness probes without `livenessInterval`.
  livenessInterval : int, optional
      periodSeconds of liveness probes.
  timeout : int, optional
      timeoutSeconds of readiness and liveness probes.
  failures : int, optional
      failureThreshold of readiness and liveness probes.
  delay : int, optional
      initialDelaySeconds of readiness and liveness probes.
  """
  interval?: int
  livenessInterval?: int
  timeout?: int
  failures?: int
  delay?: int

  check:
    _unsetOrPositive( interval ) and _unsetOrPositive( livenessInterval ), "probe intervals must be greater than 0"

_unsetOrPositive = lambda v: any -> bool {
    v == Undefined or v == None or v > 0
}

schema SizingPower:
  """CPU per Sizing.speed.

  Attributes
  ----------
  economic : ResourceSpec, required
      CPU for "economic".
  normal : ResourceSpec, required
      CPU for "normal".
  fast : ResourceSpec, required
      CPU for "fast".
  power : ResourceSpec, required
      CPU for "power".
  """
  economic: ResourceSpec
  normal: ResourceSpec
  fast: ResourceSpec
  power: ResourceSpec

schema SizingMemory:
  """Memory per Sizing.size.

  Attributes
  ----------
  tiny : ResourceSpec, required
      Memory for "tiny".
  small : ResourceSpec, required
      Memory for "small".
  medium : ResourceSpec, required
      Memory for "medium".
  large : ResourceSpec, required
      Memory for "large".
  xlarge : ResourceSpec, required
      Memory for "xlarge".
  """
  tiny: ResourceSpec
  small: ResourceSpec
  medium: ResourceSpec
  large: ResourceSpec
  xlarge: ResourceSpec

schema ResourceSpec:
  """Request and limit as Kubernetes quantities.

  Attributes
  ----------
  request : str, required
      Request, e.g. "100m" or "256Mi".
  limit : str, required
      Limit.
  """
  request: str
  limit: str

schema SecretProvidersSettings:
  """A secret store.

  Attributes
  ----------
  refreshInterval : str, required
      ExternalSecret refresh interval, e.g. "1h".
  """
  refreshInterval: str

schema EMail:
  """Mail settings.

  Attributes
  ----------
  server : MailServer, required
      SMTP server.
  defaultSenderDomain : str, optional
      Domain for sender addresses (resolve code "defaultSenderDomain").
  """
  server: MailServer
  defaultSenderDomain: str = ""

schema DatabaseServer:
  """A database server.

  Attributes
  ----------
  server : str, required
      Host name.
  port : int, required
      Port.
  extensions : [str], optional
      Extensions the server provides, by the names the database uses, e.g. "vector".
  """
  server: str
  port: int
  extensions?: [str] = []

schema OIDCEndpoints:
  """Endpoints of an OpenID Connect provider, as in its discovery document, with
  `{applicationId}` for the application id where the provider forms them per application.

  Attributes
  ----------
  authorization : str, required
      Authorization endpoint, e.g. "https://auth.example.com/application/o/authorize/" (Authentik).
  token : str, required
      Token endpoint, e.g. "https://auth.example.com/application/o/token/".
  jwks : str, required
      URI of the signing keys (JWKS), e.g. "https://auth.example.com/application/o/{applicationId}/jwks/".
  """
  authorization: str
  token: str
  jwks: str

schema OIDC_OP:
  """OpenID Connect provider.

  Attributes
  ----------
  issuer : str, optional
      The issuer of an application, exactly as the provider forms it, with `{applicationId}` for
      its application id, e.g. "https://auth.example.com/application/o/{applicationId}/"
      (Authentik), "https://sso.example.com/realms/{applicationId}" (Keycloak, a realm per
      application); without the placeholder, the issuer of all applications (one realm).
  issuerBase : str, optional
      Issuer URL prefix; the application id is appended. Use `issuer` instead for providers whose
      issuers end otherwise, e.g. with "/".
  scopes : [str], required
      Default scopes.
  endpoints : OIDCEndpoints, optional
      The provider's endpoints, for gateways that log users in on behalf of applications and do
      not read the provider's discovery document (e.g. Airlock Microgateway).
  """
  issuer?: str
  issuerBase?: str
  scopes: [str]
  endpoints?: OIDCEndpoints

  check:
      bool( issuer ) != bool( issuerBase ), "set one of issuer or issuerBase"
      not issuer or not regex.match( issuer.replace( "{applicationId}", "" ), r".*[{}]" ), \
          "issuer '${issuer}': the placeholder is {applicationId}"


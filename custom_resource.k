import regex

# Kinds an application must not create as custom resources: RBAC and network rules have their
# own schema (SecurityAccess, SecurityNetwork); the others are cluster-scoped or platform-owned.
_RESERVED_KINDS = [
    "Role", "RoleBinding", "ClusterRole", "ClusterRoleBinding", "NetworkPolicy", "Namespace"
    "ResourceQuota", "LimitRange", "CustomResourceDefinition", "PersistentVolume", "StorageClass"
    "ValidatingWebhookConfiguration", "MutatingWebhookConfiguration", "PriorityClass"
]

# RFC 1123 subdomain: the name format of most Kubernetes objects.
_DNS1123_SUBDOMAIN = r"^[a-z0-9]([-a-z0-9]*[a-z0-9])?(\.[a-z0-9]([-a-z0-9]*[a-z0-9])?)*$"

schema CustomResource:
    """Common part of all custom resources: the plain form (`CustomResourceExpert`) and the schemas of
    handlers (e.g. `ServiceMonitor`). Handler schemas extend it, fix `apiVersion` and `kind` and
    add their own attributes; they cannot be rendered without a handler. The engine sets
    `metadata` as for its own resources: name, namespace, common labels and annotations. Only
    namespaced resources are supported.

    Attributes
    ----------
    apiVersion : str, required
        API group and version, e.g. "monitoring.coreos.com/v1"; "v1" for the core group.
    kind : str, required
        Resource kind, e.g. "PrometheusRule". RBAC, NetworkPolicy and cluster-scoped kinds are
        rejected; use `Application.security` for permissions and network rules.
    name : str, optional
        Full resource name; default: "<instance>-<key>". A fixed name collides when several
        instances share a namespace.
    labels : {str: str}, optional
        Labels added to the common labels of the instance, e.g. the label a Prometheus operator
        selects on. Common labels take precedence.
    annotations : {str: str}, optional
        Annotations added to the common annotations, e.g. an Argo CD sync wave.
    """
    apiVersion: str
    kind: str
    name?: str
    labels?: {str: str}
    annotations?: {str: str}

    check:
        regex.match( apiVersion, r"^([a-z0-9]([-a-z0-9.]*[a-z0-9])?/)?v[0-9]+((alpha|beta)[0-9]+)?$" ), \
            "apiVersion '${apiVersion}' is not valid; expected '<group>/<version>' (e.g. 'monitoring.coreos.com/v1') or 'v1'"
        regex.match( kind, r"^[A-Z][A-Za-z0-9]*$" ), "kind '${kind}' is not valid; expected a name such as 'PrometheusRule'"
        kind not in _RESERVED_KINDS, \
            "kind '${kind}' cannot be added as custom resource; use Application.security for RBAC and network rules"
        not name or (len( name ) <= 253 and regex.match( name, _DNS1123_SUBDOMAIN )), \
            "name '${name}' is not a valid Kubernetes name (lowercase letters, digits, '-' and '.')"

schema CustomResourceExpert(CustomResource):
    """A custom resource in plain form (expert feature): `spec` and other fields as raw values,
    without validation unless the platform has a handler for the kind. Prefer the schema of the
    handler, e.g. `crs.ServiceMonitor`.

    Attributes
    ----------
    spec : {str:}, optional
        The resource's `spec`; the handler of the kind, if any, validates it.
    advancedDict : {str:}, optional
        Other top-level fields, for resources without `spec` or with additional ones (e.g. `data`).
        Must not contain `apiVersion`, `kind`, `metadata` or `spec`. Ignored by handlers.
    """
    spec?: {str: any}
    advancedDict?: {str: any}

    check:
        not advancedDict or not any k in ["apiVersion", "kind", "metadata", "spec"] { k in advancedDict }, \
            "advancedDict must not set apiVersion, kind, metadata or spec; use the attributes of CustomResourceExpert"

schema CustomResourceHandlerSpecs:
    """A custom resource handler the package was developed with (`Metadata.customResourceHandlers`).
    Information for instance owners and platform operators only: the engine does not check it, so
    that local registries and forks of a handler work.

    Attributes
    ----------
    version : str, required
        Version of the handler, e.g. "0.1.0".
    url : str, optional
        Where to get the handler, e.g. its repository.
    """
    version: str
    url?: str

schema CustomResourceHandler:
    """A handler the platform installs for kinds of custom resources: it provides schemas for
    them (extending `CustomResource`), validates and renders the resources, like a small engine for these kinds.

    `handler` returns the handler's functions by name (engine handler API, version 1):

    getAPI() -> int (required)
        Handler API version the handler is built against; the engine rejects versions it does
        not support.
    kinds() -> [str] (required)
        Kinds the handler renders, as "<apiVersion>/<kind>", e.g. "monitoring.coreos.com/v1/ServiceMonitor".
    render(instance, app, key, resource, settings) -> [{str:}] (required)
        Resources for the custom resource `resource` with key `key` of application `app`
        (`engine.InstanceData`, `Application`, `str`, the handler's schema or `CustomResourceExpert`,
        `{str:}`). The engine
        sets the namespace, adds the common labels and annotations and names resources without a
        name "<instance>-<key>".
    checkSettings(settings) -> bool (optional)
        Validates `settings`; called on every render, also if no application uses the kinds.

    Attributes
    ----------
    handler : () -> {str:}, required
        Returns the functions of the handler.
    kinds : [str], optional
        Kinds to use the handler for; default: all kinds of the handler (`kinds()`). Must be
        kinds the handler supports.
    settings : {str:}, optional
        Settings of the handler, passed to `render` and `checkSettings`.
    """
    handler: () -> {str:}
    kinds?: [str]
    settings?: {str: any}

schema GatewayAuthentication(CustomResource):
    """Login at the gateway in front of an application (`AuthenticationSettings.upfront` with
    `InstanceConfig.requireLogin`). The engine creates it, keyed by the service's name; the
    platform's handler for the kind renders what its gateway or identity-aware proxy needs.
    Packages do not write it.

    Attributes
    ----------
    routes : [str], required
        Names of the instance's HTTPRoutes to protect.
    hosts : [str], required
        Their host names.
    issuer : str, required
        OpenID Connect issuer of the application.
    applicationId : str, required
        The application's id at the identity provider.
    scopes : [str], required
        Scopes to request, without "openid".
    endpoints : OIDCEndpoints, optional
        The provider's endpoints for this application (`{applicationId}` filled in), if the
        platform names them (`PlatformSettings.authentication.endpoints`).
    clientId : str, required
        Client id at the provider.
    clientSecret : str, required
        Name of the client secret in the instance's secret store (the value is never rendered);
        handlers get it into a Secret with `engine.externalSecret`.
    """
    apiVersion = "kplan.io/v1alpha1"
    kind = "GatewayAuthentication"
    routes: [str]
    hosts: [str]
    issuer: str
    applicationId: str
    scopes: [str]
    endpoints?: OIDCEndpoints
    clientId: str
    clientSecret: str

type ManagedServiceTypes = AuthenticationSettings | Database | EMailSettings | LDAPSettings | Memcached | NetTool | Redis

# ------------

type DatabaseValueTypes = "username" | "password" | "server" | "server:port" | "port" | "database" | "url" | "type"

schema Database(ManagedComponentSelection):
    """A database provided by the platform. Credentials are fetched from the default secret store.

    Attributes
    ----------
    type : "mariadb" | "postgresql" | "mongodb" | "couchdb", optional
        Database type; the platform must offer it in `PlatformSettings.databases`.
    database : str, optional
        Database name; default: instance name with '-' replaced by '_'.
    credentials : SecretCredRef, optional
        Secret holding the credentials; default instance name; default keys "dbUser" and "dbPassword".
    urlKey : str, optional
        Key of the connection URL in the credentials Secret; default "dbURL".
    extensions : [str], optional
        Extensions the database server must provide, by the names the database uses, e.g.
        "vector" or "postgis" for PostgreSQL. The engine picks a server of the platform that
        provides all of them.
    env : {str: "username" | "password" | "server" | "server:port" | "port" | "database" | "url" | "type"}, optional
        Environment variables to set, mapping variable name to the value to pass. Available codes
        depend on engine.
    component : [str], optional
        Components that receive the variables; default: all.
    """
    type?: "mariadb" | "postgresql" | "mongodb" | "couchdb" = "mariadb"
    database?: str
    credentials?: SecretCredRef = {}
    urlKey?: str
    extensions?: [str]
    env?: {str: DatabaseValueTypes} = {}

# ------------

schema MailServer:
    """SMTP server of the platform.

    Attributes
    ----------
    server : str, required
        Host name.
    port : int, optional
        Port.
    tls : TLS, optional
        TLS settings.
    credentials : SecretCredRef, optional
        Credentials Secret; default keys "smtpUser" and "smtpPassword".
    """
    server: str
    port: int = 25
    tls: TLS = {}
    credentials?: SecretCredRef

type MailServerValueTypes = "server" | "host" | "port" | "username" | "password" | "sender" | "sender_email" | "sender_name" | "sender_domain" | "sender_username"

schema EMailSettings(ManagedComponentSelection):
    """Outgoing mail through the platform's SMTP server.

    Attributes
    ----------
    sender : str, optional
        Sender in the form "Name <user@domain>"; the sender_* values are derived from it.
    env : {str: "server" | "host" | "port" | "username" | "password" | "sender" | "sender_email" | "sender_name" | "sender_domain" | "sender_username"}, optional
        Environment variables to set. "username"/"password" are only set if the platform mail
        server defines credentials. Available codes depend on engine.
    component : [str], optional
        Components that receive the variables; default: all.
    """
    sender?: str
    env?: {str: MailServerValueTypes} = {}

# ------------

schema LDAPServer:
    """LDAP server of the platform.

    Attributes
    ----------
    server : str, required
        Host name.
    port : int, optional
        Port.
    tls : TLS, optional
        TLS settings; `enable` switches URLs to ldaps://.
    credentials : SecretCredRef, optional
        Default bind credentials; default keys "ldapUser" and "ldapPassword".
    """
    server: str
    port: int = 389
    tls: TLS = {}
    credentials?: SecretCredRef

type LDAPValueTypes = "host" | "port" | "url" | "username" | "password" | "tls"

schema LDAPSettings(ManagedComponentSelection):
    """Access to the platform's LDAP directory.

    Attributes
    ----------
    credentials : SecretCredRef, optional
        Bind credentials; default: the platform's LDAP credentials.
    baseDN : str, required
        Search base (not passed to the application by the reference engine).
    templateBindUser : str, optional
        User DN template for bind checks (not used by the reference engine).
    templateBindPassword : str, optional
        Password template for bind checks (not used by the reference engine).
    env : {str: "host" | "port" | "url" | "username" | "password" | "tls"}, optional
        Environment variables to set.
    component : [str], optional
        Components that receive the variables; default: all.
    """
    credentials?: SecretCredRef
    baseDN: str
    templateBindUser?: str
    templateBindPassword?: str
    env?: {str: LDAPValueTypes} = {}

# ------------

type RedisValueTypes = "server" | "port" | "url" | "username" | "password"

schema Redis(ManagedComponentSelection):
    """A Redis instance deployed with the application (image from the platform settings).

    Attributes
    ----------
    compatibility : RedisVersion, optional
        Required Redis version range (not used by the reference engine).
    layout : "single" | "sentinel" | "cluster", optional
        Topology; supported layouts depend on engine.
    stateful : bool, optional
        Persist data; support depends on engine.
    secure : bool, optional
        Encrypt communication; support depends on engine
    credentials : SecretCredRef, optional
        Credentials Secret; default keys "redisUser" and "redisPassword".
    env : {str: "server" | "port" | "url" | "username" | "password"}, optional
        Environment variables to set. Available codes depend on engine; an engine that deploys
        Redis without authentication leaves out "username" and "password".
    component : [str], optional
        Components that receive the variables; default: all.
    """
    compatibility?: RedisVersion
    layout: "single" | "sentinel" | "cluster" = "single"
    stateful: bool = False
    secure: bool = False
    credentials?: SecretCredRef
    env?: {str: RedisValueTypes} = {}

schema RedisVersion:
    """Accepted Redis versions.

    Attributes
    ----------
    minGeneration : int, optional
        Lowest major version.
    minVersion : str, optional
        Lowest version.
    maxGeneration : int, optional
        Highest major version.
    maxVersion : str, optional
        Highest version.
    """
    minGeneration: int = 7
    minVersion?: str = "7.0"
    maxGeneration: int = 8
    maxVersion?: str = ""

# ------------

type MemcachedValueTypes = "server" | "port" | "memory" | "connections"

schema Memcached(ManagedComponentSelection):
    """A Memcached instance deployed with the application (image from the platform settings).

    Attributes
    ----------
    connections : int, optional
        Maximum client connections.
    memory : int, optional
        Maximum memory in MB; also selects the sizing (<= 96: small, <= 480: medium, else large).
    env : {str: "server" | "port" | "memory" | "connections"}, optional
        Environment variables to set.  Available codes depend on engine.
    component : [str], optional
        Components that receive the variables; default: all.
    """
    connections?: int = 128
    memory?: int = 64
    env?: {str: MemcachedValueTypes} = {}

# ------------

schema NetTool(ManagedComponentSelection):
    """A network debugging container (image from the platform settings).

    Attributes
    ----------
    env : {str: str}, optional
        Usage depends on engine.
    component : [str], optional
        Add the tool as sidecar to these components; if unset, deploy it as a separate worker.
    """
    env?: {str: str} = {}

# ------------

type AuthValueTypes = "issuer" | "scopes" | "scopes_space" | "clientId" | "clientSecret"

schema AuthenticationSettings(ManagedComponentSelection):
    """OpenID Connect login through the platform's identity provider: by the application itself
    (`env` passes it issuer and client), or, with `upfront`, by the gateway in front of it.

    Attributes
    ----------
    upfront : bool, optional
        The application has no login of its own: users log in at the gateway before their
        requests reach it, if the instance sets `InstanceConfig.requireLogin`; otherwise the
        application is public. The engine passes issuer, client and routes to the platform's
        handler for `GatewayAuthentication`. `env` is not used.
    issuer : str, optional
        Full issuer URL; mutually exclusive with `applicationId`.
    applicationId : str, optional
        The application's id at the provider (client, realm or slug), for `{applicationId}` in the
        platform's `issuer` (or appended to its `issuerBase`); default: instance name.
    clientId : str, optional
        Client id at the provider, for an upfront authentication (the gateway needs it when the
        instance is rendered); default: the application id. Applications that log users in
        themselves get it from the secret store (`env` code "clientId").
    oidcClient : SecretCredRef, optional
        Secret with the client credentials; default keys "clientId" and "clientSecret".
    scopes : [str], optional
        Scopes to request; default: the platform's scopes. Do not include "openid".
    env : {str: "issuer" | "scopes" | "scopes_space" | "clientId" | "clientSecret"}, optional
        Environment variables to set: "scopes" separated by ",", "scopes_space" by " " (as in
        OAuth). Available codes depend on engine.
    component : [str], optional
        Components that receive the variables; default: all.
    """
    upfront?: bool = False
    issuer?: str
    applicationId?: str = ""
    clientId?: str
    oidcClient: SecretCredRef = {}
    scopes?: [str]
    env?: {str: AuthValueTypes} = {}

    check:
        not (issuer and applicationId), "only one of issuer or applicationId may be specified"
        oidcClient, "secret for clientID & clientSecret must be specified"
        not scopes or "openid" not in scopes, "scope 'openid' is automatically added to request, do not specify it here"
        not (upfront and env), "an upfront authentication has no env: the application does not log users in itself"

# ------------

schema TLS:
    """TLS settings of a platform service.

    Attributes
    ----------
    enable : bool, optional
        Use TLS from the start (e.g. ldaps://).
    start : bool, optional
        Use STARTTLS.
    checkCert : bool, optional
        Verify the server certificate.
    """
    enable?: bool = False
    start?: bool = False
    checkCert?: bool = False

schema ManagedComponentSelection:
    """Selection of the components a service applies to.

    Attributes
    ----------
    component : [str], optional
        Components that receive the service's environment variables; default: all.
    """
    component?: [str]


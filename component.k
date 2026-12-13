import regex

# Sizes and speeds are mapped to resources by the platform settings (sizingRAM / sizingCPU).
type SizingSizeTypes = "tiny" | "small" | "medium" | "large" | "xlarge" | "advanced"
type SizingSpeedTypes = "economic" | "normal" | "fast" | "power" | "advanced"

# ------------

type ComponentTypes = ComponentService | ComponentWorker | ComponentTask | ComponentDaemon

schema ComponentService(ComponentBase):
    """A long-running workload that serves network traffic.

    Rendered as a Deployment (or StatefulSet if `stateful`), plus Services and possibly other
    resources, depending on the engine.

    Attributes
    ----------
    stateful : bool, optional
        Render as StatefulSet instead of Deployment.
    units : {str: InitUnit | ExecutableUnit | ServiceUnit}, required
        Containers of the pod by name; at least one ServiceUnit with ports is required.
    criticality : "low" | "normal" | "high" | "critical", optional
        Availability class: high = 2 replicas, critical = 3 replicas, both with pod anti-affinity.
    rolling : bool, optional
        Use rolling updates; default True; False switches to the Recreate strategy.
    uid : int, optional
        User id the containers run as; default 1000; 0 runs as root (level "baseline").
    gid : int, optional
        Primary group id the containers run as; default 1000.
    advancedDict : {str:}, optional
        Raw fields merged into the pod spec.
    """
    stateful: bool = False
    units: {str: UnitTypes}

    check:
        any _, unit in units { typeof( unit ) == "ServiceUnit" and unit.ports }, \
            "ComponentService must have at least one ServiceUnit with ports"
        not _invalidLabels( [n for n, _ in units] ), \
            "unit name '${', '.join( _invalidLabels( [n for n, _ in units] ) )}' is not a valid Kubernetes name: use lowercase letters, digits and '-', starting and ending with a letter or digit (max. 63 characters)"

schema ComponentWorker(ComponentBase):
    """A long-running workload without network endpoints (queue consumers, background jobs).

    Attributes
    ----------
    stateful : bool, optional
        Render as StatefulSet instead of Deployment.
    units : {str: ExecutableUnit | InitUnit}, required
        Containers of the pod by name.
    criticality : "low" | "normal" | "high" | "critical", optional
        Availability class, see ComponentService.
    rolling : bool, optional
        Use rolling updates; default True; False switches to the Recreate strategy.
    uid : int, optional
        User id the containers run as; default 1000; 0 runs as root (level "baseline").
    gid : int, optional
        Primary group id the containers run as; default 1000.
    advancedDict : {str:}, optional
        Raw fields merged into the pod spec.
    """
    stateful: bool = False
    units: {str: ExecutableUnit | InitUnit}

    check:
        not _invalidLabels( [n for n, _ in units] ), \
            "unit name '${', '.join( _invalidLabels( [n for n, _ in units] ) )}' is not a valid Kubernetes name: use lowercase letters, digits and '-', starting and ending with a letter or digit (max. 63 characters)"

schema ComponentTask(ComponentBase):
    """A run-to-completion workload: a Job, or a CronJob if `schedule` is set.

    Attributes
    ----------
    schedule : str, optional
        Cron expression with five fields (e.g. "0 3 * * *") or a macro such as "@daily".
    runOnDeploy : bool, optional
        Run the Job on every deployment of the instance, e.g. database migrations; default False.
        The engine makes it a hook of the GitOps tool (Argo CD: a Sync hook, deleted before it is
        created again), so that a new image or configuration runs it again instead of failing on
        the Job's immutable pod template. The deployment waits for it: it ends after `timeout`
        (default 600 seconds) or 3 failed attempts. Not with `schedule`.
    timeout : int, optional
        Seconds a run may take, from its start (pulling the image and waiting for secrets
        included); then it fails. Default for `runOnDeploy`: 600; else no limit.
    units : {str: ExecutableUnit}, required
        Containers of the pod by name.
    criticality : "low" | "normal" | "high" | "critical", optional
        Not meaningful for tasks.
    rolling : bool, optional
        Not meaningful for tasks.
    uid : int, optional
        User id the containers run as; default 1000; 0 runs as root (level "baseline").
    gid : int, optional
        Primary group id the containers run as; default 1000.
    advancedDict : {str:}, optional
        Raw fields merged into the pod spec.
    """
    schedule?: str
    runOnDeploy?: bool = False
    timeout?: int
    units: {str: ExecutableUnit}

    check:
        not ( runOnDeploy and schedule ), \
            "runOnDeploy runs a Job on each deployment; a CronJob (schedule '${schedule}') runs on its schedule: use one of them"
        timeout != 0 and ( not timeout or timeout > 0 ), "timeout ${timeout} must be a positive number of seconds"
        not schedule or regex.match( schedule, _CRON ), \
            "schedule '${schedule}' is not a valid cron expression: use five fields (minute hour day-of-month month day-of-week, e.g. '0 3 * * *') or a macro like '@daily'"
        not _invalidLabels( [n for n, _ in units] ), \
            "unit name '${', '.join( _invalidLabels( [n for n, _ in units] ) )}' is not a valid Kubernetes name: use lowercase letters, digits and '-', starting and ending with a letter or digit (max. 63 characters)"

schema ComponentDaemon(ComponentIdentities):
    """A workload running one pod per node (DaemonSet).

    Attributes
    ----------
    units : {str: InitUnit | ExecutableUnit | ServiceUnit}, required
        Containers of the pod by name.
    uid : int, optional
        User id the containers run as; default 1000; 0 runs as root (level "baseline").
    gid : int, optional
        Primary group id the containers run as; default 1000.
    advancedDict : {str:}, optional
        Raw fields merged into the pod spec.
    """
    units: {str: UnitTypes}

    check:
        not _invalidLabels( [n for n, _ in units] ), \
            "unit name '${', '.join( _invalidLabels( [n for n, _ in units] ) )}' is not a valid Kubernetes name: use lowercase letters, digits and '-', starting and ending with a letter or digit (max. 63 characters)"

schema ComponentBase(ComponentIdentities):
    """Settings shared by service, worker and task components.

    Attributes
    ----------
    criticality : "low" | "normal" | "high" | "critical", optional
        Availability class: high = 2 replicas, critical = 3 replicas, both with pod anti-affinity.
    rolling : bool, optional
        Use rolling updates; False switches to the Recreate strategy.
    uid : int, optional
        User id the containers run as; default 1000; 0 runs as root (level "baseline").
    gid : int, optional
        Primary group id the containers run as; default 1000.
    advancedDict : {str:}, optional
        Raw fields merged into the pod spec.
    """
    criticality: CriticalityTypes = "normal"
    rolling: bool = True
    _isManaged: bool = False

schema ComponentIdentities(Advanced):
    """User and group the containers of a component run as.

    The default meets the "restricted" Pod Security Standard: the containers run as a non-root
    user without privilege escalation and capabilities. Set `uid`/`gid` to the numeric user of
    the image if it differs (e.g. images with a non-numeric USER such as "memcache"). Only images
    that must start as root set `uid = 0`, which requires level "baseline". The group owning
    mounted volumes (fsGroup) is set per instance (`InstanceConfig.fsGroup`).

    Attributes
    ----------
    uid : int, optional
        User id the containers run as; default 1000; 0 runs as root (level "baseline").
    gid : int, optional
        Primary group id the containers run as; default 1000.
    """
    uid: int = 1000
    gid: int = 1000

    check:
        uid >= 0 and gid >= 0, "uid and gid must not be negative"

# ------------

type UnitTypes = InitUnit | ExecutableUnit | ServiceUnit

schema BaseUnit(Advanced):
    """Settings shared by all units (containers).

    Attributes
    ----------
    image : Image, required
        Container image.
    command : [str], optional
        Overrides the image entrypoint.
    args : [str], optional
        Arguments passed to the entrypoint.
    env : {str: ValueReference}, optional
        Environment variables by name.
    storage : {str: Storage}, optional
        Volume mounts; each key must be the name of an item in `Application.data`, a `volume` of
        one, or mount a `subpath`.
    readOnlyRootFilesystem : bool, optional
        Mount the container's root file system read-only; writable paths then need volumes, e.g.
        a `VolumeEmpty` for "/tmp".
    advancedDict : {str:}, optional
        Raw fields merged into the container.
    """
    image: Image
    command?: [str]
    args?: [str]
    env?: {str: ValueReference} = {}
    storage?: {str: Storage} = {}
    readOnlyRootFilesystem?: bool
    _isServiceUnit: bool = False

schema InitUnit(BaseUnit):
    """A container that runs to completion before the other containers start (init container).

    Attributes
    ----------
    image : Image, required
        Container image.
    command : [str], optional
        Overrides the image entrypoint.
    args : [str], optional
        Arguments passed to the entrypoint.
    env : {str: ValueReference}, optional
        Environment variables by name.
    storage : {str: Storage}, optional
        Volume mounts; keys are names of items in `Application.data`.
    readOnlyRootFilesystem : bool, optional
        Mount the container's root file system read-only; writable paths then need volumes, e.g.
        a `VolumeEmpty` for "/tmp".
    advancedDict : {str:}, optional
        Raw fields merged into the container.
    """

schema ExecutableUnit(BaseUnit):
    """A long-running container without ports.

    Attributes
    ----------
    sizing : Sizing, optional
        CPU and memory class, mapped to requests/limits by the platform.
    resources : Sizing, optional
        Deprecated alias of `sizing`; ignored if `sizing` is set.
    health : Health, optional
        Probes. Without ports only `command` probes are possible.
    """
    sizing?: Sizing
    resources?: Sizing
    health?: Health

    check:
        # 1. If this instance is NOT a 'ServiceUnit' schema, 'http' and 'socket' must be None across all probes
        all p in [health?.startup, health?.liveness, health?.readiness] {
            (p.http is None and p.socket is None) if p and not _isServiceUnit
        }, "The 'http' or 'socket' options require a port and can only be used with a 'ServiceUnit'"

schema ServiceUnit(ExecutableUnit):
    """A long-running container that listens on one or more ports.

    Attributes
    ----------
    ports : {str: Port}, required
        Ports by name. Names are IANA service names: at most 15 characters, lowercase letters,
        digits and '-'. Probes refer to ports by these names.
    """
    ports: {str: Port}
    _isServiceUnit = True

    check:
        all n, _ in ports { _isPortName( n ) }, \
            "port name '${', '.join( [n for n, _ in ports if not _isPortName( n )] )}' is not valid: port names must have at most 15 characters, consist of lowercase letters, digits and '-', and contain at least one letter"
        health.startup.socket in ports if health and health.startup and health.startup.socket, \
            "Startup socket probe references undefined port '${health.startup.socket}'; defined ports: ${', '.join( [n for n, _ in ports] )}"
        health.startup.http.port in ports if health and health.startup and health.startup.http and typeof(health.startup.http) == "HealthProbeHTTP", \
            "Startup http probe references undefined port '${health.startup.http.port}'; defined ports: ${', '.join( [n for n, _ in ports] )}"
        len( ports ) == 1 if health and health.startup and health.startup.http and typeof(health.startup.http) == "str", \
            "Startup http probe does not define which port to use: the unit has several ports, so use { path = \"...\", port = \"<port name>\" }"
        health.readiness.socket in ports if health and health.readiness and health.readiness.socket, \
            "Readiness socket probe references undefined port '${health.readiness.socket}'; defined ports: ${', '.join( [n for n, _ in ports] )}"
        health.readiness.http.port in ports if health and health.readiness and health.readiness.http and typeof(health.readiness.http) == "HealthProbeHTTP", \
            "Readiness http probe references undefined port '${health.readiness.http.port}'; defined ports: ${', '.join( [n for n, _ in ports] )}"
        len( ports ) == 1 if health and health.readiness and health.readiness.http and typeof(health.readiness.http) == "str", \
            "Readiness http probe does not define which port to use: the unit has several ports, so use { path = \"...\", port = \"<port name>\" }"
        health.liveness.socket in ports if health and health.liveness and health.liveness.socket, \
            "Liveness socket probe references undefined port '${health.liveness.socket}'; defined ports: ${', '.join( [n for n, _ in ports] )}"
        health.liveness.http.port in ports if health and health.liveness and health.liveness.http and typeof(health.liveness.http) == "HealthProbeHTTP", \
            "Liveness http probe references undefined port '${health.liveness.http.port}'; defined ports: ${', '.join( [n for n, _ in ports] )}"
        len( ports ) == 1 if health and health.liveness and health.liveness.http and typeof(health.liveness.http) == "str", \
            "Liveness http probe does not define which port to use: the unit has several ports, so use { path = \"...\", port = \"<port name>\" }"

# ------------

schema Image:
    """Container image.

    Attributes
    ----------
    repository : str, required
        Image repository, e.g. "registry.example.com/team/app".
    tag : str, required
        Image tag; also emitted as label "app.kubernetes.io/version" (of the first unit).
    secret : str, optional
        Name of an existing image pull secret.
    """
    repository: str
    tag: str
    secret?: str

schema ImageSpecs(Image):
    """An image the package deploys (`Metadata.images`), with the release notes of its version.

    Attributes
    ----------
    releaseNotes : str, optional
        URL of the release notes of the application, for the version of the image. `{version}`
        stands for the version in the tag (its number, without a prefix of letters such as "v" and
        a suffix after '-', '_' or '+': "v2.0.22-alpine" is 2.0.22), `{tag}` for the tag as it is;
        `kplan describe` fills them in. E.g.
        "https://github.com/eclipse-mosquitto/mosquitto/releases/tag/v{version}".
    """
    releaseNotes?: str

    check:
        not releaseNotes or regex.match( releaseNotes, r"^https?://[^\s<>'\"]+$" ), \
            "releaseNotes '${releaseNotes}' of image ${repository} is not a URL: use http:// or https://, without spaces, quotes or angle brackets"
        not releaseNotes or not regex.match( releaseNotes.replace( "{version}", "" ).replace( "{tag}", "" ), r".*[{}]" ), \
            "releaseNotes '${releaseNotes}' of image ${repository}: the placeholders are {version} and {tag}"

schema ValueReference:
    """Value of an environment variable. Precedence: value, resolve, ref.

    Attributes
    ----------
    value : str, optional
        Literal value.
    resolve : ValueResolver, optional
        Instance-specific value computed by the engine (URL, namespace, ...).
    ref : str, optional
        Name of a Configuration or Secret item in `Application.data`; read via configMapKeyRef or
        secretKeyRef.
    """
    value?: str
    resolve?: ValueResolver
    ref?: str

schema ValueResolver:
    """Instance-specific value computed at render time.

    Supported codes depend on the engine; see the engine reference for the list and their output.

    Attributes
    ----------
    code : str, required
        What to resolve, e.g. "url", "fqdn", "namespace", "port", "component-url" (the URL of
        another component of the package). Check engine for available codes.
    param : str, optional
        Qualifies the code, e.g. the host name suffix for "fqdn" or the port name for "port".
    format : str, optional
        Format string applied to the result, e.g. "http://{}"; may use a second "{}" for `value`.
    value : ValueResolver, optional
        Second value, used if `format` contains two placeholders.
    """
    code: str
    param?: str
    format?: str
    value?: ValueResolver

# ------------

schema Sizing(Advanced):
    """CPU and memory class of a unit; the platform maps classes to requests and limits.

    `InstanceConfig.sizing` may override single attributes per instance.

    Attributes
    ----------
    memory : "tiny" | "small" | "medium" | "large" | "xlarge" | "advanced", optional
        Memory class; default "small". "advanced" takes memory from `advancedDict`.
    size : "tiny" | "small" | "medium" | "large" | "xlarge" | "advanced", optional
        Deprecated alias of `memory`; ignored if `memory` is set.
    speed : "economic" | "normal" | "fast" | "power" | "advanced", optional
        CPU class; default "economic". "advanced" takes CPU from `advancedDict`.
    advancedDict : {str:}, optional
        With "advanced": { requests = { cpu, memory }, limits = { cpu, memory } }.
    """
    memory?: SizingSizeTypes
    size?: SizingSizeTypes
    speed?: SizingSpeedTypes

# ------------

type HealthProbeTypes = HealthProbe | HealthProbeStartup

type ProbeTimingTypes = "fast" | "normal" | "relaxed" | "slow"

schema Health:
    """Probes of a unit. Timing (interval, timeout, thresholds) comes from the platform settings,
    in the profile the instance chooses (`InstanceConfig.probeTiming`).

    Attributes
    ----------
    startup : HealthProbeStartup, optional
        Startup probe; checked every second for `budget` seconds.
    readiness : HealthProbe, optional
        Readiness probe.
    liveness : HealthProbe, optional
        Liveness probe.
    """
    startup?: HealthProbeStartup = None
    readiness?: HealthProbe = None
    liveness?: HealthProbe = None

schema HealthProbe:
    """A probe; exactly one of `http`, `command` or `socket` must be set.

    Attributes
    ----------
    http : str | HealthProbeHTTP, optional
        HTTP GET. A string is the path on the unit's only port.
    command : [str], optional
        Command executed in the container.
    socket : str, optional
        Name of a port that must accept TCP connections.
    """
    http?: str | HealthProbeHTTP = None
    command?: [str] = None
    socket?: str = None

    check:
        (1 if http != None else 0) + (1 if command != None else 0) + (1 if socket != None else 0) == 1, \
            "Exactly one of http, command, or socket must be defined"

schema HealthProbeStartup(HealthProbe):
    """Startup probe with a time budget.

    Attributes
    ----------
    budget : int, optional
        Seconds the application may take to start; default from the platform (`probes.normal.startupFailures`).
    """
    budget?: int
    check:
        (budget if budget else 1) > 0, "budget must be greater than 0"

schema HealthProbeHTTP(Advanced):
    """HTTP probe on a named port.

    Attributes
    ----------
    path : str, required
        Request path.
    port : str, optional
        Name of the port in `ServiceUnit.ports`.
    hostHeader : bool, optional
        Send the instance's public host name as Host header.
    """
    path: str
    port?: str = "http"
    hostHeader: bool = False

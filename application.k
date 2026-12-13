import regex

type StageTypes = "dev" | "eval" | "integration" | "prod"

type DevelopmentStatusTypes = "alpha" | "beta" | "release-candidate" | "released"

type CriticalityTypes = "low" | "normal" | "high" | "critical"

schema Application(Advanced):
    """An application package: everything needed to run one application, independent of the platform.

    An engine turns an Application plus platform settings into Kubernetes manifests. Every map key
    (component, unit, data, service and security names) becomes part of generated resource names.

    Attributes
    ----------
    metadata : Metadata, required
        Name, ownership and storage requirements of the application.
    components : {str: ComponentService | ComponentWorker | ComponentTask | ComponentDaemon}, required
        Workloads by name. Names must be valid Kubernetes names (lowercase RFC 1123 labels).
    data : {str: Configuration | Secret | SecretValue | SecretReference | Certificate | Persistence}, optional
        Configuration values, secrets and storage by name. Units refer to these names in `component:env.ref`
        and `component:storage`.
    security : {str: SecurityAccess | SecurityNetwork | SecurityCapabilities}, optional
        Kubernetes API permissions for the application's service account and capabilities of the
        components' containers, by name.
    services : {str: Database | Redis | Memcached | NetTool | LDAPSettings | EMailSettings | AuthenticationSettings}, optional
        Services the application needs from the platform (database, mail, LDAP, OIDC) or that the
        engine deploys alongside it (Redis, Memcached, NetTool).
    customResources : {str: CustomResource}, optional
        Kubernetes resources the engine does not generate, by name; the engine sets their metadata.
        Keys are lowercase DNS labels and name the resources "<instance>-<key>". Use the schemas
        of the platform's handlers (e.g. `crs.ServiceMonitor`) or, as expert feature,
        `CustomResourceExpert`.
    advancedDict : {str:}, optional
        Not used on Application.
    advancedList : [{str:}], optional
        Deprecated: use `customResources`. Additional raw Kubernetes resources appended to the
        output unchanged (escape hatch).

    Examples
    --------
    app = Application {
        metadata = { name = "hello", owner = "team-a" }
        components = {
            hello = ComponentService {
                units = { hello = ServiceUnit { image = { repository = "nginx", tag = "1.27" }, ports = { http = { port = 80 } } } }
            }
        }
    }
    """
    metadata: Metadata
    components: {str: ComponentTypes} = {}
    data?: {str: DataTypes} = {}
    security?: {str: SecurityAccess | SecurityNetwork | SecurityCapabilities} = {}
    services?: {str: ManagedServiceTypes} = {}
    customResources?: {str: CustomResource}

    # References between parts of the application, collected for the checks below.
    _units = [
        {component = cn, unit = un, spec = u}
        for cn, c in components
        for un, u in c.units
    ]
    # Volume names given by Configuration and Secret items (`DataResource.volume`); a storage key may
    # name such a volume to mount all items of it at once.
    _dataVolumes = [
        d.volume for _, d in data or {}
        if typeof( d ) in ["Configuration", "Secret", "SecretValue", "SecretReference"] and d.volume
    ]
    # Keys of custom resources become part of their names.
    _badCustomKeys = _invalidLabels( [n for n, _ in customResources or {}] )
    # Storage requirements bound per instance (InstanceConfig.persistence). Packages may leave
    # metadata.persistence unset and pass the requirements to the engine when rendering; the
    # storage references are then checked by the engine.
    _persistenceKnown = metadata.persistence not in [None, Undefined]
    _persistence = [n for n, _ in metadata.persistence or {}]
    # A storage key must name a data item, a volume of one or a storage requirement, unless it
    # mounts a subpath of another volume (checked below).
    _badStorage = [
        "storage '${sn}' of unit '${x.unit}' (component '${x.component}')"
        for x in _units
        for sn, st in x.spec.storage or {}
        if _persistenceKnown and not st.subpath and sn not in (data or {}) and sn not in _dataVolumes and sn not in _persistence
    ]
    _badSubpath = [
        "storage '${sn}' of unit '${x.unit}' (component '${x.component}') uses subpath volume '${st.subpath.volume}'"
        for x in _units
        for sn, st in x.spec.storage or {}
        if _persistenceKnown and st.subpath and st.subpath.volume not in (data or {}) and st.subpath.volume not in _dataVolumes and st.subpath.volume not in _persistence
    ]
    # A certificate for the host name of direct ports names a dnsSuffix those ports have.
    _directSuffixes = [
        p.dnsSuffix for x in _units if typeof( x.spec ) == "ServiceUnit" \
        for _, p in x.spec.ports or {}
        if p.expose == "direct" and p.dnsSuffix
    ]
    _badCertSuffix = [
        "${dn} (dnsSuffix '${d.dnsSuffix}')" for dn, d in data or {}
        if typeof( d ) == "Certificate" and d.dnsSuffix and d.dnsSuffix not in _directSuffixes
    ]
    _badEnvRef = [
        "env '${en}' of unit '${x.unit}' (component '${x.component}') references data item '${ev.ref}'"
        for x in _units
        for en, ev in x.spec.env or {}
        if ev.ref and not ev.value and not ev.resolve and ev.ref not in (data or {})
    ]
    _badDataComponent = [
        "data '${dn}' lists unknown component '${c}'"
        for dn, d in data or {}
        if typeof( d ) in ["Configuration", "Secret", "SecretValue", "SecretReference", "Certificate"] \
        for c in d.component or []
        if c not in components
    ]
    _badServiceComponent = [
        "service '${sn}' lists unknown component '${c}'"
        for sn, s in services or {}
        for c in s.component or []
        if c not in components
    ]
    _badSecurityComponent = [
        "security '${sn}' lists unknown component '${c}'"
        for sn, s in security or {}
        if typeof( s ) == "SecurityCapabilities" \
        for c in s.component or []
        if c not in components
    ]
    # Each unit name must exist in at least one of the selected components.
    _badSecurityUnit = [
        "security '${sn}' lists unit '${u}', which is not a unit of ${'component ' + ', '.join( s.component ) if s.component else 'any component'}"
        for sn, s in security or {}
        if typeof( s ) == "SecurityCapabilities" \
        for u in s.unit or []
        if not any x in _units { capabilitiesApply( s, x.component, x.unit ) and x.unit == u }
    ]
    # Capabilities beyond "baseline" are only effective for root, see SecurityCapabilities.
    _badPrivileged = [
        "security '${sn}' adds capabilities ${', '.join( [c for c in s.capabilities if c not in BASELINE_CAPABILITIES] )} to component '${cn}'"
        for sn, s in security or {}
        if typeof( s ) == "SecurityCapabilities" and capabilitiesLevel( s.capabilities ) == "privileged" \
        for cn, c in components
        if c.uid != 0 and any un, _ in c.units { capabilitiesApply( s, cn, un ) }
    ]

    check:
        len( components ) > 0 or len( data ) > 0, "application must contain at least one component or data item"
        not _invalidLabels( [n for n, _ in components] ), \
            "component name '${', '.join( _invalidLabels( [n for n, _ in components] ) )}' is not a valid Kubernetes name: use lowercase letters, digits and '-', starting and ending with a letter or digit (max. 63 characters)"
        not _badCustomKeys, \
            "customResources key '${', '.join( _badCustomKeys )}' is not a valid Kubernetes name part: use lowercase letters, digits and '-'"
        not _badStorage, "${'; '.join( _badStorage )} does not reference an item in `data`, a `volume` of one or a `metadata.persistence` entry. Add a data item or storage requirement with this name, fix the key in `storage` or mount a `subpath`."
        not _badSubpath, "${'; '.join( _badSubpath )}, which is not an item in `data`, a `volume` of one or a `metadata.persistence` entry."
        not _badCertSuffix, "certificate ${', '.join( _badCertSuffix )}: no `direct` port has this dnsSuffix, so its host name has no DNS record. Use the dnsSuffix of a direct port."
        not _badEnvRef, "${'; '.join( _badEnvRef )}, which is not defined in `data`. Add the data item or fix `ref`."
        not _badDataComponent, "${'; '.join( _badDataComponent )}. Use names from `components`."
        not _badServiceComponent, "${'; '.join( _badServiceComponent )}. Use names from `components`."
        not _badSecurityComponent, "${'; '.join( _badSecurityComponent )}. Use names from `components`."
        not _badSecurityUnit, "${'; '.join( _badSecurityUnit )}. Use unit names of the selected components."
        not _badPrivileged, "${'; '.join( _badPrivileged )}, which runs as non-root. These capabilities (level 'privileged') require uid = 0."

schema Metadata:
    """Identity and requirements of an application.

    Attributes
    ----------
    name : str, required
        Application name; the default instance name and the prefix of all resource names. Lowercase
        RFC 1035 label (starts with a letter), at most 63 characters.
    suffix : str, optional
        Appended to `name` as "<name>-<suffix>" to form the instance name, handy when deploying
        the same application multiple times, e.g. for different teams.
    owner : str, required
        Team or person responsible for the package.
    contact : str, optional
        How to reach the owner of the package, e.g. an e-mail address or a chat channel; shown to
        instance owners (`kplan describe`).
    images : {str: ImageSpecs}, optional
        The images the package deploys, by name, with the release notes of their versions. The
        units take them from here (`image = metadata.images.<name>`), so that each image and its
        tag are in one place, where Renovate updates the tag. Shown to instance owners
        (`kplan describe`, the comment of the lock workflow on package updates).
    category : str, optional
        Deprecated, not used: the category of a package is in its kplan.yaml, where it names the
        repository path the package is published under. To be removed in a future version.
    intendedStage : "dev" | "eval" | "integration" | "prod", optional
        Highest stage the package is meant for; emitted as label "<vendorLabel>/intended_stage".
    persistence : {str: PersistenceSpecs}, optional
        Storage requirements by name; the instance binds a volume to each (`InstanceConfig.persistence`).
    customResourceHandlers : {str: CustomResourceHandlerSpecs}, optional
        Custom resource handlers the package was developed with, by name; tells instance owners
        what to ask their platform operator for. Not checked by the engine.
    description : str, optional
        Free-form, human readable description (for later use by a catalogue).
    developmentStatus : "alpha" | "beta" | "release-candidate" | "released", optional
        Maturity of the package (for later use by a catalogue).
    tags : {str: str}, optional
        Free-form tags (for later use by a catalogue).
    config : any, optional
        Instance configuration; set by `render` and emitted as annotation "kplan.io/config" on workloads.
    """
    name: str
    suffix?: str
    owner: str
    contact?: str
    images?: {str: ImageSpecs}
    category?: str
    intendedStage: StageTypes = "dev"
    persistence?: {str: PersistenceSpecs}
    customResourceHandlers?: {str: CustomResourceHandlerSpecs}
    description?: str
    developmentStatus?: DevelopmentStatusTypes
    tags?: {str: str}
    config?: any

    check:
        len( name ) <= 63 and regex.match( name, _DNS1035_LABEL ), \
            "metadata.name '${name}' is not a valid Kubernetes name: use lowercase letters, digits and '-', starting with a letter and ending with a letter or digit (max. 63 characters)"
        not suffix or _isLabel( suffix ), "metadata.suffix '${suffix}' is not a valid Kubernetes name part"

schema InstanceData:
    """Resolved identity of one application instance (computed by the engine).

    Attributes
    ----------
    name : str, required
        Instance name.
    namespace : str, required
        Target namespace.
    stage : "dev" | "eval" | "integration" | "prod", required
        Stage of the instance.
    labels_selectors : {str: str}, required
        Labels used in selectors.
    labels_common : {str: str}, required
        Labels added to every resource.
    annotations_common : {str: str}, required
        Annotations added to every resource.
    platform : PlatformSettings, required
        Platform settings in effect.
    """
    name: str
    namespace: str
    stage: StageTypes
    labels_selectors: {str: str}
    labels_common: {str: str}
    annotations_common: {str: str}
    platform: PlatformSettings

schema Advanced:
    """Escape hatch for Kubernetes settings the abstraction does not cover.

    Content is merged into the generated Kubernetes object without validation, so prefer the
    regular attributes whenever they exist. Where the dictionary is merged depends on the schema
    using it (see the engine reference).

    Attributes
    ----------
    advancedDict : {str:}, optional
        Raw fields merged into the generated object (for example for specific resource sizing).
    advancedList : [{str:}], optional
        Raw list content (for example additional resources or RBAC rules).
    """
    advancedDict?: {str: any}
    advancedList?: [{str: any}]


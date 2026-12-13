schema InstanceConfig:
    """Base schema for the per-instance settings a package accepts (layer 1).

    Packages extend it with their own attributes, e.g. `schema MyConfig(schema.InstanceConfig)`.

    Attributes
    ----------
    metadata : Metadata, required
        Name, ownership and storage requirements of the instance.
    persistence : {str: VolumeRequest | VolumeExisting | VolumeRemote | VolumeEmpty | VolumeSubpath | VolumeAdvanced | VolumeSet}, optional
        Volume per storage requirement of the package (`Metadata.persistence`), by name; a
        `VolumeSet` for requirements with `multiple`. Every requirement that is not `optional`
        must be bound in InstanceConfig.
    volumeGid : int, optional
        Group id owning mounted volumes (pod `fsGroup`), if it must differ from the components'
        `gid` (the default for non-root components), e.g. for storage with a fixed group.
    criticality : {str: "low" | "normal" | "high" | "critical"}, optional
        Availability class per component, overriding `ComponentBase.criticality` (services and
        workers only).
    sizing : {str: {str: Sizing}}, optional
        Sizing per component and unit, e.g. { web = { web = { memory = "large" } } }; attributes
        set here override those of `ExecutableUnit.sizing`.
    probeTiming : "fast" | "normal" | "relaxed" | "slow", optional
        Timing profile of all readiness and liveness probes of the instance; the platform sets
        the numbers (`PlatformSettings.probes`). "fast" detects failures early, "relaxed" and
        "slow" probe rarely, e.g. for applications that log every probe. Default "normal".
    requireLogin : bool, optional
        Users must log in at the gateway, through the platform's identity provider, before they
        reach the application. Needs a package with an upfront `AuthenticationSettings` and a
        platform with a handler for `GatewayAuthentication`. Without it, such applications are
        public.

    Examples
    --------
    schema MyConfig(schema.InstanceConfig):
        logLevel?: str

    config = MyConfig {
        owner = "team-a"
        logLevel = "debug"
        persistence = { files = VolumeRequest { size = "20Gi" } }
        sizing = { web = { web = { memory = "large" } } }
    }
    """
    metadata: InstanceMetadata = {}
    persistence?: {str: PersistenceTypes}
    volumeGid?: int
    criticality?: {str: CriticalityTypes}
    sizing?: {str: {str: Sizing}}
    probeTiming?: ProbeTimingTypes
    requireLogin?: bool

    check:
        volumeGid in [None, Undefined] or volumeGid >= 0, "volumeGid must not be negative"


schema InstanceMetadata:
    """Identity of an instance.

    Packages extend it with their own attributes, e.g. `schema MyConfig(schema.InstanceConfig)`.

    Attributes
    ----------
    owner : str, optional
        Team or person responsible for the instance; usage depends on engine
        (e.g. label "kplan.io/instance-owner").
    contact : str, optional
        Contact of the owner; usage depends on engine
        (e.g. label "kplan.io/instance-contact").
    stage : "dev" | "eval" | "integration" | "prod", optional
        Not used by the reference engine; the stage comes from the platform settings or the
        `instanceStage` option.

    Examples
    --------
    schema MyConfig(schema.InstanceConfig):
        logLevel?: str

    config = MyConfig {
        metadata = {
            owner = "team-a"
        }
        logLevel = "debug"
    }
    """
    owner?: str
    contact?: str
    stage?: StageTypes


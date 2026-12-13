import regex

type SecretTypes = Secret | SecretValue | SecretReference

type DataTypes = Configuration | Secret | SecretValue | SecretReference | Certificate | Persistence #\
                 # VolumeRequest | VolumeExisting | VolumeRemote | VolumeEmpty | VolumeConfigmap | VolumeSecret | VolumeAdvanced

schema Configuration(DataResource):
    """A configuration value, stored in a ConfigMap.

    Exposed as an environment variable (`env`) or mounted as a file via `BaseUnit.storage`.

    Attributes
    ----------
    value : str, required
        The configuration value (file content when mounted).
    """
    value: str

schema SecretValue(DataResource):
    """A secret value stored in a Kubernetes Secret generated from the package.

    The value ends up in Git; prefer `Secret` (fetched from a secret store) for real credentials.

    Attributes
    ----------
    value : str, required
        Clear-text value for the secret.
    """
    value: str

schema SecretReference(DataResource):
    """A key in a Secret that exists already; nothing is generated, it is only referenced.

    Exposed as an environment variable (`env`) or, with `volume`, mounted as a file via
    `BaseUnit.storage`, e.g. the `tls.crt` and `tls.key` of a certificate Secret created elsewhere.

    Attributes
    ----------
    name : str, optional
        Name of the existing Secret; default: instance name.
    """

schema Secret(DataResource):
    """A secret fetched from a secret store, mechanism depends on engine (e.g. via an ExternalSecret (external-secrets.io)).

    Attributes
    ----------
    provider : str, optional
        Name of the secret store (a key of `PlatformSettings.secretProviders`); default: the first
        provider of the platform. All items of one Kubernetes Secret must use the same provider.
    path : str, optional
        Prefix of the path of the secret in the store; default "/<instance name>".
        The full path is "<path>/<data name>".
    """
    provider?: str
    path?: str

schema Certificate(Data):
    """A TLS certificate for a host name of the instance, issued by the platform
    (`PlatformSettings.certificates`, e.g. a cert-manager issuer). For protocols the gateway does
    not terminate, e.g. IMAP or MQTT on `direct` ports; HTTP routes get theirs from the gateway.

    Mounted via `BaseUnit.storage` with the data name as key, read-only: the files `tls.crt`
    (certificate and chain), `tls.key` (private key) and, if the issuer provides it, `ca.crt`.
    Renewals replace the files in place; applications that read them only at start need a reload
    or restart.

    Attributes
    ----------
    dnsSuffix : str, optional
        The certificate names the host name of the instance's `direct` ports with this
        `dnsSuffix` ("<instance>-<suffix>.<domain>"); default: the instance's host name
        ("<instance>.<domain>").
    """
    dnsSuffix?: str

    check:
        not dnsSuffix or _isLabel( dnsSuffix ), "dnsSuffix '${dnsSuffix}' is not a valid host name label"

schema DataResource(Data):
    """Settings shared by configuration and secret items.

    Attributes
    ----------
    key : str, optional
        Key in the ConfigMap/Secret; default: the data name.
    volume : str, optional
        Name of the pod volume holding the item (a lowercase DNS label); `BaseUnit.storage` may use
        it as key to mount all items of the volume. Without it, a mounted item gets a volume of its
        own, named after the item with '_' replaced by '-'. Without `name`, ConfigMap items with a `volume` are grouped into a
        separate ConfigMap "<instance>-<volume>". For Secret and SecretReference items, setting
        `volume` is required to mount them.
    name : str, optional
        Full name of the ConfigMap/Secret; default: the instance name.
    env : str, optional
        If set, expose the item as environment variable with this name (instead of mounting it).
    component : [str], optional
        Components that receive the item; default: all components.
    """
    key?: str
    volume?: str
    name?: str
    env?: str

    check:
        not volume or _isLabel( volume ), \
            "volume '${volume}' is not a valid pod volume name: use lowercase letters, digits and '-', starting and ending with a letter or digit (max. 63 characters)"

# ------------

# The various types of storage volumes an instance owner can select from.
type PersistenceVolumeTypes = VolumeRequest | VolumeExisting | VolumeRemote | VolumeEmpty | VolumeSubpath | VolumeAdvanced

# The types of persistence an application may declare / require.
type PersistenceTypes = PersistenceVolumeTypes | VolumeSet

schema Persistence:
    """A volume of the application.

    Storage required by the application (the "what") is declared in `Application.metadata.persistence` (as PersistenceSpecs).
    Instance owners choose location, quality, and speed in "InstanceConfig.persistence" (the "where").

    Attributes
    ----------
    volume : VolumeRequest | VolumeExisting | VolumeRemote | VolumeEmpty | VolumeSubpath | VolumeAdvanced, required
        Where the data is stored.
    """
    volume: PersistenceVolumeTypes

type PersistenceAccessPatternTypes = "config" | "database" | "cache" | "objects" | "cachestore" | "objectstore" | "logs" | "filestore" | "import"

schema PersistenceSpecs:
    """Storage requirement declared by the package.

    Access patterns:
    config: read once at startup, very infrequent access;
    database: very frequent r/w access, not suitable for remote filesystems;
    cache: ephemeral data with frequent reads, less writes;
    cachestore: data with frequent reads, less writes, loss impacts only speed;
    objects: frequent r/w access;
    objectstore: mostly reads;
    logs: sequential writes;
    filestore: generated files shared with other consumers;
    import: read files created somewhere else.

    Attributes
    ----------
    optional : bool, optional
        Whether the application works without this storage; if so, the instance may leave it
        unbound and units do not mount it.
    multiple : bool, optional
	Instance configuration must specify a `VolumeSet` of any number of named volumes, e.g. media libraries.
        Units mount each volume at "<mountPath>/<volume name>" of their storage entry. An `optional` set may
        remain empty. `size` and `minSize` do not apply.
    size : str, optional
        Default size of requested volumes (Kubernetes quantity, e.g. "10Gi").
    minSize : str, optional
        Minimal size of requested volumes; smaller sizes are rejected.
    pattern : "config" | "database" | "cache" | "objects" | "cachestore" | "objectstore" | "logs" | "filestore" | "import", optional
        Access pattern; the platform maps it to a storage class (`PlatformSettings.persistence`).
        Engines may apply further restrictions, e.g. pattern `import` must be fulfilled by
        existing or remote volume.
    subpath : str, optional
        Fixed sub path / file name that must exist on storage. Mostly used when directly
        mapping a file.
    """
    optional: bool = False
    multiple: bool = False
    size?: str
    minSize?: str
    pattern?: PersistenceAccessPatternTypes
    subpath?: str

    check:
        not multiple or (not size and not minSize), "size and minSize do not apply to storage requirements with `multiple`"
        not size or isQuantity( size ), "size '${size}' is not a valid quantity, e.g. '10Gi'"
        not minSize or isQuantity( minSize ), "minSize '${minSize}' is not a valid quantity, e.g. '10Gi'"
        not size or not minSize or not isQuantity( size ) or not isQuantity( minSize ) or quantityBytes( size ) >= quantityBytes( minSize ), \
            "size '${size}' is smaller than minSize '${minSize}'"

# ------------

# Storage sizes are Kubernetes quantities: a number with an optional binary (Ki, Mi, Gi, ...) or
# decimal (k, M, G, ...) suffix.
_QUANTITY_UNITS = {
    Ki = 1024, Mi = 1048576, Gi = 1073741824, Ti = 1099511627776, Pi = 1125899906842624, Ei = 1152921504606846976
    k = 1000, M = 1000000, G = 1000000000, T = 1000000000000, P = 1000000000000000, E = 1000000000000000000
}

isQuantity = lambda q: str -> bool {
    regex.match( q, r"^[0-9]+(\.[0-9]+)?(Ki|Mi|Gi|Ti|Pi|Ei|k|M|G|T|P|E)?$" )
}

# Bytes of a valid quantity.
quantityBytes = lambda q: str -> float {
    _unit = [u for u, _ in _QUANTITY_UNITS if q.endswith( u )]
    float( q[:len( q ) - len( _unit[0] )] if _unit else q ) * (_QUANTITY_UNITS[_unit[0]] if _unit else 1)
}

type VolumeAccessTypes = "ReadWriteOnce" | "ReadWriteMany" | "ReadWriteOncePod"

schema VolumeRequest(VolumePath):
    """A new PersistentVolumeClaim created for the instance.

    Attributes
    ----------
    accessMode : "ReadWriteOnce" | "ReadWriteMany" | "ReadWriteOncePod", optional
        Access mode of the claim.
    size : str, optional
        Requested size; default from `Metadata.persistence`; at least its `minSize`.
    class : str, optional
        Storage class; default from the platform for the access pattern, else the platform default.
    suffix : str, optional
        Claim name suffix if different from the data name (used when there are several claims).
    name : str, optional
        Full claim name; default: instance name (one claim) or "<instance>-<data name>".
    """
    accessMode?: VolumeAccessTypes = "ReadWriteOnce"
    size?: str
    class?: str
    suffix?: str
    name?: str

    check:
        not size or isQuantity( size ), "size '${size}' is not a valid quantity, e.g. '10Gi'"

schema VolumeExisting(VolumePath):
    """An existing PersistentVolumeClaim. Deployments using it switch to the Recreate strategy.

    Attributes
    ----------
    accessMode : "ReadWriteOnce" | "ReadWriteMany" | "ReadWriteOncePod", optional
        Informational access mode.
    claim : str, required
        Name of the existing claim.
    """
    accessMode?: VolumeAccessTypes = "ReadWriteOnce"
    claim: str

schema VolumeRemote(VolumePath):
    """A remote file system mounted directly into the pod. Currently restricted to NFS.

    Attributes
    ----------
    type : "nfs", required
        Remote file system type.
    server : str, required
        Server host name.
    path : str, required
        Exported path.
    accessMode : "ReadWriteOnce" | "ReadWriteMany" | "ReadWriteOncePod", optional
        Informational access mode.
    """
    type: "nfs"
    server: str
    path: str
    accessMode?: VolumeAccessTypes = "ReadWriteMany"

schema VolumeSet:
    """Named volumes bound to a storage specification `multiple`, e.g. media libraries.

    Attributes
    ----------
    volumes : {str: VolumeExisting | VolumeRemote | VolumeAdvanced}, optional
        Volumes by name; units mount each at "<mountPath>/<name>". Names are lowercase DNS labels.
    """
    volumes: {str: VolumeExisting | VolumeRemote | VolumeAdvanced} = {}

    check:
        all n, _ in volumes { _isLabel( n ) }, \
            "volume names of a VolumeSet must be lowercase DNS labels (letters, digits and '-'): ${', '.join( [n for n, _ in volumes if not _isLabel( n )] )}"

schema VolumeEmpty:
    """A scratch volume (emptyDir) that lives as long as the pod.

    Attributes
    ----------
    maxSize : str, optional
        Size limit of the volume (emptyDir.sizeLimit), e.g. "1Gi".
    """
    maxSize?: str

schema VolumeSubpath:
    """A sub directory of another Persistence item.

    Attributes
    ----------
    parent : str, required
        Data name of the volume holding the sub directory.
    path : str, optional
        Sub path in the parent volume; default: the data name.
    """
    parent: str
    path?: str

schema VolumePath:
    """Common settings of mountable volumes.

    Attributes
    ----------
    subpath : str, optional
        Sub path of the volume to mount; default: the volume root.
    """
    subpath?: str

# ------------

schema VolumeConfigmap(VolumeResource):
    """An existing ConfigMap made available in the deployment as a volume.
    """

schema VolumeSecret(VolumeResource):
    """An existing Secret made available in the deployment as a volume.
    """

schema VolumeResource:
    """Common attributes of pre-existing ConfigMaps/Secrets.

    Attributes
    ----------
    resourceName : str, optional
        Name of the existing resource; default: instance name.
    items : {str: str}, optional
        Keys to project.
    """
    resourceName?: str
    items?: {str: str}

schema VolumeAdvanced:
    """Escape hatch: a raw pod volume definition.

    Attributes
    ----------
    advancedDict : {str:}, optional
        Volume source merged into the pod volume, e.g. { csi = { ... } }.
    """
    advancedDict?: {str: any}

# ------------

schema Data:
    """Selection of the components a data item applies to.

    Attributes
    ----------
    component : [str], optional
        Components that receive the item as env variable or volume; default: all components.
    """
    component?: [str]

# ------------

schema SecretCredRef:
    """Reference to a credential value in a Secret. Defaults depend on the service using it.

    Attributes
    ----------
    name : str, optional
        Name of the Secret; default: instance name.
    passwordKey : str, optional
        Key of the password, e.g. default "dbPassword" for databases.
    usernameKey : str, optional
        Key of the user name, e.g. default "dbUser" for databases.
    """
    name?: str
    passwordKey?: str
    usernameKey?: str


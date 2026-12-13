type StorgeSpeedType = "normal" | "fast"

type StorageCriticalityType = "volatile" | "logs" | "no-backup" | "persisted"

schema Storage:
    """Storage areas required by application and where they are mounted.

    Keys in `BaseUnit.storage` name the relevant data item.

    Attributes
    ----------
    mountPath : str, required
        Path in the container. Volumes of a set are mounted at "<mountPath>/<volume name>".
    subpath : StorageSubpath, optional
        Mount a sub path of another data item instead.
    readOnly : bool, optional
        Mount read-only.
    """
    mountPath: str
    subpath?: StorageSubpath
    readOnly?: bool = False

schema StorageSubpath:
    """Sub path of a volume to mount.

    Attributes
    ----------
    volume : str, required
        Name of the data item holding the volume.
    path : str, optional
        Sub path; default: the storage name.
    """
    volume: str
    path?: str


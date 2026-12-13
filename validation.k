import regex

# Shared validation helpers for schema checks. Names follow the Kubernetes conventions in
# https://kubernetes.io/docs/concepts/overview/working-with-objects/names/

# RFC 1123 label: used for component, unit and data names (they become parts of resource names).
_DNS1123_LABEL = r"^[a-z0-9]([-a-z0-9]*[a-z0-9])?$"
# RFC 1035 label: application names also name Services, which must start with a letter.
_DNS1035_LABEL = r"^[a-z]([-a-z0-9]*[a-z0-9])?$"
# IANA service name: container/Service port names.
_IANA_SVC_NAME = r"^[a-z0-9]([a-z0-9-]*[a-z0-9])?$"
# Five cron fields or one of the predefined macros accepted by CronJob.spec.schedule.
_CRON = r"^(@(yearly|annually|monthly|weekly|daily|midnight|hourly)|([0-9A-Za-z*/,?-]+\s+){4}[0-9A-Za-z*/,?-]+)$"

_isLabel = lambda name: str -> bool {
    len(name) <= 63 and regex.match(name, _DNS1123_LABEL)
}

# Names in `names` that are not valid RFC 1123 labels.
_invalidLabels = lambda names: [str] -> [str] {
    [n for n in names if not _isLabel(n)]
}

_isPortName = lambda name: str -> bool {
    len(name) <= 15 and regex.match(name, _IANA_SVC_NAME) and "--" not in name and regex.match(name, r"[a-z]")
}

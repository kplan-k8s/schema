import regex

schema SecurityAccess(Advanced):
    """Kubernetes API permissions for the application's service account (Role + RoleBinding).

    Attributes
    ----------
    apiGroups : [str], optional
        API groups; default [""] (core group).
    resources : [str], optional
        Resource types, e.g. ["configmaps"].
    actions : [str], optional
        Verbs, e.g. ["get", "list", "watch"].
    namespaced : bool, optional
        False creates a ClusterRole and ClusterRoleBinding.
    advancedList : [{str:}], optional
        Raw RBAC rules replacing the rule built from the attributes above.
    """
    apiGroups?: [str] = []
    resources?: [str] = []
    actions?: [str] = []
    namespaced: bool = True

schema SecurityNetwork:
    """Reserved for network policies; support depends on engine.

    Attributes
    ----------
    s : any, required
        Placeholder.
    """
    s: any


# Pod Security Standards levels, from strict to permissive
# (https://kubernetes.io/docs/concepts/security/pod-security-standards/).
type SecurityLevels = "restricted" | "baseline" | "privileged"

# Capabilities the "baseline" level allows to add; "restricted" allows NET_BIND_SERVICE only, all
# others require "privileged".
BASELINE_CAPABILITIES = ["AUDIT_WRITE", "CHOWN", "DAC_OVERRIDE", "FOWNER", "FSETID", "KILL", "MKNOD", "NET_BIND_SERVICE", "SETFCAP", "SETGID", "SETPCAP", "SETUID", "SYS_CHROOT"]

# Pod Security Standard level required by a list of added capabilities.
capabilitiesLevel = lambda capabilities: [str] -> SecurityLevels {
    "privileged" if any c in capabilities { c not in BASELINE_CAPABILITIES } else \
    "baseline" if any c in capabilities { c != "NET_BIND_SERVICE" } else \
    "restricted"
}

# Whether the SecurityCapabilities entry `s` applies to unit `unitName` of component `componentName`.
capabilitiesApply = lambda s: SecurityCapabilities, componentName: str, unitName: str -> bool {
    (s.component in [None, Undefined] or componentName in s.component) and \
    (s.unit in [None, Undefined] or unitName in s.unit)
}

schema SecurityCapabilities:
    """Linux capabilities added to containers (units) of components.

    Containers drop all capabilities unless they run as root (`uid = 0`), then they keep the
    container runtime's defaults. The capabilities determine the Pod Security Standard level the
    components need, which the platform may limit:

    - NET_BIND_SERVICE: "restricted"
    - capabilities of the "baseline" standard (CHOWN, SETUID, ...): "baseline"
    - any other (e.g. NET_ADMIN, SYS_PTRACE): "privileged"; the components must run as root
      (`uid = 0`), because a non-root process does not get capabilities from Kubernetes

    Attributes
    ----------
    capabilities : [str], required
        Capabilities to add, without "CAP_" prefix, e.g. ["NET_BIND_SERVICE"].
    component : [str], optional
        Names of the components whose units get the capabilities; default all components.
    unit : [str], optional
        Names of the units that get the capabilities, in the selected components; default all
        units. Other units keep dropping all capabilities (unless the component runs as root).

    Examples
    --------
    security = {
        lowports = SecurityCapabilities { capabilities = ["NET_BIND_SERVICE"], component = ["web"], unit = ["proxy"] }
    }
    """
    capabilities: [str]
    component?: [str]
    unit?: [str]

    check:
        all c in capabilities { regex.match( c, "^[A-Z][A-Z0-9_]*$" ) and not c.startswith( "CAP_" ) }, \
            "capabilities ${', '.join( [c for c in capabilities if not regex.match( c, '^[A-Z][A-Z0-9_]*$' ) or c.startswith( 'CAP_' )] )} are not valid: use upper case names without 'CAP_' prefix, e.g. 'NET_BIND_SERVICE'"

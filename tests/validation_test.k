# Negative tests of the schema checks: invalid input must fail early with an actionable message.
# Assertions match stable message fragments only, not full KCL error formatting.
import runtime
import schema

_fails = lambda f: () -> any, fragment: str {
    _msg = runtime.catch(f)
    assert _msg, "expected a failure mentioning '${fragment}', but evaluation succeeded"
    assert fragment in _msg, "expected failure mentioning '${fragment}', got: ${_msg}"
    True
}

_svcApp = lambda unit: schema.ServiceUnit -> schema.Application {
    _a = schema.Application {
        metadata = { name = "demo", owner = "team-a", category = "test" }
        components = { web = schema.ComponentService { units = { web = unit } } }
    }
    _a
}

# --- pre-existing contract checks -------------------------------------------------------------

test_application_needs_components_or_data = lambda {
    _fails(lambda { _x = schema.Application { metadata = { name = "demo", owner = "t", category = "c" } } }, "at least one component or data item")
}

test_component_service_needs_ports = lambda {
    _fails(lambda {
        _x = schema.ComponentService { units = { web = schema.ExecutableUnit { image = image } } }
    }, "ComponentService must have at least one ServiceUnit with ports")
}

test_probe_needs_exactly_one_handler = lambda {
    _fails(lambda { _x = schema.HealthProbe { http = "/", socket = "http" } }, "Exactly one of http, command, or socket")
    _fails(lambda { _x = schema.HealthProbe {} }, "Exactly one of http, command, or socket")
}

test_probe_port_must_exist = lambda {
    _fails(lambda {
        _x = schema.ServiceUnit { image = image, ports = { http = { port = 8080 } }, health = { readiness = { socket = "admin" } } }
    }, "Readiness socket probe references undefined port")
}

test_http_probe_requires_service_unit = lambda {
    _fails(lambda { _x = schema.ExecutableUnit { image = image, health = { liveness = { http = "/" } } } }, "can only be used with a 'ServiceUnit'")
}

test_probe_timing = lambda {
    assert not schema.InstanceConfig {}.probeTiming
    _t = schema.ProbeTiming { livenessInterval = 120 }
    assert not _t.interval and _t.livenessInterval == 120
    _fails(lambda { _x = schema.ProbeTiming { interval = 0 } }, "probe intervals must be greater than 0")
    _fails(lambda { _x = schema.ProbeSettings { interval = 10, livenessInterval = 0, timeout = 1, failures = 3, startupFailures = 60, delay = 0 } }, \
        "probe intervals must be greater than 0")
    _n = { interval = 10, timeout = 2, failures = 3, startupFailures = 60, delay = 0 }
    _p = schema.ProbeProfiles { normal = _n, slow = { interval = 60 } }
    assert _p.slow.interval == 60 and not _p.relaxed
    assert schema.InstanceConfig { probeTiming = "slow" }.probeTiming == "slow"
}

test_startup_budget_positive = lambda {
    _fails(lambda { _x = schema.HealthProbeStartup { command = ["true"], budget = -1 } }, "budget must be greater than 0")
}

test_oidc_provider_issuer = lambda {
    _fails(lambda { _x = schema.OIDC_OP { scopes = ["openid"] } }, "set one of issuer or issuerBase")
    _fails(lambda { _x = schema.OIDC_OP { issuer = "https://a/{applicationId}/", issuerBase = "https://a/", scopes = ["openid"] } }, "set one of issuer or issuerBase")
    _fails(lambda { _x = schema.OIDC_OP { issuer = "https://a/{app}/", scopes = ["openid"] } }, "the placeholder is {applicationId}")
    _ok1 = schema.OIDC_OP { issuer = "https://auth.example.com/application/o/{applicationId}/", scopes = ["openid"] }
    _ok2 = schema.OIDC_OP { issuer = "https://sso.example.com/realms/apps", scopes = ["openid"] }
    _ok3 = schema.OIDC_OP { issuerBase = "https://sso.example.com/realms/", scopes = ["openid"] }
}

test_authentication_openid_scope_rejected = lambda {
    _fails(lambda { _x = schema.AuthenticationSettings { scopes = ["openid"] } }, "scope 'openid' is automatically added")
}

# Note: invalid enum values (e.g. Port.expose = "public") are rejected at compile time by the KCL
# type checker and cannot be asserted with runtime.catch.

# --- names -------------------------------------------------------------------------------------

test_application_name_must_be_dns_label = lambda {
    _fails(lambda { _x = schema.Metadata { name = "My_App", owner = "t", category = "c" } }, "metadata.name 'My_App' is not a valid Kubernetes name")
}

test_component_and_unit_names_must_be_dns_labels = lambda {
    _fails(lambda {
        _x = schema.Application {
            metadata = { name = "demo", owner = "t", category = "c" }
            components = { Web = schema.ComponentService { units = { web = webUnit() } } }
        }
    }, "component name 'Web' is not a valid Kubernetes name")
    _fails(lambda {
        _x = schema.ComponentService { units = { "web_1" = webUnit() } }
    }, "unit name 'web_1' is not a valid Kubernetes name")
}

test_port_name_must_be_valid_iana_name = lambda {
    _fails(lambda { _x = schema.ServiceUnit { image = image, ports = { "very-long-port-name" = { port = 80 } } } }, "port name 'very-long-port-name'")
}

test_port_number_range = lambda {
    _fails(lambda { _x = schema.Port { port = 0 } }, "port must be between 1 and 65535")
    _fails(lambda { _x = schema.Port { port = 8080, svcPort = 70000 } }, "svcPort must be between 1 and 65535")
    _fails(lambda { _x = schema.Port { port = 8080, expose = "hidden", sessionAffinity = "ClientIP" } }, "sessionAffinity needs a Service")
}

test_cron_schedule_format = lambda {
    _fails(lambda { _x = schema.ComponentTask { schedule = "every day", units = { job = { image = image } } } }, "schedule 'every day' is not a valid cron expression")
    _ok1 = schema.ComponentTask { schedule = "@daily", units = { job = { image = image } } }
    _ok2 = schema.ComponentTask { schedule = "*/15 0-6 * * 1,3,5", units = { job = { image = image } } }
}

test_run_on_deploy_without_schedule = lambda {
    _fails(lambda { _x = schema.ComponentTask { runOnDeploy = True, schedule = "@daily", units = { job = { image = image } } } }, "runOnDeploy runs a Job on each deployment")
    _ok = schema.ComponentTask { runOnDeploy = True, units = { migrate = { image = image } } }
}

test_task_timeout_positive = lambda {
    _fails(lambda { _x = schema.ComponentTask { timeout = 0, units = { job = { image = image } } } }, "timeout 0 must be a positive number of seconds")
    _ok = schema.ComponentTask { runOnDeploy = True, timeout = 3600, units = { migrate = { image = image } } }
}

# --- references between parts of an application ------------------------------------------------

# Storage keys are checked once the storage requirements are known (metadata.persistence set).
_withRequirements = lambda unit: schema.ServiceUnit -> schema.Application {
    _a = schema.Application {
        metadata = { name = "demo", owner = "team-a", category = "test", persistence = {} }
        components = { web = schema.ComponentService { units = { web = unit } } }
    }
    _a
}

test_storage_must_reference_data = lambda {
    _fails(lambda {
        _withRequirements(schema.ServiceUnit { image = image, ports = { http = { port = 8080 } }, storage = { files = { mountPath = "/files" } } })
    }, "storage 'files' of unit 'web' (component 'web') does not reference an item in `data`")
}

test_storage_subpath_must_reference_data = lambda {
    _fails(lambda {
        _withRequirements(schema.ServiceUnit { image = image, ports = { http = { port = 8080 } }, storage = {
            logs = { mountPath = "/logs", subpath = { volume = "files" } }
        } })
    }, "storage 'logs' of unit 'web' (component 'web') uses subpath volume 'files', which is not an item in `data`")
}

# Packages may pass their storage requirements to the engine only; the engine checks the keys.
test_storage_check_deferred_without_requirements = lambda {
    _a = _svcApp(schema.ServiceUnit { image = image, ports = { http = { port = 8080 } }, storage = { files = { mountPath = "/files" } } })
}

test_volume_sets = lambda {
    _fails(lambda { _x = schema.PersistenceSpecs { multiple = True, size = "1Gi" } }, "size and minSize do not apply to storage requirements with `multiple`")
    _fails(lambda { _x = schema.VolumeSet { volumes = { Jazz = schema.VolumeExisting { claim = "x" } } } }, "volume names of a VolumeSet must be lowercase DNS labels")
    _ok = schema.InstanceConfig { persistence = { music = schema.VolumeSet { volumes = {
        jazz = schema.VolumeRemote { type = "nfs", server = "nas", path = "/jazz" }
        smb = schema.VolumeAdvanced { advancedDict = { csi = { driver = "smb.csi.k8s.io" } } }
    } } } }
}

test_data_volume_names = lambda {
    _fails(lambda { _x = schema.Configuration { value = "a", volume = "my_config" } }, "volume 'my_config' is not a valid pod volume name")
    _fails(lambda { _x = schema.Secret { volume = "Certs" } }, "volume 'Certs' is not a valid pod volume name")
    _ok = schema.Configuration { value = "a", volume = "my-config" }
}

test_custom_resources = lambda {
    _fails(lambda { _x = schema.CustomResourceExpert { apiVersion = "monitoring/v1/x", kind = "PrometheusRule" } }, "apiVersion 'monitoring/v1/x' is not valid")
    _fails(lambda { _x = schema.CustomResourceExpert { apiVersion = "v1", kind = "configMap" } }, "kind 'configMap' is not valid")
    _fails(lambda { _x = schema.CustomResourceExpert { apiVersion = "rbac.authorization.k8s.io/v1", kind = "ClusterRole" } }, "kind 'ClusterRole' cannot be added as custom resource")
    _fails(lambda { _x = schema.CustomResourceExpert { apiVersion = "v1", kind = "ConfigMap", name = "Bad_Name" } }, "name 'Bad_Name' is not a valid Kubernetes name")
    _fails(lambda { _x = schema.CustomResourceExpert { apiVersion = "v1", kind = "ConfigMap", advancedDict = { metadata = {} } } }, "advancedDict must not set apiVersion, kind, metadata or spec")
    _fails(lambda { _svcApp(webUnit()) | { customResources = { Alerts = schema.CustomResourceExpert { apiVersion = "v1", kind = "ConfigMap" } } } }, "customResources key 'Alerts' is not a valid Kubernetes name part")
    _ok = schema.CustomResourceExpert { apiVersion = "policy/v1beta1", kind = "PodDisruptionBudget", name = "a.b-c" }
}

# Schema of a handler, as handler modules define them.
schema _Monitor(schema.CustomResource):
    apiVersion = "monitoring.coreos.com/v1"
    kind = "ServiceMonitor"
    port: str

test_custom_resource_schemas_of_handlers = lambda {
    _fails(lambda { _x = _Monitor { port = "http", name = "Bad_Name" } }, "name 'Bad_Name' is not a valid Kubernetes name")
    _ok = _svcApp(webUnit()) | {
        metadata.customResourceHandlers = { monitoring = { version = "0.1.0", url = "https://example.com/handlers/monitoring" } }
        customResources = { metrics = _Monitor { port = "http" }, plain = schema.CustomResourceExpert { apiVersion = "v1", kind = "ConfigMap" } }
    }
}

test_env_ref_must_reference_data = lambda {
    _fails(lambda {
        _svcApp(schema.ServiceUnit { image = image, ports = { http = { port = 8080 } }, env = { A = { ref = "missing" } } })
    }, "env 'A' of unit 'web' (component 'web') references data item 'missing'")
}

test_component_filters_must_reference_components = lambda {
    _fails(lambda {
        _svcApp(webUnit()) | { data = { level = schema.Configuration { value = "x", env = "L", component = ["api"] } } }
    }, "data 'level' lists unknown component 'api'")
    _fails(lambda {
        _svcApp(webUnit()) | { services = { db = schema.Database { env = { H = "server" }, component = ["api"] } } }
    }, "service 'db' lists unknown component 'api'")
}

test_identities_must_not_be_negative = lambda {
    _fails(lambda { _x = schema.ComponentWorker { uid = -1, units = { w = schema.ExecutableUnit { image = image } } } }, "uid and gid must not be negative")
    _fails(lambda { _x = schema.InstanceConfig { volumeGid = -1 } }, "volumeGid must not be negative")
}

test_capabilities_levels = lambda {
    assert schema.capabilitiesLevel([]) == "restricted"
    assert schema.capabilitiesLevel(["NET_BIND_SERVICE"]) == "restricted"
    assert schema.capabilitiesLevel(["NET_BIND_SERVICE", "CHOWN"]) == "baseline"
    assert schema.capabilitiesLevel(["CHOWN", "NET_ADMIN"]) == "privileged"
    _fails(lambda { _x = schema.SecurityCapabilities { capabilities = ["CAP_NET_ADMIN"] } }, "capabilities CAP_NET_ADMIN are not valid")
    _fails(lambda { _x = schema.SecurityCapabilities { capabilities = ["net_admin"] } }, "capabilities net_admin are not valid")
}

test_capabilities_reference_components = lambda {
    _fails(lambda {
        _svcApp(webUnit()) | { security = { caps = schema.SecurityCapabilities { capabilities = ["CHOWN"], component = ["api"] } } }
    }, "security 'caps' lists unknown component 'api'")
    _fails(lambda {
        _svcApp(webUnit()) | { security = { caps = schema.SecurityCapabilities { capabilities = ["CHOWN"], unit = ["proxy"] } } }
    }, "security 'caps' lists unit 'proxy', which is not a unit of any component")
    _fails(lambda {
        _svcApp(webUnit()) | { security = { caps = schema.SecurityCapabilities { capabilities = ["CHOWN"], component = ["web"], unit = ["proxy"] } } }
    }, "security 'caps' lists unit 'proxy', which is not a unit of component web")
}

test_privileged_capabilities_require_root = lambda {
    _fails(lambda {
        _svcApp(webUnit()) | { security = { caps = schema.SecurityCapabilities { capabilities = ["NET_ADMIN"] } } }
    }, "security 'caps' adds capabilities NET_ADMIN to component 'web', which runs as non-root")
    _fails(lambda {
        _svcApp(webUnit()) | { security = { caps = schema.SecurityCapabilities { capabilities = ["NET_ADMIN"], unit = ["web"] } } }
    }, "to component 'web', which runs as non-root")
    _ok = schema.Application {
        metadata = { name = "demo", owner = "team-a", category = "test" }
        components = { web = schema.ComponentService { uid = 0, units = { web = webUnit() } } }
        security = { caps = schema.SecurityCapabilities { capabilities = ["NET_ADMIN"] } }
    }
}

test_security_limits_need_valid_namespace_patterns = lambda {
    _fails(lambda { _x = schema.SecurityLimits { namespaces = { "team-(a" = "privileged" } } }, "invalid regular expression team-(a")
}

test_storage_sizes_are_quantities = lambda {
    assert schema.quantityBytes("1Gi") == 1073741824
    assert schema.quantityBytes("1.5G") == 1500000000
    assert schema.quantityBytes("512") == 512
    _fails(lambda { _x = schema.VolumeRequest { size = "10GB" } }, "size '10GB' is not a valid quantity")
    _fails(lambda { _x = schema.PersistenceSpecs { minSize = "lots" } }, "minSize 'lots' is not a valid quantity")
    _fails(lambda { _x = schema.PersistenceSpecs { size = "500Mi", minSize = "1Gi" } }, "size '500Mi' is smaller than minSize '1Gi'")
    _ok = schema.PersistenceSpecs { size = "1Gi", minSize = "1000M" }
}

test_storage_may_reference_storage_requirements = lambda {
    _ok = schema.Application {
        metadata = { name = "demo", owner = "team-a", category = "test", persistence = { files = {} } }
        components = { web = schema.ComponentService { units = { web = schema.ServiceUnit {
            image = image, ports = { http = { port = 8080 } }, storage = { files = { mountPath = "/files" } }
        } } } }
    }
}

# The category is optional (deprecated): it is in the package's kplan.yaml.
test_metadata_without_category = lambda {
    _m = schema.Metadata { name = "demo", owner = "t" }
    assert _m.name == "demo"
}

# Images in the metadata: the units take them from there; the release notes are an http(s) URL
# (a link in pull request comments) with the placeholders {version} and {tag}.
test_metadata_images = lambda {
    _m = schema.Metadata { name = "demo", owner = "t", images = {
        app = { repository = "org/app", tag = "v2.0.22", releaseNotes = "https://github.com/org/app/releases/tag/v{version}" }
        cache = { repository = "org/cache", tag = "1.0" }
    }}
    _u = schema.ServiceUnit { image = _m.images.app, ports = { http = { port = 80 } } }
    assert _u.image.tag == "v2.0.22"
}

test_image_release_notes = lambda {
    _fails(lambda { _x = schema.ImageSpecs { repository = "a", tag = "1", releaseNotes = "see the changelog" } }, "releaseNotes 'see the changelog' of image a is not a URL")
    _fails(lambda { _x = schema.ImageSpecs { repository = "a", tag = "1", releaseNotes = "https://x.org/<b>" } }, "is not a URL")
    _fails(lambda { _x = schema.ImageSpecs { repository = "a", tag = "1", releaseNotes = "https://x.org/v{Version}" } }, "the placeholders are {version} and {tag}")
    _fails(lambda { _x = schema.Metadata { name = "demo", owner = "t", images = { app = { repository = "a", tag = "1", releaseNotes = "x" } } } }, "is not a URL")
}

test_certificates = lambda {
    _fails(lambda { _x = schema.Certificate { dnsSuffix = "Mail" } }, "dnsSuffix 'Mail' is not a valid host name label")
    _fails(lambda {
        _x = schema.Application {
            metadata = { name = "demo", owner = "team-a", category = "test" }
            components = { web = schema.ComponentService { units = { web = schema.ServiceUnit {
                image = image
                ports = { imap = { port = 143, protocol = "tcp", expose = "direct", dnsSuffix = "mail" } }
            } } } }
            data = { tls = schema.Certificate { dnsSuffix = "imap" } }
        }
    }, "certificate tls (dnsSuffix 'imap'): no `direct` port has this dnsSuffix")
    _ok = schema.Application {
        metadata = { name = "demo", owner = "team-a", category = "test" }
        components = { web = schema.ComponentService { units = { web = schema.ServiceUnit {
            image = image
            ports = { imap = { port = 143, protocol = "tcp", expose = "direct", dnsSuffix = "mail" } }
            storage = { tls = { mountPath = "/etc/tls" } }
        } } } }
        data = { tls = schema.Certificate { dnsSuffix = "mail" } }
    }
}

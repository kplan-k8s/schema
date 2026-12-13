schema HttpHeader:
    """Request header modification on an incoming HTTP connection.

    Support depends on the ingress mechanism used by the engine.

    Attributes
    ----------
    action : "add" | "set", required
        "set" replaces an existing header, "add" appends a value.
    name : str, required
        Header name.
    value : str, required
        Header value.
    """
    action: "add" | "set"
    name: str
    value: str

schema TcpRoute:
    """A TCP connection to the Service; can be used with any protocol.

    Support depends on the ingress mechanism used by the engine.
    """

schema UdpRoute:
    """A UDP connection to the Service; can be used with any protocol.

    Support depends on the ingress mechanism used by the engine.
    """

schema GrpcRoute:
    """An HTTP connection to the Service used for gRPC communication.
    Routing uses gRPC services and methods.

    Support depends on the ingress mechanism used by the engine.
    """

schema HttpRoute:
    """An HTTP connection to the Service using path-based routing rules.

    Support depends on the ingress mechanism used by the engine.

    Attributes
    ----------
    prefix : str, optional
        Path prefix to match; default "/". All routes of an instance share one host name, so the
        package must give each route its own prefix when several ports are exposed via ingress.
    backendPrefix : str, optional
        If set, the matched prefix is rewritten to this value before forwarding.
    timeout : int, optional
        Backend request timeout in seconds.
    headers : [HttpHeader], optional
        Request headers to set or add.
    redirectRoot : bool, optional
        Redirect requests for "/" to `prefix`.
    """
    prefix: str = "/"
    backendPrefix?: str
    timeout?: int
    headers?: [HttpHeader]
    redirectRoot?: bool = False

schema Port:
    """A port a ServiceUnit listens on, and how it is exposed.

    Attributes
    ----------
    port : int, required
        Container port (1-65535).
    svcPort : int, optional
        Service port; default 80 for "http", 443 for "https", otherwise `port`.
    protocol : "http" | "https" | "tcp" | "udp", optional
        Application protocol; "udp" maps to UDP, everything else to TCP.
    expose : "no" | "ingress" | "direct" | "hidden", optional
        "ingress": ClusterIP Service; engines may add resources, e.g. HTTPRoute (check in engine);
        "no": ClusterIP Service only; "direct": LoadBalancer Service; "hidden": no Service.
    sessionAffinity : "" | "ClientIP", optional
        "ClientIP": connections from one client address go to the same pod, e.g. so that a client
        finds its session again after reconnecting. Applies to the whole Service: ports sharing a
        Service (same `expose` type and `dnsSuffix`) must agree. Not for "hidden" ports.
    dnsSuffix : str, optional
        Put the port into a separate Service "<name>-<dnsSuffix>" with its own DNS name.
    lbAllocation : str, optional
        Load balancer pool for "direct" ports, written to the platform's `keyLBAllocation` annotation.
    ingress : {str: HttpRoute | GrpcRoute | TcpRoute | UdpRoute}, optional
        Custom routing rules by name; support depends on engine.
    """
    port: int
    svcPort?: int
    protocol: "http" | "https" | "tcp" | "udp" = "http"
    expose: "no" | "ingress" | "direct" | "hidden" = "ingress"
    sessionAffinity: "" | "ClientIP" = ""
    dnsSuffix: str = ""
    lbAllocation: str = ""
    ingress?: {str: HttpRoute | GrpcRoute | TcpRoute | UdpRoute}

    check:
        1 <= port <= 65535, "port must be between 1 and 65535, got ${port}"
        not svcPort or 1 <= svcPort <= 65535, "svcPort must be between 1 and 65535, got ${svcPort}"
        not sessionAffinity or expose != "hidden", "sessionAffinity needs a Service: not possible with expose = \"hidden\""


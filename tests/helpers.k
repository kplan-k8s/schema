"""Shared fixtures for the schema test suite."""
import schema

image = { repository = "registry.example.com/demo", tag = "1.0.0" }

webUnit = lambda -> schema.ServiceUnit {
    # A statement starting with `schema.` is parsed as a schema declaration, hence the assignment.
    _u = schema.ServiceUnit {
        image = image
        ports = { http = { port = 8080 } }
    }
    _u
}

# Todos & Ideas

## Managed services

- As they are provided by the platform and rendered by the engine, it would be helpful to make the list of known types (ManagedServiceTypes) extensible by the engine.
- LDAPSettings: check usage of baseDN etc.
- rename Redis to KeyValueCache

## Schema

- check (external) secrets don't target the same secret from two different providers
  (enforced by the reference engine; a schema-level check would cover all engines)
- Merge Data into DataResource


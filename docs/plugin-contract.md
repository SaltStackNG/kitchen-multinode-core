# Plugin Contract (draft)

Status: **draft**. Exact Ruby signatures are defined in stages 2–4 and recorded here. Until then this document describes only decisions approved in ADR v3.

## Contract version

- A Native plugin declares `multinode_api_version`. Versions supported by Core: `Kitchen::Multinode::API::SUPPORTED_VERSIONS` (currently `[1]`).
- No declaration means Legacy (a single-node plugin without unconfirmed capabilities).
- An unsupported version raises `Kitchen::Multinode::IncompatibleAPIError` before any resources are created.

## Components (conceptual, ADR section 1)

| Type | Responsibilities |
|---|---|
| Driver | Standard Kitchen lifecycle, `capabilities`, `probe_capabilities`, `resolve_image`, `validate_topology`, `inventory`; optional reboot/stop/start/snapshot/restore |
| Transport | `capabilities`, `probe_capabilities`, `validate_endpoint`, `connection_for` |
| Provisioner | Declares requirements and capabilities; receives topology, inventory and connections |
| Verifier | Node access, checks, overall instance result |

## Errors

| Class | Kitchen base | When |
|---|---|---|
| `ConfigurationError` and subclasses `TopologyError`, `CapabilityError`, `IncompatibleAPIError`, `EndpointError` | `Kitchen::UserError` | Before create; configuration or environment error |
| `ContractViolation`, `InventoryError` | `Kitchen::ClientError` | A plugin violated the contract |

## Schema versions

Topology, inventory and capabilities schemas will be added to `schemas/` in stage 3.

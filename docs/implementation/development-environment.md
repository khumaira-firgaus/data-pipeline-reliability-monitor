# Development Environment

## Purpose

This document records the development environment used
to build the independent Data Pipeline Reliability Monitor.

## Environment Baseline

| Component | Version |
|---|---|
| Operating system | Windows |
| PowerShell | 5.1.19041.6456 |
| Git | 2.51.0.windows.2 |
| Docker CLI | 27.4.0 |
| Supabase CLI | 2.114.0 |
| Node.js | 22.13.1 |
| npm | 10.9.2 |
| Python | 3.11.9 |
| Visual Studio Code | 1.150.0 |

## Optional Tools

- Standalone Deno: Not installed at initial verification.
- GitHub CLI: Not installed at initial verification.

## Windows CLI Compatibility

The Supabase CLI is invoked using:

    supabase.cmd

This avoids the PowerShell execution policy restriction
associated with the npm-generated PowerShell launcher.

No execution policy changes are required.

## Environment Isolation

The portfolio uses a separate local repository directory.

The implementation must use:

- Local database infrastructure.
- Synthetic datasets.
- Mock resource integrations.
- Mock notification delivery.
- Independently recreated source code.

The repository must not be linked to a company
production project.

## Reproducibility

The versions above represent the initial development
environment, not necessarily the minimum supported versions.

Dependency versions, lockfiles, local infrastructure
configuration and setup instructions will be established
during implementation.

## Verification Scope

Initial verification covers development tools,
repository structure, configuration files and
environment isolation.

Database functionality, API functionality,
security enforcement and automated testing
will be verified in subsequent stages.

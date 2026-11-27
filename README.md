# sap-reboot-automation

Ordered, health-gated **SAP stop/start automation around OS reboots and patching** on Linux (bash + systemd).

> Status: **private, being sanitised.** Real environment details (hosts, SIDs, instance numbers,
> paths, client names) must never be committed. See [Sanitising checklist](#sanitising-checklist).

## The problem

OS patching needs reboots, but SAP systems must be stopped and started in a strict order:
application servers stop **before** the database, and the database starts **before** the
application servers. Doing this by hand across several teams was slow and error-prone.

## Design

- **One common script** with the same name on every host; behaviour comes from a
  **per-instance config file** (the SAP team owns the commands for their environment).
- **Ordered and health-gated:** each step checks the previous layer is healthy and
  **stops if a check fails** instead of carrying on.
- **App/DB coordination** across hosts via **marker files on a shared NFS location**,
  so an app host waits for its DB (and vice versa).
- **systemd units** run the stop before shutdown and the start after boot.
- **Deployed by configuration management** (Puppet) together with the units, so each
  environment only supplies its config file.

```
Reboot of an App/DB pair
  stop:  App host  -> stop SAP app instance(s) -> write "app-stopped" marker
         DB host   -> wait for "app-stopped"   -> stop DB -> OS reboot
  start: DB host   -> start DB -> health check -> write "db-up" marker
         App host  -> wait for "db-up" -> start app instance(s) -> health check
```

## Repository layout

| Path | Contents |
|---|---|
| `bin/sap_shutdown.sh` | Detects system and role from `master.conf`; App: stops app instance then ASCS, cleans IPC, writes `<SID>_APP_DOWN`; DB: requires `<SID>_APP_DOWN`, stops HANA, writes `<SID>_DB_DOWN`; standalone systems stopped in their own order; then reboots the host |
| `bin/sap_startup.sh` | DB: starts HANA, writes `<SID>_DB_UP`; App: requires `<SID>_DB_UP`, gets Kerberos ticket, cleans IPC, starts ASCS then app instance; standalone systems started in their own order |
| `conf/examples/master.conf` | One config for the whole landscape: hosts, SIDs, users, instance numbers per system (placeholder values) |
| `systemd/sap-db-startup.service`, `systemd/sap-app-startup.service` | Run the startup script after boot on DB and App servers |
| `puppet/` | Example Puppet manifest to install the script, units and config (planned) |
| `docs/` | Runbook, rollback and troubleshooting notes (planned) |
| `tools/scan-sensitive.sh` | Pre-commit scan for IPs, hostnames, SIDs and secrets (`.scan-allow` lists the sanitised placeholders) |

All host names, SIDs, OS users, Kerberos principals, domains and paths in this repository are
placeholders (`s01-app-host`, `S01`, `s01adm`, `EXAMPLE.COM`, `/shared/sap_patching`).
Real configs go in `conf/*.conf` and are **ignored by git** (see `.gitignore`).

## Sanitising checklist

Before every commit:

1. Replace hostnames with `app01.example.com`, `db01.example.com`.
2. Replace SAP SIDs and instance numbers with `<SID>`, `<NR>` (e.g. `<sid>adm`).
3. Replace shared paths (NFS mounts) with generic ones, e.g. `/shared/sap_patching`.
4. Remove client names, ticket numbers, internal URLs, IPs and any credentials.
5. Run `tools/scan-sensitive.sh` and resolve every match.
6. Check your employer's/client's policy allows publishing a generic version.

## Related

Write-up: [Making SAP patch reboots boring](https://www.sol2lin.com/case-studies/sap-ordered-restart-automation/)

## Licence and ownership

No open-source licence has been granted yet, so all rights are reserved by default.
These scripts were originally written as part of client work; a licence (e.g. MIT) will be
added only after confirming the author has the right to publish a generic version.

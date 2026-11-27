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
| `bin/` | The common stop/start script |
| `conf/examples/` | Example per-instance config files (placeholders only) |
| `systemd/` | Unit files for stop-before-shutdown / start-after-boot |
| `puppet/` | Example Puppet manifest to install the script, units and config |
| `docs/` | Runbook, rollback and troubleshooting notes |
| `tools/scan-sensitive.sh` | Pre-commit scan for IPs, hostnames, SIDs and secrets |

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

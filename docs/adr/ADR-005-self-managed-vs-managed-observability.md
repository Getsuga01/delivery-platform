# ADR-005: Self-Managed Observability Stack vs Managed Service

**Date:** 2026-12-12
**Status:** Accepted
**Deciders:** Platform Engineering Team

## Context

The Delivery Platform requires a comprehensive observability stack including:
- **Metrics collection and querying** (Prometheus)
- **Log aggregation and querying** (Loki)
- **Distributed tracing** (Tempo)
- **Visualization and dashboards** (Grafana)
- **Telemetry collection pipeline** (OpenTelemetry Collector)

We must decide between deploying a self-managed stack in-cluster versus using a managed observability service (Datadog, New Relic, Grafana Cloud, AWS CloudWatch, GCP Operations Suite, Azure Monitor, etc.).

## Decision

**We choose a self-managed observability stack (OpenTelemetry Collector + Prometheus + Grafana + Loki + Tempo) deployed in-cluster via Helm.**

## Rationale

### Portfolio Evidence of Platform Skills (Primary Driver)

This project is a **portfolio demonstration** of platform engineering capabilities. A self-managed stack demonstrates:
- Kubernetes operator/Helm chart management for stateful observability components
- OpenTelemetry Collector configuration (receivers, processors, exporters)
- Prometheus scrape configuration and service discovery
- Grafana dashboard provisioning and data source management
- Loki/Tempo storage configuration (boltdb-shipper, retention, replication)
- Cross-component integration (OTel → Prometheus/Loki/Tempo → Grafana)
- Resource management for observability workloads (CPU/memory limits, persistence)
- Troubleshooting skills when components fail

A managed service would hide all of this complexity behind an API key, providing zero portfolio evidence of platform engineering depth.

### Cost Control (Secondary Driver)

| Factor | Self-Managed (kind/local) | Managed Service |
|--------|---------------------------|-----------------|
| Local dev cost | $0 (Docker only) | $0 (free tiers) |
| CI/CD cost | $0 (GitHub Actions runners) | $0 (free tier ingestion) |
| Production estimate (small) | ~$50-200/mo (EC2/EKS + storage) | ~$100-500/mo (per host/GB) |
| Production estimate (medium) | ~$500-2000/mo | ~$2000-10000+/mo |
| Scaling cost curve | Linear (infrastructure) | Super-linear (per-GB/per-host) |

For a portfolio project with no real traffic, self-managed on kind costs **$0**. Managed free tiers have retention limits (e.g., Datadog 15-day metric retention, Grafana Cloud 50GB logs/month) that may be insufficient for demonstration purposes.

### Operational Trade-offs (Acknowledged)

| Concern | Self-Managed | Managed |
|---------|--------------|---------|
| **Operational burden** | High (upgrades, backups, scaling, HA) | Low (vendor handles) |
| **Expertise required** | Deep (PromQL, OTel, LokiQL, Tempo) | Moderate (vendor UI) |
| **Reliability** | Our responsibility | Vendor SLA (99.9%+) |
| **Security patches** | Our responsibility | Vendor responsibility |
| **Multi-cluster** | Complex (federation, remote write) | Native (single pane) |
| **Compliance** | Full control | Vendor-dependent |

For a portfolio project, the operational burden is **acceptable and desirable** — it demonstrates the very skills we're showcasing.

### Technical Fit

The self-managed stack integrates naturally with:
- **GitOps (ArgoCD):** All components deployed via Helm, version-controlled
- **Policy-as-code (OPA):** Resource limits, labels, image tags enforced on observability workloads too
- **Local development (kind):** Full stack runs in Docker, no external dependencies
- **CI/CD:** Smoke tests validate the entire pipeline in CI

Managed services require:
- Network connectivity from cluster to SaaS endpoint
- Credential management (API keys, tokens)
- Vendor-specific agents/operators
- Potential data egress costs

## Consequences

### Positive
- **Zero cost** for local development and CI
- **Full control** over configuration, retention, and data
- **Portfolio evidence** of platform engineering depth
- **No vendor lock-in** — standard CNCF projects (OTel, Prometheus, Grafana, Loki, Tempo)
- **Offline-capable** — works without internet after initial image pull

### Negative
- **Operational overhead** — we own upgrades, backups, scaling, troubleshooting
- **No enterprise features** — no built-in alerting correlation, ML anomaly detection, etc.
- **Single-cluster focus** — multi-cluster observability requires additional setup (Thanos, Grafana Federation)
- **Storage management** — local PVCs on kind are ephemeral; production needs durable storage

### Mitigations
- Document runbooks for common operations (upgrade, backup, restore)
- Use Helm chart versions pinned in `Chart.yaml` for reproducible deployments
- Leverage Grafana's provisioned dashboards for consistent visualization
- For production, consider managed storage backends (S3/GCS for Loki/Tempo blocks)

## Alternatives Considered

### 1. Grafana Cloud (Free Tier)
- **Pros:** Zero infrastructure, generous free tier (10k series, 50GB logs, 50GB traces), managed upgrades
- **Cons:** Requires internet, API keys in CI, retention limits, less portfolio evidence
- **Verdict:** Good backup option; not primary for portfolio

### 2. Datadog / New Relic
- **Pros:** Best-in-class UX, ML features, excellent support
- **Cons:** Expensive at scale, vendor lock-in, limited free tier, requires agent install
- **Verdict:** Overkill for portfolio; cost-prohibitive for production without budget

### 3. AWS CloudWatch / GCP Operations / Azure Monitor
- **Pros:** Native cloud integration, pay-per-use
- **Cons:** Cloud-specific, fragmented UX, expensive log ingestion, weak tracing UX
- **Verdict:** Only if locked into single cloud provider

### 4. Hybrid: Self-managed collection (OTel), managed backend
- **Pros:** Reduces operational burden for storage/query layer
- **Cons:** Still requires credentials, network config, partial portfolio evidence
- **Verdict:** Valid future evolution; not for initial portfolio

## Implementation Notes

The observability stack is deployed via `charts/observability/` Helm chart with:
- `opentelemetry-collector` (DaemonSet + Deployment) for telemetry collection
- `prometheus` (kube-prometheus-stack) for metrics
- `grafana` for visualization with provisioned dashboards
- `loki` (SingleBinary mode) for logs
- `tempo` (SingleBinary mode) for traces

All components are configured for local development (small resource requests, filesystem storage, no HA). Production values would override:
- `replicas > 1` for HA
- `storage.backend: s3/gcs` for durable object storage
- `resources.limits` increased for production workloads
- `retention_period` extended per compliance requirements

## Related ADRs

- ADR-001: GitOps with ArgoCD
- ADR-002: Terraform/OpenTofu for Infrastructure
- ADR-003: OPA Policy-as-Code for Admission Control
- ADR-004: Helm Charts for Application Packaging

## References

- [OpenTelemetry Collector Documentation](https://opentelemetry.io/docs/collector/)
- [Prometheus Best Practices](https://prometheus.io/docs/practices/naming/)
- [Grafana Loki Architecture](https://grafana.com/docs/loki/latest/fundamentals/architecture/)
- [Grafana Tempo Architecture](https://grafana.com/docs/tempo/latest/architecture/)
- [CNCF Observability Landscape](https://landscape.cncf.io/category=observability-and-analysis)
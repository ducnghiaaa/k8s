# k8s

A production-like Kubernetes cluster built by hand on a single Proxmox host, for learning.

- kubeadm, kube-vip, Cilium, MetalLB, Envoy Gateway
- Argo CD, CloudNativePG, Vault, Prometheus/Grafana
- Failure drills: node loss, etcd restore, upgrade, point-in-time recovery

Design: [docs/superpowers/specs/2026-12-10-k8s-onprem-design.md](docs/superpowers/specs/2026-12-10-k8s-onprem-design.md)
(Vietnamese).

Honest limit: one physical host, so this is not hardware HA.

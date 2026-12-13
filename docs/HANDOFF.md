# Handoff: 14/12/2026

## Status

Cụm kubeadm 1 control plane + 3 node, `Ready`, đã qua reboot cả host. Đường vào: VIP `192.168.1.230`, kubeconfig trên Mac `~/.kube/k8s-lab.conf`.

## Done

- Giai đoạn 0; Task 1–4, 6, 7 của plan giai đoạn 0–1.
- etcd backup mỗi giờ sang `utility-01`, đã restore drill (`docs/phase-1-notes.md`).

## Next step

**Task 5: diễn tập HA 3 control plane** (`docs/superpowers/plans/2026-12-10-phase-0-1-cluster.md`). Bắt đầu bằng snapshot etcd, rồi tắt `infra-01`, `worker-02`, `utility-01` để đủ RAM cho `cp-02`, `cp-03`.

Còn nợ: ADR trong `docs/adr/` (kubeadm, kube-vip, Cilium); chép snapshot ra ngoài host; cảnh báo khi backup lỗi.

## Traps found

- kube-vip đọc `/etc/kubernetes/admin.conf` **trong container**: khi cần `super-admin.conf` chỉ đổi `hostPath`.
- `sudo <cmd> /thu-muc-700/*` không mở rộng được `*`: dùng `sudo sh -c '...'`.
- Template VM từng trùng `machine-id`.
- NVMe của host có bad sector: theo dõi `smartctl` (`Error Information Log Entries = 21`).

## How to roll back

- etcd: snapshot ở `/var/backups/etcd` (`cp-01`) và `utility-01`; các bước restore ở `docs/phase-1-notes.md` và `etcdutl snapshot restore`.
- PKI: bản mã hoá `gpg` ngoài repo trên Mac.

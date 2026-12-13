# Kế hoạch giai đoạn 0–1: chuẩn bị host và dựng cụm kubeadm

> **Người thực hiện: chủ repo, làm tay.** Claude chỉ hướng dẫn và kiểm (xem `CLAUDE.md`). Tick `- [ ]` khi bước đã được kiểm.

**Mục tiêu:** cụm 4 node (1 control plane, 1 infra, 2 worker) trên Kubernetes 1.35, API qua VIP, đã diễn tập HA control plane một lần.

**Spec:** `docs/superpowers/specs/2026-12-10-k8s-onprem-design.md`

Plan này cố ý **không có manifest viết sẵn**: nó cho tên, giá trị và cách kiểm. Bạn đọc tài liệu chính thức, tự viết, kẹt thì hỏi.

## Giá trị cố định

| VM | VMID | IP | vCPU | RAM | Đĩa | Storage |
|---|---|---|---|---|---|---|
| `cp-01` | 301 | 192.168.1.231 | 2 | 3072 | 25G | `local-lvm` (NVMe) |
| `cp-02`, `cp-03` (chỉ khi diễn tập) | 302, 303 | .232, .233 | 2 | 2560 | 25G | `local-lvm` |
| `infra-01` | 311 | .234 | 2 | 3584 | 60G | `SSD_500GB` |
| `worker-01`, `worker-02` | 321, 322 | .236, .237 | 2 | 3072 | 80G | `SSD_500GB` |
| `utility-01` | 331 | .238 | 1 | 1024 | 80G | `SSD_500GB` |

- Template `9000`, `cpu: host`, balloon tắt, `onboot=1` (trừ cp-02, cp-03).
- VIP `192.168.1.230`; MetalLB (giai đoạn 2) `192.168.1.240-246`.
- Pod CIDR `10.244.0.0/16`, Service CIDR `10.96.0.0/12`.
- Kubernetes `1.35.x`, Cilium `1.20.x`.

## Những chỗ dễ hỏng nhất

1. Host reboot: VM, swap tắt, VIP phải tự trở lại (Task 7).
2. IP tĩnh trùng dải DHCP của router (Task 1).
3. NVMe phát sinh lỗi mới dưới etcd (Task 1, 6).
4. Host hết RAM khi chạy chế độ diễn tập (Task 5).
5. Gỡ control plane sai thứ tự làm mất quorum, cụm đứng (Task 5).

---

### Task 1: Dọn host

**Trạng thái (12/12):** xong. DHCP scope: chủ repo xác nhận đạt.

**Kết quả:** host còn ít nhất 13 GiB khả dụng, dải IP đã được xác nhận.

- [x] Ghi lại hiện trạng: `qm list`, `pvesm status`, `free -h`, `smartctl -a /dev/nvme0` (lưu số `Media and Data Integrity Errors`).
- [x] Vào router, xem DHCP scope. `.230–.246` phải nằm ngoài scope. (Chủ repo xác nhận đạt 12/12.)
- [x] Kiểm VM cũ còn dữ liệu cần giữ không.
- [x] `qm stop` rồi `qm destroy <id> --purge` cho mọi VM cũ (201–208, 104, 105, 112). Giữ template 9000. **Đọc lại VMID trước mỗi lệnh.**
- [x] Ghi đè vùng trống NVMe (LV tạm 130G trên `pve/data`, `dd` số 0, rồi `lvremove`) để lỗi đĩa lộ ra trước khi đặt etcd. Xem `journalctl -k` và `smartctl`.
- [x] Kiểm: `qm list` chỉ còn 9000; `free -h` available ≥ 13 GiB.

**Câu hỏi phỏng vấn:** thin provisioning là gì, đầy thin pool thì chuyện gì xảy ra?

### Task 2: Tạo VM và đo đĩa

**Trạng thái (11/12):** xong. Đĩa etcd đạt, biên mỏng (xem `docs/phase-0-notes.md`).

**Kết quả:** 5 VM SSH được bằng key; đĩa etcd đạt chuẩn.

- [x] Clone full từ 9000 theo bảng. Bắt đầu với `cp-01`, kiểm xong mới làm tiếp.
- [x] Cloud-init: user của bạn, chỉ SSH key, IP tĩnh `/24`, gateway `.1`.
- [x] Kiểm từng VM: `ssh <ip> 'hostname; nproc; free -h; cloud-init status'` → `status: done`.
- [x] Kiểm 5 máy khác `machine-id` và `product_uuid` (`/etc/machine-id`, `/sys/class/dmi/id/product_uuid`).
- [x] Trên `cp-01`, đo fdatasync bằng `fio`: `--rw=write --ioengine=sync --fdatasync=1 --size=22m --bs=2300`.
- [x] **Đạt:** p99 fdatasync < 10 ms. Không đạt thì dừng, ghi ADR về nơi đặt etcd.
- [x] Commit ghi chú kết quả đo vào `docs/`.

**Câu hỏi phỏng vấn:** vì sao etcd nhạy với độ trễ fsync mà không phải băng thông?

### Task 3: Chuẩn bị node

**Trạng thái (12/12):** xong trên cả 4 node, đã reboot và kiểm lại.

**Kết quả:** `cp-01`, `infra-01`, `worker-01`, `worker-02` sẵn sàng cho kubeadm.

Làm tay hoàn toàn trên `cp-01`, rồi lặp lại trên 3 máy kia.

- [x] Tắt swap, kể cả sau reboot.
- [x] Module `overlay`, `br_netfilter`; sysctl `net.ipv4.ip_forward=1`, `net.bridge.bridge-nf-call-iptables=1` (ghi vào file để giữ sau reboot).
- [x] Cài `containerd`, đặt `SystemdCgroup = true`.
- [x] Thêm repo `pkgs.k8s.io` nhánh `v1.35`; cài `kubeadm`, `kubelet`, `kubectl`; `apt-mark hold`.
- [x] Kiểm: `swapon --show` rỗng; `sysctl net.ipv4.ip_forward` = 1; `systemctl is-active containerd` = active; `kubeadm version` là 1.35.x.
- [x] Reboot `cp-01` và kiểm lại cả bốn.

Tài liệu: *Installing kubeadm*, *Container Runtimes* (kubernetes.io).

**Câu hỏi phỏng vấn:** cgroup driver của kubelet và containerd lệch nhau thì sao?

### Task 4: kube-vip, kubeadm init, Cilium, join

**Trạng thái (14/12):** xong (xem `docs/phase-1-notes.md`).

**Kết quả:** 4 node `Ready`.

- [x] Tạo static pod kube-vip trên `cp-01`: chế độ ARP, `--controlplane`, `--leaderElection`, địa chỉ `192.168.1.230`, đúng tên interface (`ip -br a`).
- [x] Trước `init`: manifest kube-vip dùng `/etc/kubernetes/super-admin.conf`. Sau `init` xong: đổi về `admin.conf`. Ghi lại vì sao.
- [x] Viết `kubeadm-config.yaml`: `controlPlaneEndpoint: 192.168.1.230:6443`, hai CIDR ở trên, bỏ phase `addon/kube-proxy`.
- [x] `kubeadm init --config ... --upload-certs`.
- [x] Cài Cilium: `kubeProxyReplacement=true`, `k8sServiceHost=192.168.1.230`, `k8sServicePort=6443`, IPAM mode `kubernetes`.
- [x] Join `infra-01`, `worker-01`, `worker-02`.
- [x] `infra-01`: label `node-role.kubernetes.io/infra=` và taint `node-role=infra:NoSchedule`.
- [x] Chép kubeconfig về Mac thành file riêng, không đè `~/.kube/config`.
- [x] Kiểm: `kubectl get nodes` 4 `Ready`; `cilium status` OK; `cilium connectivity test` qua; không có pod `kube-proxy`.
- [x] Commit `kubeadm-config.yaml`, values Cilium, manifest kube-vip. **Không commit** token, certificate key, kubeconfig.

**Câu hỏi phỏng vấn:** từ lúc `kubectl apply` tới lúc pod chạy, thành phần nào làm gì?

### Task 5: Diễn tập HA control plane

**Kết quả:** đã thấy cụm sống khi mất 1 control plane, rồi quay lại 1 control plane an toàn.

- [ ] Snapshot etcd trước (như Task 6).
- [ ] Tắt `infra-01`, `worker-02`, `utility-01`. Kiểm `free -h` còn đủ cho 2 VM 2,5 GB.
- [ ] Tạo `cp-02`, `cp-03` (Task 2, 3), kube-vip, join với `--control-plane`.
- [ ] Kiểm: `etcdctl endpoint status --cluster` có 3 member, 1 leader.
- [ ] **Đoán trước:** tắt node đang giữ VIP thì sao? Rồi tắt thật. Đo thời gian `kubectl get nodes` mất phản hồi.
- [ ] Bật lại. Tắt 2 control plane, quan sát khi mất quorum: pod đang chạy có chết không? Bật lại.
- [ ] Gỡ `cp-03` **trước khi tắt**: `kubectl drain`, `kubeadm reset`, `kubectl delete node`, kiểm `etcdctl member list`. Xong mới làm `cp-02`.
- [ ] Còn 1 member khỏe, `qm destroy` 302, 303, bật lại 3 VM đã tắt.
- [ ] Viết một trang ghi chép: dự đoán, kết quả, số đo. Commit.

**Câu hỏi phỏng vấn:** vì sao 3 hoặc 5 member, không phải 2 hay 4?

### Task 6: Snapshot etcd và khôi phục

**Trạng thái (14/12):** xong, trừ việc chép mỗi ngày về Mac (để sau).

**Kết quả:** snapshot tự động mỗi giờ ra ngoài `cp-01`, và đã khôi phục thử một lần.

- [x] Viết script và systemd timer trên `cp-01`: `etcdctl snapshot save`, chép sang `utility-01`, giữ 24 bản gần nhất. (MinIO đến giai đoạn 3.)
- [x] Sao lưu cả `/etc/kubernetes/pki` sang nơi an toàn ngoài repo.
- [x] Kiểm: sau một giờ có file mới trên `utility-01`; `etcdutl snapshot status` đọc được.
- [ ] Mỗi ngày chép một bản về Mac. (Để sau.)
- [x] **Phá:** tạo namespace `drill`, đợi snapshot, xoá namespace, khôi phục bằng `etcdutl snapshot restore`.
- [x] **Đạt:** namespace `drill` quay lại. Ghi RTO, RPO. Commit script và ghi chép.
- [x] Đọc lại `smartctl`, so với số ở Task 1.

**Câu hỏi phỏng vấn:** snapshot etcd không khôi phục được thứ gì?

### Task 7: Reboot cả host

**Trạng thái (14/12):** xong (xem `docs/phase-1-notes.md`). Bước đoán trước chưa làm.

**Kết quả:** cụm tự trở lại sau mất điện.

- [ ] Đoán trước thứ tự VM lên và thứ gì có thể hỏng.
- [x] Reboot host Proxmox.
- [x] Kiểm: 4 node `Ready`, VIP ping được, không pod nào kẹt, `swapon --show` rỗng trên mọi node.
- [x] Ghi ADR hoặc ghi chú nếu phải sửa tay. Cập nhật `docs/HANDOFF.md` (skill `lab-handoff`). Commit và push.

---

## Các plan sau

| Plan | Nội dung (spec mục 6) |
|---|---|
| 1b | Dựng lại VM và node bằng Terraform và Ansible |
| 2 | MetalLB, Envoy Gateway, cert-manager, Longhorn |
| 3 | Argo CD, minibank, CloudNativePG, MinIO |
| 4 | Giám sát, SLO, cảnh báo |
| 5 | Bảo mật, chia tenant, Vault |
| 6 | Bài toán doanh nghiệp còn lại |

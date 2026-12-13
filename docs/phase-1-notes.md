# Giai đoạn 1: ghi chép

## Task 4: kube-vip, kubeadm, Cilium (13/12)

4 node `Ready`, Kubernetes v1.35.12, Cilium 1.20.0 thay kube-proxy, kube-vip v1.3.2 giữ VIP `.230`. `cilium connectivity test`: 82/82 đạt, 56 bài bỏ qua.

### Sự cố: VIP không lên sau `kubeadm init`

- **Triệu chứng:** `kubectl` báo `no route to host` tới `192.168.1.230`. API server vẫn trả lời ở `.231`.
- **Tìm ra:** `eth0` không có `.230`; log kube-vip báo không tạo được REST config.
- **Nguyên nhân:** đổi sang `super-admin.conf` ở cả `mountPath` lẫn `hostPath`. kube-vip luôn đọc `/etc/kubernetes/admin.conf` **bên trong container**.
- **Sửa:** chỉ đổi `hostPath`; `mountPath` giữ `admin.conf`.
- **Vì sao cần `super-admin.conf`:** từ 1.29, `admin.conf` chỉ có quyền khi `init` gần xong. Sau `init` đổi `hostPath` về `admin.conf`.

### Quan sát

- `cilium-operator` 1 pod `Pending` khi có 1 node: anti-affinity bắt buộc theo hostname, và trùng cổng do `hostNetwork`. Event chỉ nêu lý do trùng cổng.
- coredns vẫn nằm cả hai trên `cp-01` sau khi join: scheduler không tự dàn lại. Sửa bằng `rollout restart`.

## Task 6: snapshot và khôi phục etcd (13–14/12)

- Timer mỗi giờ: snapshot, kiểm file, chép sang `utility-01`, giữ 24 bản ở hai máy (`scripts/etcd-backup.*`). Đã thấy timer tự chạy lúc 00:00:57.
- PKI: nén, mã hoá `gpg --symmetric` (AES-256), cất ngoài repo trên Mac.
- **Chưa làm:** chép snapshot mỗi ngày ra ngoài host (để sau). `utility-01` cùng máy vật lý với `cp-01`, MinIO sau này cũng vậy: hỏng host là mất cả bản gốc lẫn backup.
- **Hạn chế:** `cp-01` **đẩy** backup nên root trên `cp-01` xoá được bản sao. Cần object lock hoặc đổi sang kéo.
- **Hạn chế:** backup hỏng thì chưa có cảnh báo.

### Restore drill (14/12)

Kịch bản: tạo namespace `drill`, snapshot, tạo Deployment `after-snap`, xoá `drill`, restore.

| Mốc | Giờ |
|---|---|
| Snapshot | 00:05:34 |
| Xoá `drill` (sự cố) | 00:11:16 |
| Dời static pod manifest (bắt đầu tắt control plane) | 00:14:38 |
| `etcdutl snapshot restore` | 00:17:59 |
| Trả manifest, restart kubelet | 00:19:12 – 00:19:37 |

- **RPO:** 5 phút 42 giây. Với lịch mỗi giờ, tệ nhất gần 1 giờ.
- **RTO:** khoảng 5 phút (00:14:38 tới khi API trả lời, ước lượng theo log; không ghi lại giờ chính xác).
- **Kết quả:** `drill` quay lại; `after-snap` biến mất và container của nó trên `worker-01` bị kubelet tắt. Đúng dự đoán.
- `cilium-operator` và `kube-vip` tự restart vì mất leader lease. Cilium agent và coredns không restart.
- `--bump-revision` + `--mark-compacted`: tránh controller dùng cache có revision cao hơn dữ liệu vừa khôi phục.
- **Snapshot etcd không khôi phục được:** dữ liệu trong PersistentVolume, PKI, cấu hình trên node, image.

### Bài học về lệnh

`sudo ls /dir/*.db` hỏng khi thư mục chỉ root đọc được: shell của user mở rộng `*` trước khi `sudo` chạy. Dùng `sudo sh -c '...'`.

## Đĩa host (14/12)

`smartctl`: `Critical Warning` 0x00, `Error Information Log Entries` 21 (bằng mốc ở Task 1), `Available Spare` 98%, `Percentage Used` 11%, 39 °C. Lỗi I/O trong `dmesg` gần nhất ngày 07/12, không có lỗi mới.

## Task 7: reboot cả host (14/12)

Snapshot etcd trước, rồi `systemctl reboot` trên Proxmox. Không phải sửa tay gì.

| Mốc | Giờ |
|---|---|
| Lệnh reboot | 00:27:42 |
| Host mất ping | 00:28:17 |
| Host SSH lại được | 00:28:58 |
| `cp-01`, `infra-01`, `worker-01`, `worker-02`, `utility-01` boot | 00:28:57, 00:29:03, 00:29:08, 00:29:14, 00:29:22 |
| VIP `healthz` ok | 00:29:28 |

- **Gián đoạn:** khoảng 1 phút 46 giây từ lệnh reboot tới khi API trả lời.
- VM lên theo VMID (chưa cấu hình `startup`), `onboot=1` cả 5.
- Đạt: 4 node `Ready`, VIP ping được, pod đều `Running`, swap rỗng, không unit lỗi trên VM, Cilium 4/4.
- `cilium-dbg status` báo 3/4 ngay sau boot là số cũ của lần probe đầu; vài phút sau 4/4.
- Một pod coredns trên `worker-02` bị thay bằng pod mới trên `cp-01`. **Chưa rõ vì sao.**
- Host: `openipmi.service` lỗi (không có `/dev/ipmi*`), không ảnh hưởng cụm. `smartctl` vẫn 21, không lỗi I/O.
- Trạng thái `Ready` ngay sau boot có thể là số cũ trong etcd: đợi vài phút rồi mới kết luận.

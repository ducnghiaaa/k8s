# Giai đoạn 0: ghi chép

## Đo đĩa etcd (`cp-01`, NVMe `local-lvm`), 11/12/2026

Lệnh: `fio --rw=write --ioengine=sync --fdatasync=1 --size=22m --bs=2300`. Ngưỡng: p99 fdatasync < 10 ms.

| Lúc đo | p50 (ms) | p99 (ms) | IOPS |
|---|---|---|---|
| Chỉ có `cp-01`, trước khi reboot | 2,5 | 4,0 | 354 |
| Đủ 5 VM, 9 lần | khoảng 5,0 | 7,6 – 11,5 (8 lần dưới 9) | 206 – 232 |
| Sau Task 3 (12/12), 5 lần | 2,5 (lần 1: 4,9) | 4,0 – 4,1 (lần 1: 8,0) | 353 – 359 (lần 1: 229) |

**Kết luận: đạt, nhưng biên mỏng.** Một lần trong 9 lần vượt ngưỡng. Host đang rảnh (load 0,15; IO pressure gần 0) nên không phải do tải. **Chưa rõ vì sao chậm đi gấp đôi** so với lần đầu.

Đo lại ngày 12/12: 4 lần trong 5 về lại mức ban đầu (p99 4,0 ms), lần đầu chậm gấp đôi (vừa reboot 3 VM, giả thuyết chưa kiểm). Không lần nào vượt 10 ms.

Việc theo dõi: đo lại trước `kubeadm init` và khi diễn tập 3 control plane; xem metric `etcd_disk_wal_fsync_duration_seconds` khi có giám sát.

## Kiểm VM

Cả 5 VM: SSH bằng key, `cloud-init status: done`, `machine-id` và `product_uuid` khác nhau.

## Bài học: 5 máy trùng `machine-id`

- **Triệu chứng:** mọi VM clone ra có cùng `/etc/machine-id`.
- **Nguyên nhân:** template 9000 còn sẵn `machine-id` trong đĩa.
- **Sửa:** trên VM, làm trống `/etc/machine-id`, chạy `systemd-machine-id-setup`, reboot. Trên template, làm trống file để mỗi bản clone tự sinh.
- **Rút ra:** golden image phải dọn `machine-id`, SSH host key, trạng thái cloud-init, log.
- **Chưa kiểm:** clone thử một VM mới từ template đã sửa.

## Task 1: host và mạng

- Đã xoá mọi VM cũ, giữ template 9000. `free -h` available sau khi xoá: 13 GiB.
- Ghi đè 130 GB trống trên NVMe: không lỗi I/O, 87 MB/s.
- Mốc theo dõi ổ: `Error Information Log Entries = 21`. Số `Media and Data Integrity Errors` ổ trả về vô nghĩa, không dùng.
- DHCP (11/12): server `192.168.1.1`, lease 30 phút, một offer thử là `.48`.
- Quét ping: `.230`, `.232`, `.233`, `.235`, `.240–.246` không có máy nào trả lời.
- DHCP scope: chủ repo xem trên router và xác nhận `.230–.246` nằm ngoài dải (12/12).

## Task 3: chuẩn bị node (12/12)

Cả 4 node (`cp-01`, `infra-01`, `worker-01`, `worker-02`) cùng: Ubuntu kernel 6.8.0-155, cgroup v2, containerd 2.2.1, kubeadm/kubelet/kubectl v1.35.12 (repo `pkgs.k8s.io` nhánh `v1.35`, `apt-mark hold`).

- **Swap:** không có sẵn trong image; vẫn comment dòng swap trong `/etc/fstab` cho chắc.
- **Kernel:** `overlay`, `br_netfilter` trong `/etc/modules-load.d/k8s.conf`; `ip_forward`, `bridge-nf-call-iptables`, `bridge-nf-call-ip6tables` = 1 trong `/etc/sysctl.d/k8s.conf`.
- **containerd:** `containerd config default` rồi `SystemdCgroup = true`. Bắt buộc với cgroup v2.
- **Kiểm:** `cp-01` làm tay trước, 3 node còn lại chạy cùng một chuỗi bước. Sau reboot cả 4 node đạt cùng bộ kiểm (swap, module, sysctl, containerd, version, hold).
- **kubelet** ở `activating` (restart lặp) cho tới `kubeadm init`: chưa có `/var/lib/kubelet/config.yaml`. Bình thường.
- **Lưu ý:** `curl -I` tới `pkgs.k8s.io` trả 302 (redirect sang CDN); phải thêm `-L` mới thấy 200.
- **Phỏng vấn:** cgroup driver kubelet và containerd lệch nhau thì hai bộ quản lý cùng quản một cgroup; node mất ổn định khi thiếu tài nguyên, pod sandbox lỗi. Kiểm: `cgroupDriver` trong `/var/lib/kubelet/config.yaml` và `SystemdCgroup` trong config containerd.

# Giai đoạn 0: ghi chép

## Đo đĩa etcd (`cp-01`, NVMe `local-lvm`), 11/12/2026

Lệnh: `fio --rw=write --ioengine=sync --fdatasync=1 --size=22m --bs=2300`. Ngưỡng: p99 fdatasync < 10 ms.

| Lúc đo | p50 (ms) | p99 (ms) | IOPS |
|---|---|---|---|
| Chỉ có `cp-01`, trước khi reboot | 2,5 | 4,0 | 354 |
| Đủ 5 VM, 9 lần | khoảng 5,0 | 7,6 – 11,5 (8 lần dưới 9) | 206 – 232 |

**Kết luận: đạt, nhưng biên mỏng.** Một lần trong 9 lần vượt ngưỡng. Host đang rảnh (load 0,15; IO pressure gần 0) nên không phải do tải. **Chưa rõ vì sao chậm đi gấp đôi** so với lần đầu.

Việc theo dõi: đo lại trước `kubeadm init` và khi diễn tập 3 control plane; xem metric `etcd_disk_wal_fsync_duration_seconds` khi có giám sát.

## Kiểm VM

Cả 5 VM: SSH bằng key, `cloud-init status: done`, `machine-id` và `product_uuid` khác nhau.

## Bài học: 5 máy trùng `machine-id`

- **Triệu chứng:** mọi VM clone ra có cùng `/etc/machine-id`.
- **Nguyên nhân:** template 9000 còn sẵn `machine-id` trong đĩa.
- **Sửa:** trên VM, làm trống `/etc/machine-id`, chạy `systemd-machine-id-setup`, reboot. Trên template, làm trống file để mỗi bản clone tự sinh.
- **Rút ra:** golden image phải dọn `machine-id`, SSH host key, trạng thái cloud-init, log.
- **Chưa kiểm:** clone thử một VM mới từ template đã sửa.
